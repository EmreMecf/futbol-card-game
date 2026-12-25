import 'dart:math';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/features/events/daily_match.dart';
import 'package:futbol_card/features/events/daily_match_search.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:shared_models/shared_models.dart';

/// 123 kurallarıyla davranan sunucu: istek ve cevap yolda [gidis]/[donus] kadar bekler
class _Sunucu implements DailyMatchApi {
  Duration gidis = const Duration(milliseconds: 50);
  Duration donus = const Duration(milliseconds: 50);

  /// Bu iki an arasında (aramanın başından) ağ yoktur
  (Duration, Duration)? kesinti;
  final DateTime _bas = clock.now();
  Duration get gecen => clock.now().difference(_bas);

  String gun = '2027-01-05';
  String? kuyruk;
  DateTime? _ilk;
  DateTime? sonGorulme;
  final iptal = <String>{};
  final aramalar = <String>[];
  String? mac;
  int kurulan = 0;

  bool get _kesik => kesinti != null && gecen >= kesinti!.$1 && gecen < kesinti!.$2;

  Future<MatchFindResult> _yol(MatchFindResult Function() is_) async {
    if (_kesik) throw AppException.network();
    await Future<void>.delayed(gidis);
    if (_kesik) throw AppException.network();
    final r = is_();
    await Future<void>.delayed(donus);
    if (_kesik) throw AppException.network();
    return r;
  }

  /// Başka oyuncu bu oyuncuyu eşleşmeye çeker (sunucunun 6 saniye kuralı)
  bool rakipCeker() {
    if (kuyruk == null || clock.now().difference(sonGorulme!) > const Duration(seconds: 6)) return false;
    _kur();
    return true;
  }

  void _kur() {
    mac = 'm${++kurulan}';
    kuyruk = null;
  }

  static const _bekle = MatchFindResult(status: MatchmakingStatus.queued);
  static const _iptal = MatchFindResult(status: MatchmakingStatus.cancelled);

  @override
  Future<MatchFindResult> start(String s, {String? day}) {
    aramalar.add(s);
    return _yol(() {
      if (mac != null) return MatchFindResult(status: MatchmakingStatus.inMatch, matchId: mac);
      if (iptal.contains(s)) return _iptal;
      if (day != null && day != gun) return _iptal;
      if (kuyruk != s) _ilk = clock.now();
      kuyruk = s;
      sonGorulme = clock.now();
      if (clock.now().difference(_ilk!) < const Duration(seconds: 20)) return _bekle;
      _kur();
      return MatchFindResult(status: MatchmakingStatus.matched, matchId: mac);
    });
  }

