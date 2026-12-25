import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/features/monetization/active_match_guard.dart';
import 'package:futbol_card/features/monetization/forced_ad_provider.dart';
import 'package:futbol_card/features/monetization/forced_ads.dart';
import 'package:futbol_card/features/monetization/monetization_api.dart';

/// 093: zorunlu reklam 5 dakikada birden sık çıkmaz, maçta hiç çıkmaz.
class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Api extends MonetizationApi {
  _Api() : super(_NoApi());
  bool acik = true;
  @override
  Future<Map<String, dynamic>> config() async => {'forced_ads': acik, 'forced_ad_interval_seconds': 300};
}

class _Provider implements ForcedAdProvider {
  int yukleme = 0;
  int gosterim = 0;
  bool dolum = true;
  @override
  bool supported = true;
  @override
  Future<bool> load({required bool personalized}) async {
    yukleme++;
    return dolum;
  }

  bool izin = true;
  void Function()? sorulurken;
  @override
  Future<bool> canShowAds() async {
    sorulurken?.call();
    return izin;
  }

  @override
  Future<bool> show() async {
    gosterim++;
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DateTime now;
  late _Api api;
  late _Provider p;
  late ForcedAds ads;

  setUp(() {
    now = DateTime(2026, 12, 21, 12);
    api = _Api();
    p = _Provider();
    ads = ForcedAds(api, p, clock: () => now);
  });

  Future<void> ara() async {
    await ads.prepare();
    await ads.showIfDue();
  }

  test('açılışta çıkmaz; 5 dk dolunca bir kez, sonra yine 5 dk bekler', () async {
    await ara();
    expect(p.yukleme, 0, reason: 'süre uzaktayken boşuna istek yok');
    now = now.add(const Duration(minutes: 4, seconds: 30));
    await ara();
    expect((p.yukleme, p.gosterim), (1, 0), reason: 'hazırlanır ama süre dolmadı');
    now = now.add(const Duration(seconds: 30));
    await ara();
    expect((p.yukleme, p.gosterim), (1, 1));
    await ara();
    now = now.add(const Duration(minutes: 3));
    await ara();
    expect(p.gosterim, 1);
    now = now.add(const Duration(minutes: 2));
    await ara();
    expect(p.gosterim, 2);
  });

  test('ödüllü reklam izleyenin süresi baştan başlar', () async {
    now = now.add(const Duration(minutes: 6));
    ads.noteAdShown();
    await ara();
    expect(p.gosterim, 0);
  });

  test('maç sürerken çıkmaz', () async {
    final sahip = Object();
    now = now.add(const Duration(minutes: 6));
    await ads.prepare();
    ActiveMatchGuard.set(sahip, true);
    addTearDown(() => ActiveMatchGuard.set(sahip, false));
    await ads.showIfDue();
    expect(p.gosterim, 0);
  });

  test('gösterimden hemen önce izin, ön plan, maç ya da hesap değişirse çıkmaz', () async {
    var onPlanda = true;
    String? hesap = 'a';
    final sahip = Object();
    addTearDown(() => ActiveMatchGuard.set(sahip, false));
    for (final olay in <void Function()>[
      () => p.izin = false,
      () => onPlanda = false,
      () => ActiveMatchGuard.set(sahip, true),
      () => hesap = 'b',
    ]) {
      p.izin = onPlanda = true;
      hesap = 'a';
      ActiveMatchGuard.set(sahip, false);
      ads = ForcedAds(api, p, clock: () => now, account: () => hesap, foreground: () => onPlanda);
      now = now.add(const Duration(minutes: 6));
      await ads.prepare();
      p.sorulurken = olay;
      await ads.showIfDue();
      p.sorulurken = null;
      expect(p.gosterim, 0);
    }
  });

  test('hazır reklam beklerken sunucu reklamı kapatırsa gösterilmez', () async {
    now = now.add(const Duration(minutes: 6));
    await ads.prepare();
    api.acik = false;
    now = now.add(const Duration(minutes: 11));
    await ads.showIfDue();
    await ara();
    expect(p.gosterim, 0);
    api.acik = true;
    now = now.add(const Duration(minutes: 11));
    await ara();
    expect((p.yukleme, p.gosterim), (1, 1), reason: 'hazır reklam yeniden kullanılır');
  });

  test('sunucu kapattıysa, birim yoksa ya da reklam yoksa oyuncu beklemez', () async {
    now = now.add(const Duration(minutes: 6));
    api.acik = false;
    await ara();
    expect(p.yukleme, 0);
    api.acik = true;
    now = now.add(const Duration(minutes: 11));
    p.supported = false;
    await ara();
    expect(p.yukleme, 0);
    p.supported = true;
    p.dolum = false;
    await ara();
    expect((p.yukleme, p.gosterim), (1, 0));
  });

  test('hesap değişince hazır reklam ve izin unutulur (yeni hesap ilk 24 saat)', () async {
    String? hesap = 'a';
    ads = ForcedAds(api, p, clock: () => now, account: () => hesap);
    now = now.add(const Duration(minutes: 6));
    await ads.prepare();
    expect(p.yukleme, 1);
    hesap = 'b';
    api.acik = false; // sunucu yeni hesaba izin vermiyor
    await ads.showIfDue();
    await ara();
    expect((p.yukleme, p.gosterim), (1, 0));
  });

  test('reklam yüklenirken hesap değişirse o reklam gösterilmez', () async {
    String? hesap = 'a';
    ads = ForcedAds(api, p, clock: () => now, account: () => hesap);
    now = now.add(const Duration(minutes: 6));
    final hazirlik = ads.prepare();
    hesap = 'b';
    await hazirlik;
    await ads.showIfDue();
    expect(p.gosterim, 0);
  });

  test('reklam izni değişince hazır reklam atılır, yeniden hazırlanır', () async {
    now = now.add(const Duration(minutes: 6));
    await ads.prepare();
    ads.reset();
    await ads.showIfDue();
    expect(p.gosterim, 0);
    await ara();
    expect((p.yukleme, p.gosterim), (2, 1));
  });

  test('bir saatten eski hazır reklam kullanılmaz', () async {
    now = now.add(const Duration(minutes: 5));
    await ads.prepare();
    now = now.add(const Duration(hours: 1));
    await ads.showIfDue();
    expect(p.gosterim, 0);
    await ara();
    expect((p.yukleme, p.gosterim), (2, 1));
  });
}
