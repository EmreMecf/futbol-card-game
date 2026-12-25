import 'package:postgres/postgres.dart' show ServerException;
import 'package:shared_models/shared_models.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../db/database.dart';
import '../utils/api_response.dart';
import '../utils/rule_errors.dart';
import '../utils/row_mappers.dart';

/// 113: istemcinin aramaya verdigi kimlik (32 onaltilik hane). Yoksa null.
String? searchIdFrom(Map<String, dynamic> body) {
  final v = body['search_id'];
  if (v == null) return null;
  if (v is! String || !RegExp(r'^[0-9a-f]{32}$').hasMatch(v)) {
    throw const ApiException('Istek islenemedi.', code: 'bad_request');
  }
  return v;
}

/// Eslestirme ve mac uc noktalari. Hepsi jeton gerektirir.
///
///   POST /api/match/find                 -> Mac ara / kuyruga gir
///   POST /api/match/cancel               -> Kuyruktan cik
///   GET  /api/match/active               -> Devam eden macim var mi?
///   GET  `/api/match/<id>/state`           -> Macin genel durumu
///   GET  `/api/match/<id>/hand`            -> SADECE kendi kartlarim
///   GET  `/api/match/<id>/moves`           -> Oynanan kartlarin gecmisi
///   GET  `/api/match/<id>/result`          -> Bitmis macin ozeti
///   POST `/api/match/<id>/play`            -> Kart oyna (veya pas)
///   POST `/api/match/<id>/timeout`         -> Rakip AFK, maci talep et
///   POST `/api/match/<id>/surrender`       -> Teslim ol
///   POST `/api/match/<id>/position`        -> Mevki sec (es zamanli surum 4)
Router matchRoutes(Database db) {
  final router = Router();

  // ------------------------------------------------------------------
  // MAC ARA
  // ------------------------------------------------------------------
  router.post('/find', (Request request) async {
    final userId = requireUserId(request);
    final body = await readJsonBody(request);

    final deckId = requireString(body, 'deck_id', label: 'Deste');

    final ham = body['protected_card_ids'];
    final korunanlar = ham is List ? ham.map((e) => e.toString()).toList() : <String>[];

    // 113: iptal edilmis aramanin gec gelen istegi kuyruga giremez
    final arama = searchIdFrom(body);

    // DIKKAT: p_user_id istemciden DEGIL, JWT'den geliyor.
    // 092: enerji bittiyse 409 no_match_energy
    return withRuleCodes(() async {
      final Object? sonuc;
      try {
        sonuc = await db.scalar(
          '''
          select ${arama == null ? 'find_match_or_bot' : 'matchmaking_search'}(
            @userId::uuid,
            @deckId::uuid,
            case when @prot = '' then '{}'::uuid[]
                 else string_to_array(@prot, ',')::uuid[] end
            ${arama == null ? '' : ', @search::uuid'}
          )
          ''',
          params: {
            'userId': userId,
            'deckId': deckId,
            'prot': korunanlar.join(','),
            'search': ?arama,
          },
        );
      } on ServerException catch (e) {
        // 113: enerjisiz oyuncunun eski kuyruk kaydi AYRI islemde silinir
        // (hata ayni islemdeki silmeyi geri alirdi)
        if (e.message.startsWith('no_match_energy')) {
          await db.scalar('select cancel_matchmaking(@userId::uuid)', params: {'userId': userId});
        }
        rethrow;
      }

      // Paylasilan model uzerinden gecirmek, sunucunun urettigi bicimin
      // uygulamanin bekledigi bicimle AYNI oldugunu garanti eder.
      return jsonOk(MatchFindResult.fromJson(RowMappers.asMap(sonuc)).toJson());
    });
  });

  // ------------------------------------------------------------------
  // ANTRENMAN (041): bota karsi, odulsuz ve puansiz
  // ------------------------------------------------------------------
  // Govde: { "deck_id": "..." }. Anahtar 'training_mode' kapaliysa
  // veritabani reddeder (training_disabled).
  router.post('/training', (Request request) async {
    final userId = requireUserId(request);
    final body = await readJsonBody(request);
    final deckId = requireString(body, 'deck_id', label: 'Deste');

    final sonuc = await db.scalar(
      'select start_training_match(@userId::uuid, @deckId::uuid)',
      params: {'userId': userId, 'deckId': deckId},
    );
    return jsonOk(MatchFindResult.fromJson(RowMappers.asMap(sonuc)).toJson());
  });

  // ------------------------------------------------------------------
  // OGRETICI (042): 3 kisa mac, sonunda Gumus sandik
  // ------------------------------------------------------------------
  router.get('/tutorial', (Request request) async {
    final userId = requireUserId(request);
    final durum = await db.scalar(
      'select tutorial_status(@userId::uuid)',
      params: {'userId': userId},
    );
    return jsonOk(TutorialStatus.fromJson(RowMappers.asMap(durum)).toJson());
  });

  // 076: account-scoped FTUE checkpoints; not match results or rewards.
  // 095: cikis nedeni ve akademi surumu (2 = kisa akademi anahtari acik).
  Future<Response> akademiDurumu(String userId) async =>
      jsonOk(RowMappers.asMap(await db.scalar('select academy_state(@u::uuid)', params: {'u': userId})));
  router.get('/academy', (Request request) async => akademiDurumu(requireUserId(request)));
  // Govde: { "step": -1..17, "event"?: { "id", "name", "step", "exit" } }.
  // Olay once islenir: ayni istekteki -1, nedeni 'unknown' yapmasin.
  router.post('/academy', (Request request) async {
    final userId = requireUserId(request);
    final body = await readJsonBody(request);
    final step = body['step'];
    if (step != null && (step is! int || step < -1 || step > 17)) {
      throw const ApiException('Invalid academy step.', code: 'academy_invalid_step');
    }
    final event = body['event'];
    if (step == null && event == null) {
      throw const ApiException('Invalid academy step.', code: 'academy_invalid_step');
    }
    if (event != null) {
      if (!validAcademyEvent(event)) {
        throw const ApiException('Invalid academy event.', code: 'academy_invalid_event');
      }
      event as Map;
      await db.scalar(
        'select academy_event(@u::uuid, @id::uuid, @n, @s::int, @x::boolean)',
        params: {'u': userId, 'id': event['id'], 'n': event['name'], 's': event['step'], 'x': event['exit'] ?? false},
      );
    }
    if (step != null) {
      await db.scalar('select academy_save(@u::uuid, @s::int)', params: {'u': userId, 's': step});
    }
    return akademiDurumu(userId);
  });

  // Govde: { "deck_id": "..." }. Siradaki adimin macini hemen kurar.
  router.post('/tutorial/start', (Request request) async {
    final userId = requireUserId(request);
    final body = await readJsonBody(request);
    final deckId = requireString(body, 'deck_id', label: 'Deste');
    final sonuc = await db.scalar(
      'select start_tutorial_match(@userId::uuid, @deckId::uuid)',
      params: {'userId': userId, 'deckId': deckId},
    );
    return jsonOk(MatchFindResult.fromJson(RowMappers.asMap(sonuc)).toJson());
  });

  // ------------------------------------------------------------------
  // KUYRUKTAN CIK
  // ------------------------------------------------------------------
  router.post('/cancel', (Request request) async {
    final userId = requireUserId(request);
    // Eski istemci govde gondermez
    final arama = searchIdFrom(await readJsonBody(request));
    final sonuc = await db.scalar(
      arama == null ? 'select cancel_matchmaking(@userId::uuid)' : 'select matchmaking_cancel(@userId::uuid, @search::uuid)',
      params: {'userId': userId, 'search': ?arama},
    );
    return jsonOk(sonuc);
  });

  // ------------------------------------------------------------------
  // AKTIF MAC
  // ------------------------------------------------------------------
  router.get('/active', (Request request) async {
    final userId = requireUserId(request);
    final macId = await db.scalar(
      'select get_active_match_id(@userId::uuid)',
      params: {'userId': userId},
    );
    return jsonOk({'match_id': macId?.toString()});
  });

  // ------------------------------------------------------------------
  // MAC GECMISI
  // ------------------------------------------------------------------
  // Profil ekranindaki "son maclarim" listesi.
  //
  // GIZLILIK: p_user_id JWT'den geliyor; bir oyuncu baskasinin
  // gecmisini isteyemez.
  router.get('/history', (Request request) async {
    final userId = requireUserId(request);

    final limit = int.tryParse(
          request.url.queryParameters['limit'] ?? '',
        ) ??
        20;
    final offset = int.tryParse(
          request.url.queryParameters['offset'] ?? '',
        ) ??
        0;

    final satirlar = await db.query(
      'select * from get_match_history(@userId::uuid, @limit, @offset)',
      params: {'userId': userId, 'limit': limit, 'offset': offset},
    );

    return jsonOk({
      'matches': satirlar
          .map((r) => RowMappers.matchHistoryEntry(r).toJson())
          .toList(),
    });
  });

  // ------------------------------------------------------------------
  // RAKIBIN KADROSU (056) — yalniz bitmis ve oyuncunun katildigi mac
  // ------------------------------------------------------------------
  router.get('/<matchId>/opponent-squad', (Request request, String matchId) async {
    final userId = requireUserId(request);
    if (!RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(matchId)) {
      throw const ApiException('Mac bulunamadi.', status: 404, code: 'match_not_found');
    }
    return withRuleCodes(() async => jsonOk(RowMappers.asMap(await db.scalar(
          'select match_opponent_squad(@u::uuid, @m::uuid)',
          params: {'u': userId, 'm': matchId},
        ))));
  });

  // ------------------------------------------------------------------
  // MACIN DURUMU
  // ------------------------------------------------------------------
  router.get('/<matchId>/state', (Request request, String matchId) async {
    final userId = requireUserId(request);
    final durum = await db.scalar(
      'select get_match_state(@userId::uuid, @matchId::uuid)',
      params: {'userId': userId, 'matchId': matchId},
    );

    // Modelden gecirerek dogruluyoruz: eksik ya da yanlis adlandirilmis
    // bir alan olsaydi burada hemen fark ederdik.
    final harita = await _macModuEkle(db, userId, matchId, RowMappers.asMap(durum));
    return jsonOk(MatchState.fromJson(harita).toJson());
  });

  // ------------------------------------------------------------------
  // KENDI ELIM
  // ------------------------------------------------------------------
  // GIZLILIK: Bu uc nokta SADECE istegi yapan oyuncunun kartlarini doner.
  // Fonksiyona gecirilen p_user_id JWT'den geldigi icin bir oyuncu
  // rakibinin elini isteyemez.
  router.get('/<matchId>/hand', (Request request, String matchId) async {
    final userId = requireUserId(request);

    final kartlar = await db.query(
      // slug: kart görselinin değişmeyen kimliği (ad değişse de aynı yüz)
      'select h.*, c.slug from get_my_hand(@userId::uuid, @matchId::uuid) h '
      'left join cards c on c.id = h.card_id',
      params: {'userId': userId, 'matchId': matchId},
    );

    return jsonOk({
      'cards': kartlar.map((r) => RowMappers.handCard(r).toJson()).toList(),
    });
  });

  // ------------------------------------------------------------------
  // HAMLE GECMISI (acik bilgi, iki taraf da gorebilir)
  // ------------------------------------------------------------------
  router.get('/<matchId>/moves', (Request request, String matchId) async {
    final userId = requireUserId(request);

    // Oyuncu bu macin tarafi mi?
    final yetki = await db.queryOne(
      '''
      select 1 from matches
      where id = @matchId::uuid
        and (player1_id = @userId::uuid or player2_id = @userId::uuid)
      ''',
      params: {'matchId': matchId, 'userId': userId},
    );
    if (yetki == null) {
      throw const ApiException('Bu macin oyuncusu degilsiniz.', status: 403);
    }

    final hamleler = await db.query(
      '''
      select mm.round_number, mm.user_id, mm.is_lead, mm.is_pass,
             mm.position, mm.tier, mm.power, mm.chemistry, mm.created_at,
             mm.user_card_id, c.full_name, c.image_url, mm.tactic_bonus,
             -- Görsel kimlik: rakip kartın 2D yüzü koleksiyondakiyle
             -- aynı çizilsin (kart zaten masada açık; gizli bilgi değil)
             mm.card_id, c.slug, c.club, c.nationality,
             -- GIZLILIK: rakibin taktigi, o tur cozulene kadar gonderilmez.
             -- (Turu acan taktigini secip bekliyorken cevap veren onu
             -- gorebilseydi her zaman karsi taktigi secerdi.)
             case
               when mm.user_id = @userId::uuid
                 or exists (select 1 from match_rounds r
                            where r.match_id = mm.match_id
                              and r.round_number = mm.round_number)
               then mm.tactic
               else null
             end as tactic
      from match_moves mm
      join matches mt on mt.id = mm.match_id
      left join cards c on c.id = mm.card_id
      where mm.match_id = @matchId::uuid
        -- 039 GIZLILIK: es zamanli surumde (4) rakibin bu turdaki hamlesi
        -- (kart dahil) tur cozulene kadar HIC gonderilmez. Eski surumlerde
        -- acanin karti zaten acikti; orada yalniz taktik gizli (yukarida).
        and (mm.user_id = @userId::uuid
             or not rules_simultaneous(mt.rules_version)
             or exists (select 1 from match_rounds r
                        where r.match_id = mm.match_id and r.round_number = mm.round_number))
      order by mm.round_number, mm.is_lead desc
      ''',
      params: {'matchId': matchId, 'userId': userId},
    );

    final turlar = await db.query(
      '''
      select round_number, winner_id, is_draw, cards_won, resolved_at
      from match_rounds
      where match_id = @matchId::uuid
      order by round_number
      ''',
      params: {'matchId': matchId},
    );

    return jsonOk(
      MatchHistory(
        moves: hamleler.map((m) => RowMappers.move(m, userId)).toList(),
        rounds: turlar.map(RowMappers.round).toList(),
      ).toJson(),
    );
  });

  // ------------------------------------------------------------------
  // MAC SONUCU
  // ------------------------------------------------------------------
  // Sadece BITMIS maclar icin. Kaybedilen/kazanilan kartlari ve
  // guncel profili doner.
  router.get('/<matchId>/result', (Request request, String matchId) async {
    final userId = requireUserId(request);

    final sonuc = await db.scalar(
      'select get_match_result(@userId::uuid, @matchId::uuid)',
      params: {'userId': userId, 'matchId': matchId},
    );

    // Lig etkisi (022): mac oncesi/sonrasi puan sunucuda kayitli.
    // Eski maclarda null doner; o zaman alan bos gider.
    final ligDegisimi = await db.scalar(
      'select get_match_league_change(@userId::uuid, @matchId::uuid)',
      params: {'userId': userId, 'matchId': matchId},
    );

    final ozet = RowMappers.matchResult(
      await _macModuEkle(db, userId, matchId, RowMappers.asMap(sonuc)),
    );
    return jsonOk(
      ozet
          .copyWith(
            leagueChange: ligDegisimi == null
                ? null
                : MatchLeagueChange.fromJson(RowMappers.asMap(ligDegisimi)),
          )
          .toJson(),
    );
  });

  // ------------------------------------------------------------------
  // KART OYNA
  // ------------------------------------------------------------------
  // Govde: { "user_card_id": "...", "tactic": "high_press" }
  //        veya  {} / null  -> PAS
  //
  // "tactic" istege baglidir (yoksa 'none'). Gecerliligini ve enerjinin
  // yetip yetmedigini play_card() veritabaninda dogrular; burada sadece
  // tipini kontrol ediyoruz.
  router.post('/<matchId>/play', (Request request, String matchId) async {
    final userId = requireUserId(request);
    final body = await readJsonBody(request);

    final kartId = body['user_card_id'];
    final kart = (kartId is String && kartId.isNotEmpty) ? kartId : null;

    final taktikHam = body['tactic'];
    if (taktikHam != null && taktikHam is! String) {
      throw const ApiException('Gecersiz taktik.', status: 400);
    }
    final taktik = (taktikHam as String?) ?? MatchTactic.none.code;

    final sonuc = await db.scalar(
      kart == null
          ? 'select play_card(@userId::uuid, @matchId::uuid, null, @tactic)'
          : 'select play_card(@userId::uuid, @matchId::uuid, @cardId::uuid, @tactic)',
      params: {
        'userId': userId,
        'matchId': matchId,
        'tactic': taktik,
        if (kart != null) 'cardId': kart,
      },
    );

    return jsonOk(PlayCardResult.fromJson(RowMappers.asMap(sonuc)).toJson());
  });

  // ------------------------------------------------------------------
  // SURE ASIMI TALEBI
  // ------------------------------------------------------------------
  router.post('/<matchId>/timeout', (Request request, String matchId) async {
    final userId = requireUserId(request);
    // 039: es zamanli macta sure asimini zamanlayici yurutur; istemci
    // ayni islemi hemen tetikleyebilir (yalniz kendi macinda).
    final esZamanli = await db.scalar(
      '''select rules_simultaneous(rules_version) from matches
         where id = @matchId::uuid and (player1_id = @userId::uuid or player2_id = @userId::uuid)''',
      params: {'matchId': matchId, 'userId': userId},
    );
    if (esZamanli == true) {
      final durum = await db.scalar('select advance_simultaneous_match(@matchId::uuid)', params: {'matchId': matchId});
      return jsonOk({'status': durum});
    }
    final sonuc = await db.scalar(
      'select claim_turn_timeout(@userId::uuid, @matchId::uuid)',
      params: {'userId': userId, 'matchId': matchId},
    );
    return jsonOk(sonuc);
  });

  // ------------------------------------------------------------------
  // MEVKI SEC (039, es zamanli surum 4)
  // ------------------------------------------------------------------
  // Govde: { "position": "MID" }. Yalniz inisiyatif sahibi, mevki asamasinda.
  router.post('/<matchId>/position', (Request request, String matchId) async {
    final userId = requireUserId(request);
    final body = await readJsonBody(request);
    final mevki = requireString(body, 'position', label: 'Mevki');
    if (!const {'GK', 'DEF', 'MID', 'FWD'}.contains(mevki)) {
      throw const ApiException('Gecersiz mevki.', status: 400);
    }
    final sonuc = await db.scalar(
      'select choose_position(@userId::uuid, @matchId::uuid, @pos::card_position)',
      params: {'userId': userId, 'matchId': matchId, 'pos': mevki},
    );
    return jsonOk(sonuc);
  });

  // ------------------------------------------------------------------
  // KIRILMA ANI (097): biten maçtan tek tur + denenebilir hamleler.
  // Yalniz okur; anahtar kapaliysa ya da kayit yetersizse null doner.
  // ------------------------------------------------------------------
  router.get('/<matchId>/turning-point', (Request request, String matchId) async {
    final an = await db.scalar(
      'select match_turning_point(@userId::uuid, @matchId::uuid)',
      params: {'userId': requireUserId(request), 'matchId': matchId},
    );
    if (an != null) await _say(db, 'turning_point', 'shown');
    return jsonOk({'turning_point': an == null ? null : RowMappers.asMap(an)});
  });
  router.post('/<matchId>/turning-point/tried', (Request request, String matchId) async {
    requireUserId(request);
    await _say(db, 'turning_point', 'tried');
    return jsonOk({'ok': true});
  });

  // ------------------------------------------------------------------
  // RÖVANŞ (102): biten dostluk maçından. Kuralları veritabanı belirler.
  //   GET  durum (soran oyuncuyu "burada" sayar)
  //   POST iste ya da karşı tarafın isteğini kabul et
  //   POST /close reddet, vazgeç ya da ekrandan ayrıl
  // Hata kodları: rematch_closed, rematch_busy, rematch_deck,
  // rematch_opponent_away, rematch_opponent_busy, rematch_opponent_deck
  // ------------------------------------------------------------------
  Future<Response> rematch(Request request, String matchId, String sql) {
    final params = {'u': requireUserId(request), 'm': requireMatchUuid(matchId)};
    return withRuleCodes(() async => jsonOk(RowMappers.asMap(await db.scalar(sql, params: params))));
  }

  router.get('/<matchId>/rematch', (Request request, String matchId) =>
      rematch(request, matchId, 'select friend_rematch_state(@u::uuid, @m::uuid)'));
  router.post('/<matchId>/rematch', (Request request, String matchId) =>
      rematch(request, matchId, 'select friend_rematch_request(@u::uuid, @m::uuid)'));
  router.post('/<matchId>/rematch/close', (Request request, String matchId) =>
      rematch(request, matchId, 'select friend_rematch_close(@u::uuid, @m::uuid)'));

  // ------------------------------------------------------------------
  // TESLIM OL
  // ------------------------------------------------------------------
  router.post('/<matchId>/surrender', (Request request, String matchId) async {
    final userId = requireUserId(request);
    final sonuc = await db.scalar(
      'select surrender_match(@userId::uuid, @matchId::uuid)',
      params: {'userId': userId, 'matchId': matchId},
    );
    return jsonOk(sonuc);
  });

  return router;
}

