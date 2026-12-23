import 'dart:async';

import 'package:futbol_card_server/db/database.dart';
import 'package:futbol_card_server/realtime/notification_listener.dart';
import 'package:futbol_card_server/realtime/ws_hub.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

/// Gerçek paket gibi: kopmuş bağlantıda abonelik iptali (UNLISTEN) hata verir
class _Kanallar implements Channels {
  final _Baglanti baglanti;
  _Kanallar(this.baglanti);
  final dinleyenler = <String, MultiStreamController<String>>{};
  @override
  Stream<String> operator [](String kanal) => Stream.multi((c) {
        dinleyenler[kanal] = c;
        c.onCancel = () async {
          if (baglanti.kapanis.isCompleted) throw StateError('connection is not open');
        };
      }, isBroadcast: true);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Baglanti implements Connection {
  final kapanis = Completer<void>();
  bool cevapVeriyor = true;
  @override
  late final _Kanallar channels = _Kanallar(this);
  @override
  Future<void> get closed => kapanis.future;
  @override
  Future<Result> execute(Object query,
      {Object? parameters, bool ignoreRows = false, QueryMode? queryMode, Duration? timeout}) async {
    if (!cevapVeriyor) throw TimeoutException('cevap yok');
    return Result(rows: [], affectedRows: 0, schema: ResultSchema([]));
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Db implements Database {
  _Baglanti aktif = _Baglanti();
  int acilis = 0;
  int kalanHata = 0;
  @override
  Connection get listenConnection => aktif;
  @override
  Future<Connection> reopenListenConnection() async {
    acilis++;
    if (kalanHata-- > 0) throw StateError('veritabani kapali');
    return aktif = _Baglanti();
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Hub extends WsHub {
  final giden = <String>[];
  int kapatma = 0;
  @override
  void sendTo(String userId, Map<String, dynamic> payload) => giden.add('$userId:${payload['type']}');
  @override
  void disconnectAll() => kapatma++;
}

void main() {
  late _Db db;
  late _Hub hub;
  late NotificationListener d;

  Future<void> kur({Duration yoklama = const Duration(hours: 1)}) async {
    db = _Db();
    hub = _Hub();
    d = NotificationListener(db, hub, heartbeat: yoklama, retryDelay: const Duration(milliseconds: 5));
    await d.start();
  }

  Future<void> bekle([int ms = 60]) => Future<void>.delayed(Duration(milliseconds: ms));
  void bildir() => db.aktif.channels.dinleyenler['economy_events']!.add('{"user_id":"u1","event":"sandik"}');

  tearDown(() => d.stop());

  test('kopan bağlantı yenilenir, bildirimler sürer, soketler bir kez tazelenir', () async {
    await kur();
    db.kalanHata = 2; // veritabanı hemen açılmıyor
    db.aktif.kapanis.complete();
    await bekle();
    expect(db.acilis, 3);
    expect(hub.kapatma, 1);
    bildir();
    await bekle(5);
    expect(hub.giden, ['u1:sandik']);
  });

  test('sessizce ölen bağlantı yoklamayla anlaşılır', () async {
    await kur(yoklama: const Duration(milliseconds: 10));
    db.aktif.cevapVeriyor = false;
    await bekle();
    expect(db.acilis, 1);
  });

  test('durdurulan dinleyici yeniden bağlanmaz', () async {
    await kur();
    await d.stop();
    db.aktif.kapanis.complete();
    await bekle();
    expect(db.acilis, 0);
  });
}
