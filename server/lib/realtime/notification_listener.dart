import 'dart:async';
import 'dart:convert';

import 'package:postgres/postgres.dart';

import '../db/database.dart';
import 'ws_hub.dart';

/// PostgreSQL'in NOTIFY bildirimlerini dinler ve ilgili oyunculara
/// WebSocket uzerinden iletir.
///
/// AKIS:
///   1. Veritabaninda bir sey degisir (sira rakibe gecer)
///   2. Trigger  -> pg_notify('match_events', {...})
///   3. BU SINIF -> bildirimi alir
///   4. WsHub    -> iki oyuncuya da mesaj gonderir
///   5. Flutter  -> get_match_state cagirip ekrani gunceller
///
/// NEDEN DETAY GONDERMIYORUZ?
/// Bildirim sadece "hangi macta ne oldu" der. Uygulamanin detayi ayrica
/// istemesi gerekir. Bunun iki faydasi var:
///   * pg_notify'in 8000 baytlik siniri asilmaz,
///   * bildirim kanalindan yanlislikla gizli veri (rakibin eli) sizamaz.
class NotificationListener {
  final Database _db;
  final WsHub _hub;

  StreamSubscription<String>? _macAboneligi;
  StreamSubscription<String>? _kuyrukAboneligi;
  StreamSubscription<String>? _ekonomiAboneligi;
  StreamSubscription<String>? _sosyalAboneligi;

  /// Yoklama araligi ve yeniden baglanma beklemesi (test icin kisaltilir)
  final Duration heartbeat;
  final Duration retryDelay;

  Timer? _yoklama;
  bool _durduruldu = false;

  NotificationListener(
    this._db,
    this._hub, {
    this.heartbeat = const Duration(seconds: 30),
    this.retryDelay = const Duration(seconds: 2),
  });

  Future<void> start() async {
    _dinle(_db.listenConnection);
    // ignore: avoid_print
    print('[NOTIFY] Veritabani bildirimleri dinleniyor.');
  }

  /// Baglanti koparsa (veritabani bakimi, ag kesintisi) kendini yeniler.
  /// Yenilenmezse oyuncularin soketi acik kalir ama rakip hamlesi hic gelmez:
  /// uygulama yalniz SOKET kopukken yokladigi icin butun maclar donar.
  void _dinle(Connection conn) {
    _abone(conn);
    unawaited(conn.closed.then((_) => _koptu(conn), onError: (Object _) => _koptu(conn)));

    // Sessizce olen baglanti (karsi taraf kapanis gondermeden gider) ancak
    // sorgu cevapsiz kalinca anlasilir.
    _yoklama?.cancel();
    _yoklama = Timer.periodic(heartbeat, (_) async {
      try {
        await conn.execute('select 1').timeout(const Duration(seconds: 10));
      } catch (_) {
        _koptu(conn);
      }
    });
  }

  Connection? _aktif;

  Future<void> _koptu(Connection kopan) async {
    // Ayni kopmayi hem kapanis hem yoklama bildirebilir: bir kez isle
    if (_durduruldu || !identical(kopan, _aktif)) return;
    _aktif = null;
    _yoklama?.cancel();
    // ignore: avoid_print
    print('[NOTIFY] Dinleme baglantisi koptu, yenileniyor.');
    await _abonelikleriBirak();

    while (!_durduruldu) {
      try {
        final yeni = await _db.reopenListenConnection();
        if (_durduruldu) return;
        _dinle(yeni);
        // Kopukken kacan olaylar geri gelmez. Soketler kapaninca uygulama
        // kendiliginden yeniden baglanir ve mac durumunu sunucudan ceker.
        _hub.disconnectAll();
        // ignore: avoid_print
        print('[NOTIFY] Dinleme baglantisi yenilendi.');
        return;
      } catch (e) {
        // ignore: avoid_print
        print('[NOTIFY] Dinleme baglantisi acilamadi: ${e.runtimeType}');
        await Future<void>.delayed(retryDelay);
      }
    }
  }