/// Biçimi bozuk maç kimliği veritabanına gitmeden 404 olur.
String requireMatchUuid(String id) {
  if (!RegExp(r'^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$').hasMatch(id)) {
    throw const ApiException('Maç bulunamadı.', status: 404, code: 'match_not_found');
  }
  return id;
}

/// 097: oyuncu bilgisi içermeyen günlük sayaç; hata isteği bozmaz.
Future<void> _say(Database db, String ozellik, String olay) async {
  try {
    await db.scalar('select feature_count(@f, @e)', params: {'f': ozellik, 'e': olay});
  } catch (e) {
    // ignore: avoid_print
    print('[SAYAC] $ozellik/$olay yazilamadi: $e');
  }
}

/// 095: istemciden gelen akademi olayı geçerli mi?
bool validAcademyEvent(Object? e) {
  if (e is! Map) return false;
  final name = e['name'], step = e['step'], exit = e['exit'] ?? false, id = e['id'];
  const exits = {'skipped', 'bot_match', 'core_completed', 'completed'};
  if (exit is! bool || step is! int || step < 0 || step > 17) return false;
  if (!exits.contains(name) && (exit || !const {'paused', 'replayed', 'free_move'}.contains(name))) return false;
  return id is String && RegExp(r'^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$').hasMatch(id);
}

