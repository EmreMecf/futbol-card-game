import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import 'purchase_events.dart' show SqlCall;
import '../utils/api_response.dart';
import '../utils/row_mappers.dart';
import '../utils/rule_errors.dart';

final _kimlik = RegExp(r'^[a-z0-9_]{3,60}$');

/// Rol hatası 403, diğer kural hataları 409 / 404
Future<Response> _yetkili(Future<Response> Function() is_) async {
  try {
    return await withRuleCodes(is_);
  } on ApiException catch (e) {
    if (e.code == 'admin_forbidden') {
      throw const ApiException('Bu islem icin yetkin yok.', status: 403, code: 'admin_forbidden');
    }
    rethrow;
  }
}

String _gerekce(Map<String, dynamic> g) => (g['reason'] ?? '').toString();

final _uuid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

String _oyuncu(String id) {
  if (!_uuid.hasMatch(id)) throw const ApiException('Oyuncu bulunamadi.', status: 404, code: 'player_not_found');
  return id;
}

/// Tam sayı değilse (ör. "12a", 1.5) 0 değil hata: yanlış miktar sessizce yutulmasın.
int _tamsayi(Object? v) {
  if (v == null || v == '') return 0;
  final n = v is int ? v : int.tryParse(v.toString().trim());
  if (n == null || n.abs() > 100000000) {
    throw const ApiException('Miktar tam sayi olmali.', status: 400, code: 'invalid_amount');
  }
  return n;
}

String _kontrol(String v, String kod) {
  if (!_kimlik.hasMatch(v)) throw ApiException('Kayit bulunamadi.', status: 404, code: kod);
  return v;
}