  void _abone(Connection conn) {
    _aktif = conn;

    // ---- MAC OLAYLARI ----
    _macAboneligi = conn.channels['match_events'].listen(
      _handleMatchEvent,
      onError: (Object e) {
        // ignore: avoid_print
        print('[NOTIFY] match_events hatasi: $e');
      },
    );

    // ---- ESLESTIRME OLAYLARI ----
    _kuyrukAboneligi = conn.channels['queue_events'].listen(
      _handleQueueEvent,
      onError: (Object e) {
        // ignore: avoid_print
        print('[NOTIFY] queue_events hatasi: $e');
      },
    );

    // ---- EKONOMI OLAYLARI (031: sandik verildi) ----
    _ekonomiAboneligi = conn.channels['economy_events'].listen(
      _handleEconomyEvent,
      onError: (Object e) {
        // ignore: avoid_print
        print('[NOTIFY] economy_events hatasi: $e');
      },
    );

    // ---- SOSYAL OLAYLAR (058: dostluk maci daveti) ----
    _sosyalAboneligi = conn.channels['social_events'].listen(
      _handleSocialEvent,
      onError: (Object e) {
        // ignore: avoid_print
        print('[NOTIFY] social_events hatasi: $e');
      },
    );
  }

  void _handleMatchEvent(String payload) {
    try {
      final veri = jsonDecode(payload) as Map<String, dynamic>;

      // 070: emoji yalnız rakibe gider ve yalnız kimlik taşır
      if (veri['event'] == 'emote_received') {
        final hedef = veri['target']?.toString();
        if (hedef == null) return;
        _hub.sendTo(hedef, {
          'type': 'emote_received',
          'match_id': veri['match_id'],
          'user_id': veri['from'],
          'emote_id': veri['emote_id'],
          'at': veri['at'],
        });
        return;
      }

      final p1 = veri['player1']?.toString();
      final p2 = veri['player2']?.toString();

      final mesaj = {
        'type': veri['event'],
        'match_id': veri['match_id'],
        'at': veri['at'],
      };

      _hub.sendToMany([if (p1 != null) p1, if (p2 != null) p2], mesaj);
    } catch (e) {
      // ignore: avoid_print
      print('[NOTIFY] match_events cozulemedi: $e | $payload');
    }
  }

  void _handleQueueEvent(String payload) {
    try {
      final veri = jsonDecode(payload) as Map<String, dynamic>;
      final userId = veri['user_id']?.toString();
      if (userId == null) return;

      _hub.sendTo(userId, {
        'type': 'queue_updated',
        'status': veri['status'],
        'match_id': veri['match_id'],
        'at': veri['at'],
      });
    } catch (e) {
      // ignore: avoid_print
      print('[NOTIFY] queue_events cozulemedi: $e | $payload');
    }
  }

  /// Sandik verildi -> yalniz o oyuncuya. Baglanti kopuksa kayip
  /// olmaz: istemci GET /api/chests ile toparlar.
  void _handleEconomyEvent(String payload) {
    try {
      final veri = jsonDecode(payload) as Map<String, dynamic>;
      final userId = veri['user_id']?.toString();
      if (userId == null) return;
      _hub.sendTo(userId, {
        'type': veri['event'],
        'chest_id': veri['chest_id'],
        'chest_type': veri['chest_type'],
        'source_type': veri['source_type'],
        'source_id': veri['source_id'],
        'at': veri['at'],
      });
    } catch (e) {
      // ignore: avoid_print
      print('[NOTIFY] economy_events cozulemedi: $e | $payload');
    }
  }

  /// Dostluk maci daveti geldi / durumu degisti -> yalniz o oyuncuya.
  /// Baglanti kopuksa kayip olmaz: istemci GET /api/social/challenges ile toparlar.
  void _handleSocialEvent(String payload) {
    try {
      final veri = jsonDecode(payload) as Map<String, dynamic>;
      final userId = veri['user_id']?.toString();
      if (userId == null) return;
      _hub.sendTo(userId, {
        'type': veri['event'],
        'challenge_id': veri['challenge_id'],
        'status': veri['status'],
        'at': veri['at'],
      });
    } catch (e) {
      // ignore: avoid_print
      print('[NOTIFY] social_events cozulemedi: $e | $payload');
    }
  }

  Future<void> stop() async {
    _durduruldu = true;
    _yoklama?.cancel();
    await _abonelikleriBirak();
  }

  Future<void> _abonelikleriBirak() async {
    for (final a in [_sosyalAboneligi, _ekonomiAboneligi, _macAboneligi, _kuyrukAboneligi]) {
      try {
        await a?.cancel();
      } catch (_) {
        // Paket iptalde UNLISTEN gonderir; kopmus baglantida hata firlatir.
        // Yakalanmazsa sunucu sureci kapanir.
      }
    }
  }
}