/// 041: maçın türünü ('ranked' | 'training' | 'tutorial') yanıta ekler.
/// Antrenman ve öğreticide rakip "Bot" olarak gösterilir (kullanıcı
/// kararı); dereceli bottaki rastgele ad olduğu gibi kalır.
Future<Map<String, dynamic>> _macModuEkle(
  Database db,
  String userId,
  String matchId,
  Map<String, dynamic> harita,
) async {
  final satir = await db.queryOne(
    'select m.mode, m.tutorial_step, g.card_transfer, '
    '(select c.stage from weekend_cup_matches c where c.match_id = m.id) as cup_stage, '
    '(select g2.code from daily_match_plays d join daily_match_modes g2 on g2.weekday = extract(isodow from d.day)::int '
    'where d.match_id = m.id limit 1) as event_mode, '
    '(select d.coins from daily_match_plays d where d.match_id = m.id and d.user_id = @userId::uuid) as event_coins, '
    // 120: günün maçında rakip gerçek oyuncu olabilir
    'not exists (select 1 from users u where u.id in (m.player1_id, m.player2_id) and u.is_bot) as human_rival, '
    '(select p.slot from match_series_plays p where p.match_id = m.id) as series_slot, '
    '(select p.points from match_series_plays p where p.match_id = m.id) as series_points, '
    '(select p.coins from match_series_plays p where p.match_id = m.id) as series_coins '
    'from matches m left join game_rule_versions g on g.version = m.rules_version '
    'where m.id = @matchId::uuid',
    params: {'matchId': matchId, 'userId': userId},
  );
  final sonuc = Map<String, dynamic>.from(harita);
  sonuc['mode'] = satir?['mode']?.toString() ?? 'ranked';
  sonuc['tutorial_step'] = satir?['tutorial_step'];
  sonuc['cup_stage'] = satir?['cup_stage']; // 100
  sonuc['event_mode'] = satir?['event_mode']; // 106
  sonuc['event_coins'] = satir?['event_coins']; // 106
  sonuc['series_slot'] = satir?['series_slot']; // 107
  sonuc['series_points'] = satir?['series_points']; // 107
  sonuc['series_coins'] = satir?['series_coins']; // 107
  // Maçın kural sürümünde kart el değiştirir mi? (sonuç ekranı metni için)
  sonuc['card_transfer'] = satir?['card_transfer'];
  if (opponentNameHidden(sonuc['mode'].toString(), humanRival: satir?['human_rival'] == true) && sonuc['opponent'] is Map) {
    final rakip = Map<String, dynamic>.from(sonuc['opponent'] as Map);
    rakip['username'] = 'Bot';
    rakip['avatar_url'] = null;
    sonuc['opponent'] = rakip;
  }
  return sonuc;
}

/// Rakibin adı gizlenip "Bot" mu yazılır? Antrenman ve öğreticide rakip
/// gerçekten bottur; dereceli ve arkadaş maçında gerçek ad görünür.
/// 120: Günün Maçı'nda rakip gerçek oyuncuysa adı görünür.
bool opponentNameHidden(String mode, {bool humanRival = false}) =>
    !humanRival && (mode == 'training' || mode == 'tutorial');