/// 064/069 — MONETİZASYON YÖNETİMİ (ayrı yönetici oturumu + veritabanında rol).
/// Değiştiren istekler son 5 dakikada yeniden doğrulama ister (acil kapatma
/// hariç); gerçek para açan istekler ayrıca onay ifadesi ister.
///
/// Roller (`admin_users`, yalnız veritabanından verilir):
///   viewer: okuma · operator: ayar, teklif, acil kapatma, deney ·
///   owner: ek olarak gerçek para (satın alma bayrakları, ürünü yayına alma).
///
///   GET  `/api/admin/monetization/overview`
///   GET  `/api/admin/monetization/metrics?days=7`
///   POST `/api/admin/monetization/config`            `{patch, reason}`
///   POST `/api/admin/monetization/kill-switch`       `{reason}`
///   POST `/api/admin/monetization/products/<id>`     `{status, reason}`
///   POST `/api/admin/monetization/offers/<id>`       `{patch, reason}`
///   GET/POST `/api/admin/monetization/emotes`         emoji ayarları `{patch, reason}`
///   POST `/api/admin/monetization/experiments`       `{key, description, variants, reason}`
///   POST `/api/admin/monetization/experiments/<key>` `{status, reason}`
///   GET  `/api/admin/monetization/experiments/<key>`  rapor
///   GET  `/api/admin/monetization/players/overview`  089: üye, aktif, canlı, ekonomi
///   GET  `/api/admin/monetization/players` (q, status, sort, page, size)
///   GET  `/api/admin/monetization/players/<id>`
///   POST `/api/admin/monetization/players/<id>/grant`  `{coins, gems, key, reason}` (owner)
///   POST `/api/admin/monetization/players/<id>/ban`    `{banned, reason}` (operator)
///   POST `/api/admin/monetization/players/<id>/rename` `{reason}` (operator)
///
/// Her değişiklik değiştirilemez denetim kaydına (gerekçeyle) yazılır.
/// Rol denetimi SQL'de: sunucu yalnız taşır.
Router monetizationAdminRoutes(SqlCall sql) {
  final router = Router();

  Future<Response> cagir(String metin, Map<String, dynamic> params) =>
      _yetkili(() async => jsonOk(RowMappers.asMap(await sql(metin, params: params))));

  router.get('/overview', (Request r) {
    final u = requireUserId(r);
    return cagir('select admin_monetization_overview(@u::uuid)', {'u': u});
  });

  router.get('/metrics', (Request r) {
    final u = requireUserId(r);
    final gun = int.tryParse(r.url.queryParameters['days'] ?? '') ?? 7;
    return cagir('select admin_monetization_metrics(@u::uuid, @d)', {'u': u, 'd': gun});
  });

  // 067: elde tutma, ARPDAU/ARPPU, dönüşüm, reklam doluluk, segmentler.
  // Veritabanında olmayan metrik (eCPM, reklam geliri) null döner.
  router.get('/analytics', (Request r) {
    final u = requireUserId(r);
    final gun = int.tryParse(r.url.queryParameters['days'] ?? '') ?? 30;
    return cagir('select admin_analytics(@u::uuid, @d)', {'u': u, 'd': gun});
  });

  // 090: yeni oyuncu hunisi (kayıt → akademi → ilk maç → ... → D1/D7),
  // toplam, platform ve ülke kırılımı.
  router.get('/funnel', (Request r) {
    final u = requireUserId(r);
    final gun = int.tryParse(r.url.queryParameters['days'] ?? '') ?? 30;
    return cagir('select admin_funnel(@u::uuid, @d)', {'u': u, 'd': gun});
  });

  // 096: ilk hamle, ilk maç, ikinci maç ve D1/D7 (pay/payda ayrı)
  router.get('/first-session', (Request r) {
    final u = requireUserId(r);
    final gun = int.tryParse(r.url.queryParameters['days'] ?? '') ?? 30;
    return cagir('select admin_first_session(@u::uuid, @d)', {'u': u, 'd': gun});
  });

  // 117: aynı kişilerin zaman sırasıyla izlendiği yeni oyuncu yolu
  router.get('/onboarding-path', (Request r) {
    final u = requireUserId(r);
    final gun = int.tryParse(r.url.queryParameters['days'] ?? '') ?? 30;
    return cagir('select admin_onboarding_path(@u::uuid, @d)', {'u': u, 'd': gun});
  });

  // 098: V2 özelliklerinin oyuncusuz günlük sayaçları
  router.get('/feature-counters', (Request r) {
    final u = requireUserId(r);
    final gun = int.tryParse(r.url.queryParameters['days'] ?? '') ?? 30;
    return cagir('select admin_feature_counters(@u::uuid, @d)', {'u': u, 'd': gun});
  });

  router.post('/config', (Request r) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    final yama = g['patch'];
    if (yama is! Map) throw const ApiException('patch nesne olmali.', status: 400, code: 'invalid_config');
    // Gerçek para açmak: owner (SQL denetler) VE açık onay ifadesi
    if (opensRealMoney(yama)) _paraOnayi(g);
    return cagir('select admin_set_monetization_config(@u::uuid, @p::jsonb, @g)', {
      'u': u,
      'p': jsonEncode(g['patch']),
      'g': _gerekce(g),
    });
  });

  router.post('/kill-switch', (Request r) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    return cagir('select admin_kill_switch(@u::uuid, @g)', {'u': u, 'g': _gerekce(g)});
  });

  router.post('/products/<id>', (Request r, String id) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    if (g['status'] == 'active') _paraOnayi(g);
    return cagir('select admin_set_product_status(@u::uuid, @i, @s, @g)', {
      'u': u,
      'i': _kontrol(id, 'product_not_found'),
      's': (g['status'] ?? '').toString(),
      'g': _gerekce(g),
    });
  });

  router.post('/offers/<id>', (Request r, String id) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    if (g['patch'] is! Map) throw const ApiException('patch nesne olmali.', status: 400, code: 'invalid_offer');
    return cagir('select admin_update_cosmetic_offer(@u::uuid, @i, @p::jsonb, @g)', {
      'u': u,
      'i': _kontrol(id, 'offer_not_found'),
      'p': jsonEncode(g['patch']),
      'g': _gerekce(g),
    });
  });

  // 074: kozmetik kataloğu, ürün/teklif oluşturma, sezon ödülü atama.
  // Bütün denetimler SQL'de (paketli görsel, sürüm, başlamamış sezon).
  router.get('/catalog', (Request r) {
    final u = requireUserId(r);
    return cagir('select admin_cosmetic_catalog(@u::uuid)', {'u': u});
  });

  router.post('/catalog', (Request r) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    return cagir('select admin_create_cosmetic(@u::uuid, @s, @n, @d, @r, @g)', {
      'u': u,
      's': _kontrol((g['slug'] ?? '').toString(), 'asset_missing'),
      'n': (g['name'] ?? '').toString(),
      'd': (g['description'] ?? '').toString(),
      'r': (g['rarity'] ?? '').toString(),
      'g': _gerekce(g),
    });
  });

  router.post('/catalog/<slug>', (Request r, String slug) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    if (g['patch'] is! Map) throw const ApiException('patch nesne olmali.', status: 400, code: 'invalid_item');
    return cagir('select admin_update_cosmetic(@u::uuid, @s, @p::jsonb, @g)', {
      'u': u,
      's': _kontrol(slug, 'item_not_found'),
      'p': jsonEncode(g['patch']),
      'g': _gerekce(g),
    });
  });

  router.post('/offer-create', (Request r) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    final fiyat = g['price_gems'];
    if (fiyat is! int) throw const ApiException('price_gems sayi olmali.', status: 400, code: 'invalid_offer');
    return cagir('select admin_create_cosmetic_offer(@u::uuid, @o, @s, @f, @g)', {
      'u': u,
      'o': (g['offer'] ?? '').toString(),
      's': (g['slug'] ?? '').toString(),
      'f': fiyat,
      'g': _gerekce(g),
    });
  });

  router.post('/season-rewards', (Request r) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    final sezon = g['season_number'], kademe = g['tier'];
    if (sezon is! int || kademe is! int) {
      throw const ApiException('Sezon ve kademe sayi olmali.', status: 400, code: 'invalid_item');
    }
    final slug = (g['slug'] ?? '').toString();
    return cagir('select admin_set_season_reward(@u::uuid, @s, @t, nullif(@i, \'\'), @g)', {
      'u': u,
      's': sezon,
      't': kademe,
      'i': slug,
      'g': _gerekce(g),
    });
  });

  // 070: maç içi emoji ayarları (açık/kapalı, deste, bekleme, sınır, süre)
  router.get('/emotes', (Request r) {
    final u = requireUserId(r);
    return cagir('select admin_emote_settings(@u::uuid)', {'u': u});
  });

  router.post('/emotes', (Request r) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    if (g['patch'] is! Map) throw const ApiException('patch nesne olmali.', status: 400, code: 'invalid_config');
    return cagir('select admin_set_emote_settings(@u::uuid, @p::jsonb, @g)', {
      'u': u,
      'p': jsonEncode(g['patch']),
      'g': _gerekce(g),
    });
  });

  router.post('/experiments', (Request r) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    if (g['variants'] is! List) {
      throw const ApiException('variants dizi olmali.', status: 400, code: 'invalid_experiment');
    }
    return cagir('select admin_create_experiment(@u::uuid, @k, @d, @v::jsonb, @g)', {
      'u': u,
      'k': (g['key'] ?? '').toString(),
      'd': (g['description'] ?? '').toString(),
      'v': jsonEncode(g['variants']),
      'g': _gerekce(g),
    });
  });

  router.post('/experiments/<key>', (Request r, String key) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    return cagir('select admin_set_experiment_status(@u::uuid, @k, @s, @g)', {
      'u': u,
      'k': _kontrol(key, 'experiment_not_found'),
      's': (g['status'] ?? '').toString(),
      'g': _gerekce(g),
    });
  });

  router.get('/experiments/<key>', (Request r, String key) {
    final u = requireUserId(r);
    return cagir('select admin_experiment_report(@u::uuid, @k)', {'u': u, 'k': _kontrol(key, 'experiment_not_found')});
  });

  // 069: sayfalı, filtreli listeler (yetki SQL'de: yönetici listesi owner)
  router.get('/list/<resource>', (Request r, String resource) {
    final u = requireUserId(r);
    final q = r.url.queryParameters;
    return cagir('select admin_list(@u::uuid, @k, @f::jsonb, @p, @s)', {
      'u': u,
      'k': _kontrol(resource, 'invalid_resource'),
      'f': jsonEncode({
        for (final a in const ['q', 'status'])
          if ((q[a] ?? '').isNotEmpty) a: q[a]!.length > 100 ? q[a]!.substring(0, 100) : q[a],
        if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(q['from'] ?? '')) 'from': q['from'],
      }),
      'p': (int.tryParse(q['page'] ?? '') ?? 1).clamp(1, 100000),
      's': (int.tryParse(q['size'] ?? '') ?? 25).clamp(1, 500),
    });
  });

  // ---- 089: OYUNCULAR ----
  router.get('/players/overview', (Request r) {
    final u = requireUserId(r);
    return cagir('select admin_players_overview(@u::uuid)', {'u': u});
  });

  router.get('/players', (Request r) {
    final u = requireUserId(r);
    final q = r.url.queryParameters;
    final ara = (q['q'] ?? '').trim();
    return cagir('select admin_players_list(@u::uuid, @q, @d, @o, @p, @s)', {
      'u': u,
      'q': ara.length > 100 ? ara.substring(0, 100) : ara,
      'd': q['status'] ?? '',
      'o': q['sort'] ?? 'created',
      'p': (int.tryParse(q['page'] ?? '') ?? 1).clamp(1, 100000),
      's': (int.tryParse(q['size'] ?? '') ?? 25).clamp(1, 500),
    });
  });

  router.get('/players/<id>', (Request r, String id) {
    final u = requireUserId(r);
    return cagir('select admin_player_detail(@u::uuid, @i::uuid)', {'u': u, 'i': _oyuncu(id)});
  });

  // Altın / elmas ver ya da düzelt (owner). `key` istemcide üretilir:
  // aynı istek iki kez gelirse ikincisi bakiyeye dokunmaz.
  router.post('/players/<id>/grant', (Request r, String id) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    return cagir('select admin_grant(@u::uuid, @i::uuid, @c, @e, @g, @k)', {
      'u': u,
      'i': _oyuncu(id),
      'c': _tamsayi(g['coins']),
      'e': _tamsayi(g['gems']),
      'g': _gerekce(g),
      'k': (g['key'] ?? '').toString(),
    });
  });

  router.post('/players/<id>/ban', (Request r, String id) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    return cagir('select admin_set_ban(@u::uuid, @i::uuid, @b, @g)',
        {'u': u, 'i': _oyuncu(id), 'b': g['banned'] == true, 'g': _gerekce(g)});
  });

  // 095: deneme hesabını ölçüm raporlarından çıkar
  router.post('/players/<id>/metrics', (Request r, String id) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    return cagir('select admin_set_metrics_excluded(@u::uuid, @i::uuid, @b, @g)',
        {'u': u, 'i': _oyuncu(id), 'b': g['excluded'] == true, 'g': _gerekce(g)});
  });

  router.post('/players/<id>/rename', (Request r, String id) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    return cagir('select admin_rename_player(@u::uuid, @i::uuid, @g)', {'u': u, 'i': _oyuncu(id), 'g': _gerekce(g)});
  });

  router.post('/roles', (Request r) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    return _yetkili(() async {
      return jsonOk(RowMappers.asMap(await sql('select admin_set_role(@u::uuid, @l, @r, @g)', params: {
        'u': u,
        'l': (g['login'] ?? '').toString(),
        'r': g['role']?.toString(),
        'g': _gerekce(g),
      })));
    });
  });

  // 088: oyuncu bildirimini çöz (dismiss | resolve | rename | ban); operator
  router.post('/reports/<id>', (Request r, String id) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    if (!RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(id)) {
      throw const ApiException('Bildirim bulunamadi.', status: 404, code: 'report_not_found');
    }
    return cagir('select admin_resolve_report(@u::uuid, @i::uuid, @a, @g)', {
      'u': u,
      'i': id,
      'a': (g['action'] ?? '').toString(),
      'g': _gerekce(g),
    });
  });

  router.post('/unlock', (Request r) async {
    final u = requireUserId(r);
    final g = await readJsonBody(r);
    return _yetkili(() async {
      await sql('select admin_unlock(@u::uuid, @l, @g)',
          params: {'u': u, 'l': (g['login'] ?? '').toString(), 'g': _gerekce(g)});
      return jsonOk({'ok': true});
    });
  });

  return router;
}

/// Gerçek para açan işlemlerde kullanıcının yazdığı açık onay
const realMoneyPhrase = 'GERCEK PARA AC';

bool opensRealMoney(Map<dynamic, dynamic> patch) => const [
      'iap_enabled',
      'gem_packs_enabled',
      'starter_pack_enabled',
      'premium_season_pass_enabled'
    ].any((k) => patch[k] == true);

void _paraOnayi(Map<String, dynamic> g) {
  if (g['confirm'] != realMoneyPhrase) {
    throw const ApiException('Gercek parayi acmak icin onay ifadesi gerekli: $realMoneyPhrase',
        status: 400, code: 'money_confirmation_required');
  }
}