  @override
  Future<MatchFindResult> cancel(String s) => _yol(() {
    iptal.add(s);
    if (kuyruk == s) kuyruk = null;
    return mac == null ? _iptal : MatchFindResult(status: MatchmakingStatus.matched, matchId: mac);
  });

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Oturum implements SessionManager {
  int no = 0;
  @override
  bool Function() captureSession() {
    final bas = no;
    return () => no == bas;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  setUpAll(() => dotenv.loadFromString(envString: 'ENABLE_LOGGING=false'));

  late _Sunucu sunucu;
  late _Oturum oturum;
  late List<String> girilen;
  late List<DailySearchEnd> biten;

  void dene(void Function(FakeAsync a, DailyMatchSearch s) govde, {bool kapat = true}) => fakeAsync((a) {
    sunucu = _Sunucu();
    oturum = _Oturum();
    girilen = [];
    biten = [];
    final s = DailyMatchSearch(sunucu, session: oturum, onMatch: girilen.add, onEnd: biten.add);
    govde(a, s);
    if (kapat) s.dispose();
    a.elapse(const Duration(minutes: 3));
    expect(a.pendingTimers, isEmpty, reason: 'açık zamanlayıcı kalmaz');
  });

  for (final gecikme in [100, 200, 2000, 4500]) {
    test('$gecikme ms cevap: 20 saniyeden sonra botla başlar', () {
      dene((a, s) {
        sunucu.gidis = sunucu.donus = Duration(milliseconds: gecikme ~/ 2);
        s.start(day: sunucu.gun);
        a.elapse(const Duration(seconds: 19));
        expect(girilen, isEmpty);
        expect(s.active, isTrue);
        a.elapse(const Duration(seconds: 12));
        expect(girilen, ['m1']);
        expect(sunucu.aramalar.toSet(), hasLength(1));
        expect(s.active, isFalse);
      });
    });
  }

  test('4,5 sn gecikmede oyuncu kopmuş sayılmaz, gerçek rakiple eşleşir', () {
    dene((a, s) {
      sunucu.gidis = sunucu.donus = const Duration(milliseconds: 2250);
      s.start();
      a.elapse(const Duration(milliseconds: 11000)); // yoklamalar arası en uzun an
      expect(sunucu.rakipCeker(), isTrue);
      a.elapse(const Duration(seconds: 5));
      expect(girilen, ['m1']);
    });
  });

  test('7 sn kesinti: arama sürer, süre baştan başlamaz', () {
    dene((a, s) {
      sunucu.kesinti = (const Duration(seconds: 8), const Duration(seconds: 15));
      s.start();
      a.elapse(const Duration(seconds: 14));
      expect(s.active, isTrue);
      expect(sunucu.rakipCeker(), isFalse, reason: 'kopuk oyuncu eşleşmez');
      a.elapse(const Duration(seconds: 9));
      expect(girilen, ['m1']);
      expect(biten, isEmpty);
    });
  });

  test('tam kesinti: açık hata verir, yeniden denenebilir', () {
    dene((a, s) {
      sunucu.kesinti = (const Duration(seconds: 5), const Duration(seconds: 60));
      s.start();
      a.elapse(const Duration(seconds: 30));
      expect(biten, [DailySearchEnd.offline]);
      expect(s.active, isFalse);
      a.elapse(const Duration(seconds: 40));
      s.start();
      a.elapse(const Duration(seconds: 25));
      expect(girilen, ['m1']);
    });
  });

  test('hiç cevap vermeyen sunucu oyuncuyu bekletmez', () {
    dene((a, s) {
      sunucu.gidis = const Duration(minutes: 5);
      s.start();
      a.elapse(const Duration(seconds: 11));
      expect(biten, [DailySearchEnd.offline]);
      a.elapse(const Duration(minutes: 6));
      expect(sunucu.mac, isNull);
      expect(girilen, isEmpty);
    });
  });

  test('sunucu hep "bekle" derse arama 60 saniyede biter', () {
    dene((a, s) {
      final eski = _HepBekle();
      final e = DailyMatchSearch(eski, onMatch: girilen.add, onEnd: biten.add)..start();
      a.elapse(const Duration(seconds: 63));
      expect(biten, [DailySearchEnd.offline]);
      final n = eski.istek;
      a.elapse(const Duration(minutes: 1));
      expect(eski.istek, n);
      e.dispose();
    });
  });

  test('ilk 100 ms içinde ayrılan oyuncu maça girmez', () {
    dene((a, s) {
      sunucu.gidis = const Duration(milliseconds: 300);
      s.start();
      a.elapse(const Duration(milliseconds: 80));
      expect(s.active, isTrue, reason: 'ilk cevap gelmeden de vazgeçilebilir');
      s.dispose();
      a.elapse(const Duration(minutes: 1));
      expect(sunucu.iptal, {sunucu.aramalar.single});
      expect(sunucu.kuyruk, isNull);
      expect(sunucu.mac, isNull);
      expect(sunucu.rakipCeker(), isFalse);
    }, kapat: false);
  });

  test('ilk cevap 3 sn gecikirken arka plana geçen oyuncu eşleşmez', () {
    dene((a, s) {
      sunucu.donus = const Duration(seconds: 3);
      s.start();
      a.elapse(const Duration(seconds: 1));
      s.cancel();
      a.elapse(const Duration(seconds: 30));
      expect(sunucu.kuyruk, isNull);
      expect(sunucu.mac, isNull);
      expect(girilen, isEmpty);
    });
  });

  test('iptalle aynı anda kurulan maça girilir', () {
    dene((a, s) {
      s.start();
      a.elapse(const Duration(seconds: 1));
      expect(sunucu.rakipCeker(), isTrue);
      s.cancel();
      a.elapse(const Duration(seconds: 1));
      expect(girilen, ['m1']);
    });
  });

  test('20 kez hızlı ara-vazgeç: tek maç, kuyrukta artık yok', () {
    dene((a, s) {
      final zar = Random(7);
      for (var i = 0; i < 20; i++) {
        s.start();
        a.elapse(Duration(milliseconds: 10 + zar.nextInt(250)));
        s.cancel();
        a.elapse(Duration(milliseconds: zar.nextInt(60)));
      }
      a.elapse(const Duration(seconds: 5));
      expect(sunucu.kuyruk, isNull);
      expect(sunucu.iptal, hasLength(20));
      expect(girilen, isEmpty);
      s.start();
      a.elapse(const Duration(seconds: 23));
      expect(girilen, ['m1']);
      expect(sunucu.kurulan, 1);
    });
  });

  test('eski iptalin geç cevabı yeni aramayı bozmaz', () {
    dene((a, s) {
      sunucu.donus = const Duration(seconds: 3);
      s.start();
      a.elapse(const Duration(milliseconds: 500));
      s.cancel();
      a.elapse(const Duration(milliseconds: 100));
      s.start();
      a.elapse(const Duration(seconds: 5));
      expect(s.active, isTrue);
      expect(sunucu.kuyruk, sunucu.aramalar.last);
      a.elapse(const Duration(seconds: 22));
      expect(girilen, ['m1']);
    });
  });

  test('arama sırasında hesap değişirse yeni hesap adına istek gitmez', () {
    dene((a, s) {
      s.start();
      a.elapse(const Duration(seconds: 3));
      final n = sunucu.aramalar.length;
      oturum.no++;
      a.elapse(const Duration(seconds: 30));
      expect(sunucu.aramalar, hasLength(n));
      expect(sunucu.iptal, isEmpty, reason: 'iptal de yeni hesabın jetonuyla gitmez');
      expect(s.active, isFalse);
      expect(girilen, isEmpty);
    });
  });

  test('gün değişince arama biter ve yeni gün başlar', () {
    dene((a, s) {
      s.start(day: sunucu.gun);
      a.elapse(const Duration(seconds: 5));
      sunucu.gun = '2027-01-06';
      a.elapse(const Duration(seconds: 3));
      expect(biten, [DailySearchEnd.dayChanged]);
      expect(sunucu.mac, isNull);
      s.start(day: sunucu.gun);
      a.elapse(const Duration(seconds: 23));
      expect(girilen, ['m1']);
    });
  });
}

class _HepBekle implements DailyMatchApi {
  int istek = 0;
  @override
  ApiClient get api => throw UnimplementedError();
  @override
  Future<MatchFindResult> start(String s, {String? day}) async {
    istek++;
    return const MatchFindResult(status: MatchmakingStatus.queued);
  }

  @override
  Future<MatchFindResult> cancel(String s) async => const MatchFindResult(status: MatchmakingStatus.cancelled);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
