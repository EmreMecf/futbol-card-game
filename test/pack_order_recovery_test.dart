import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/network/once_operation.dart';
import 'package:futbol_card/core/network/pending_operations.dart';
import 'package:futbol_card/core/storage/token_storage.dart';
import 'package:futbol_card/core/utils/result.dart';
import 'package:futbol_card/features/store/domain/repositories/store_repository.dart';
import 'package:futbol_card/features/store/presentation/viewmodel/store_view_model.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

/// 112 kurallarıyla davranan sunucu: aynı oyuncu + anahtar bir kez harcar
class _Sunucu {
  final altin = <String, int>{'u1': 5000, 'u2': 5000};
  final siparis = <String, PackOpenResult>{};
  int acilis = 0;

  PackOpenResult ac(String user, String slug, String key) {
    final eski = siparis['$user/$key'];
    if (eski != null) return eski.copyWith(coinsLeft: altin[user]!);
    acilis++;
    altin[user] = altin[user]! - 500;
    return siparis['$user/$key'] = PackOpenResult(packSlug: slug, packName: slug, coinsSpent: 500, coinsLeft: altin[user]!);
  }
}

/// 125 kurallarıyla davranan günün teklifi (oyuncu u1)
class _Teklif {
  final _Sunucu sunucu;
  _Teklif(this.sunucu);
  String gun = '2026-12-26';
  int fiyat = 500;
  final alinanGun = <String>{};
  final anahtarlar = <String>[];
  int kayipCevap = 0;
  Duration? kalan;

  String get kimlik => '$gun:standard:$fiyat';

  Future<DailyShopStatus?> durum() async => DailyShopStatus(
    enabled: true,
    packSlug: 'standard',
    discountedPrice: fiyat,
    boughtToday: alinanGun.contains(gun),
    offerId: kimlik,
    nextResetAt: kalan == null ? null : clock.now().add(kalan!),
  );

  Future<PackOpenResult> al(String key, String? offerId) async {
    anahtarlar.add(key);
    var r = sunucu.siparis['u1/$key'];
    if (r == null) {
      AppException ret(String kod) => AppException(message: kod, type: AppErrorType.gameRule, technicalDetail: kod);
      if (alinanGun.contains(gun)) throw ret('offer_used');
      if (offerId != null && offerId != kimlik) throw ret('offer_changed');
      alinanGun.add(gun);
      r = sunucu.ac('u1', 'teklif', key);
    }
    if (kayipCevap > 0) {
      kayipCevap--;
      throw AppException.network();
    }
    return r;
  }

  Future<PackOpenResult?> sor(String key) async => sunucu.siparis['u1/$key']?.copyWith(coinsLeft: sunucu.altin['u1']!);
}

class _Depo implements StoreRepository {
  final _Sunucu sunucu;
  final SessionManager oturum;
  _Depo(this.sunucu, this.oturum);

  /// Sıradaki bu kadar paket cevabı yolda kaybolur
  int kayipCevap = 0;

  /// İstek sunucuya hiç ulaşmaz
  bool agYok = false;

  @override
  Future<Result<List<PackType>>> fetchPacks() async => const Success([]);

  @override
  Future<Result<PackOpenResult>> openPack(String slug, {required String idempotencyKey}) async {
    if (agYok) return Failure(AppException.network());
    final r = sunucu.ac(oturum.userId!, slug, idempotencyKey);
    if (kayipCevap > 0) {
      kayipCevap--;
      return Failure(AppException.network());
    }
    return Success(r);
  }

  @override
  Future<Result<PackOpenResult?>> findOrder(String slug, {required String idempotencyKey}) async {
    if (agYok) return Failure(AppException.network());
    final r = sunucu.siparis['${oturum.userId}/$idempotencyKey'];
    return Success(r?.copyWith(coinsLeft: sunucu.altin[oturum.userId]!));
  }
}

class _Bellek extends TokenStorage {
  @override
  Future<void> saveTokens({required String accessToken, required String refreshToken}) async {}
  @override
  Future<void> saveUser(Map<String, dynamic> user) async {}
  @override
  Future<void> clear() async {}
}

const _a = PackType(slug: 'standard', name: 'A', priceCoins: 500, cardCount: 3);
const _b = PackType(slug: 'gold', name: 'B', priceCoins: 500, cardCount: 3);

void main() {
  late _Sunucu sunucu;
  late SessionManager oturum;
  late _Depo depo;

  Future<void> gir(String id) => oturum.save(
    tokens: AuthTokens(accessToken: id, refreshToken: id),
    user: UserModel(id: id, username: id, coins: sunucu.altin[id]!),
  );

  /// Mağaza ekranını açar (bellek boş: yeni ekran ya da yeniden açılan uygulama)
  Future<StoreViewModel> magaza({_Teklif? teklif}) async {
    final vm = StoreViewModel(
      depo,
      oturum,
      once: OnceOperation(retryDelay: Duration.zero, pending: PendingOperations(oturum.userId!)),
      dailyOffer: teklif?.durum,
      buyDailyOffer: teklif?.al,
      findDailyOrder: teklif?.sor,
    );
    addTearDown(vm.dispose);
    await vm.load();
    return vm;
  }

  Future<List<PendingOperation>> bekleyen(String id) => PendingOperations(id).all();

  setUp(() async {
    dotenv.loadFromString(envString: 'ENABLE_LOGGING=false');
    SharedPreferences.setMockInitialValues({});
    sunucu = _Sunucu();
    oturum = SessionManager(_Bellek());
    depo = _Depo(sunucu, oturum);
    await gir('u1');
  });

  test('iki cevap da kaybolur: yeniden basınca ikinci altın harcanmaz', () async {
    final vm = await magaza();
    depo.kayipCevap = 2;
    expect(await vm.openPack(_a), isFalse);
    expect(vm.errorMessage, contains('kontrol ediliyor'));
    expect(vm.orderCheck, OrderCheck.checking);
    expect(await vm.openPack(_a), isTrue);
    expect(sunucu.acilis, 1);
    expect(vm.coins, 4500);
    expect(await bekleyen('u1'), isEmpty);
  });

  test('uygulama zorla kapanır: yeniden açınca paket gösterilir, altın bir kez düşer', () async {
    depo.kayipCevap = 2;
    await (await magaza()).openPack(_a);
    final yeni = await magaza();
    expect(yeni.lastOpening?.packSlug, 'standard');
    expect(yeni.coins, 4500);
    expect(yeni.orderCheck, OrderCheck.none);
    expect(sunucu.acilis, 1);
    // Bundan sonraki basış YENİ sipariştir
    yeni.clearOpening();
    expect(await yeni.openPack(_a), isTrue);
    expect(sunucu.acilis, 2);
    expect(sunucu.altin['u1'], 4000);
  });

  test('istek yoldayken kapanan uygulama anahtarı önceden yazmıştır', () async {
    final vm = await magaza();
    var kayitli = false;
    final once = OnceOperation(retryDelay: Duration.zero, pending: const PendingOperations('u1'));
    await once.run<PackOpenResult>('standard', (k) async {
      kayitli = (await bekleyen('u1')).single.key == k;
      return Failure(AppException.network());
    }, isCurrent: () => true);
    expect(kayitli, isTrue);
    expect(vm.lastOpening, isNull);
  });

  test('araya başka paket girince ilk siparişin anahtarı kaybolmaz', () async {
    final vm = await magaza();
    depo.kayipCevap = 2;
    await vm.openPack(_a);
    expect(await vm.openPack(_b), isTrue);
    vm.clearOpening();
    await Future<void>.delayed(Duration.zero);
    // A'nın sonucu kendiliğinden ya da yeniden basınca gelir; ikisinde de altın bir kez düşer
    if (vm.lastOpening?.packSlug != 'standard') await vm.openPack(_a);
    expect(vm.lastOpening?.packSlug, 'standard');
    expect(sunucu.acilis, 2);
    expect(sunucu.altin['u1'], 4000);
  });

  test('mağazadan çıkıp dönünce ve tekrar tekrar basınca tek harcama', () async {
    depo.kayipCevap = 6;
    for (var i = 0; i < 3; i++) {
      final vm = StoreViewModel(depo, oturum, once: OnceOperation(retryDelay: Duration.zero, pending: const PendingOperations('u1')));
      await Future.wait([vm.openPack(_a), vm.openPack(_a), vm.openPack(_a)]);
      vm.dispose();
    }
    expect(sunucu.acilis, 1);
    expect((await magaza()).lastOpening, isNotNull);
    expect(sunucu.altin['u1'], 4500);
  });

  test('iki cihaz: her cihazın siparişi ayrıdır, hiçbiri iki kez harcamaz', () async {
    // İkinci cihazın kendi belleği vardır: aynı oyuncu, ayrı anahtar
    final biri = StoreViewModel(depo, oturum, once: OnceOperation(retryDelay: Duration.zero));
    final oteki = StoreViewModel(depo, oturum, once: OnceOperation(retryDelay: Duration.zero));
    depo.kayipCevap = 4;
    await Future.wait([biri.openPack(_a), oteki.openPack(_a)]);
    expect(await biri.openPack(_a), isTrue);
    expect(await oteki.openPack(_a), isTrue);
    expect(sunucu.acilis, 2);
    expect(sunucu.altin['u1'], 4000);
  });

  test('hesap değişince sipariş öteki hesaba taşınmaz, sahibi dönünce bulunur', () async {
    depo.kayipCevap = 2;
    await (await magaza()).openPack(_a);
    await gir('u2');
    final vm2 = await magaza();
    expect(vm2.lastOpening, isNull);
    expect(vm2.orderCheck, OrderCheck.none);
    expect(sunucu.altin['u2'], 5000);
    await gir('u1');
    expect((await magaza()).lastOpening?.packSlug, 'standard');
    expect(sunucu.acilis, 1);
  });

  test('sunucuya hiç ulaşmayan sipariş: altın harcanmadığı söylenir, kendiliğinden satın alınmaz', () async {
    depo.agYok = true;
    await (await magaza()).openPack(_a);
    expect((await magaza()).orderCheck, OrderCheck.offline);
    depo.agYok = false;
    await withClock(Clock(() => DateTime.now().add(const Duration(minutes: 3))), () async {
      final vm = await magaza();
      expect(vm.orderCheck, OrderCheck.notCharged);
      expect(vm.lastOpening, isNull);
    });
    expect(sunucu.acilis, 0);
    expect(await bekleyen('u1'), isEmpty);
  });

  test('istek hâlâ yolda olabilir: iki dakika dolmadan "yapılmadı" denmez, aynı anahtar kullanılır', () async {
    depo.agYok = true;
    final vm = await magaza();
    await vm.openPack(_a);
    depo.agYok = false;
    await vm.checkOrders();
    expect(vm.orderCheck, OrderCheck.checking);
    final anahtar = (await bekleyen('u1')).single.key;
    expect(await vm.openPack(_a), isTrue);
    expect(sunucu.siparis.keys.single, 'u1/$anahtar');
  });

  test('bir günden eski kayıt yeniden gönderilmez (sunucu anahtarı 48 saat saklar)', () async {
    await const PendingOperations('u1').save('standard', 'eski');
    await withClock(Clock(() => DateTime.now().add(const Duration(hours: 25))), () async {
      expect(await bekleyen('u1'), isEmpty);
    });
  });

  test('bozuk kayıt mağazayı kilitlemez', () async {
    SharedPreferences.setMockInitialValues({'bekleyen_islem:u1': 'bozuk{'});
    expect(await (await magaza()).openPack(_a), isTrue);
  });

  test('aynı ekranda bulunan siparişten sonraki bilinçli alış YENİ sipariştir', () async {
    final vm = await magaza();
    depo.kayipCevap = 2;
    await vm.openPack(_a);
    await vm.checkOrders();
    expect(vm.lastOpening, isNotNull);
    vm.clearOpening();
    expect(await vm.openPack(_a), isTrue);
    expect(sunucu.acilis, 2);
    expect(sunucu.siparis, hasLength(2));
    expect(vm.coins, 4000);
  });

  test('sonucu öğrenilen eski sipariş, sürmekte olan yeni siparişin anahtarına dokunmaz', () async {
    final once = OnceOperation(retryDelay: Duration.zero, pending: const PendingOperations('u1'));
    Future<Result<int>> kopuk(String k) async => Failure(AppException.network());
    await once.run('standard', kopuk, isCurrent: () => true);
    final yeni = (await bekleyen('u1')).single.key;
    await once.settle('eski-anahtar');
    expect(once.isUncertain, isTrue);
    expect((await bekleyen('u1')).single.key, yeni);
    await once.settle(yeni);
    expect(once.isUncertain, isFalse);
    expect(await bekleyen('u1'), isEmpty);
  });

  test('cihaza yazılamayan kayıt uygulama açık kaldıkça korunur; silme hatası eski anahtarı geri getirmez', () async {
    final eski = SharedPreferencesStorePlatform.instance;
    addTearDown(() => SharedPreferencesStorePlatform.instance = eski);
    final bozuk = _YazmayanDepo();
    SharedPreferencesStorePlatform.instance = bozuk;
    SharedPreferences.resetStatic();
    depo.kayipCevap = 2;
    await (await magaza()).openPack(_a);
    expect(await bekleyen('u1'), hasLength(1));
    final vm = await magaza();
    expect(vm.lastOpening, isNotNull, reason: 'ekran değişse de sipariş bulunur');
    vm.clearOpening();
    expect(await bekleyen('u1'), isEmpty);
    expect(await vm.openPack(_a), isTrue);
    expect(sunucu.acilis, 2);
    // Depo düzelince kalıcı kayıt yeniden kullanılır
    bozuk.yazar = true;
    await const PendingOperations('u1').save('gold', 'k');
    expect(await bekleyen('u1'), hasLength(1));
  });

  test('aynı anda yazılan iki kayıt birbirini ezmez', () async {
    const k = PendingOperations('u1');
    await Future.wait([k.save('a', '1'), k.save('b', '2'), k.remove('1'), k.save('c', '3')]);
    expect((await k.all()).map((p) => p.key), ['2', '3']);
  });

  group('günün teklifi', () {
    test('sunucu alışı yapar, iki cevap kaybolur, 125 saniye beklenir: tek paket, tek kesinti, doğru mesaj', () {
      fakeAsync((z) {
        final t = _Teklif(sunucu)..kayipCevap = 2;
        late StoreViewModel vm;
        magaza(teklif: t).then((v) => vm = v);
        z.flushMicrotasks();
        final gorulen = <OrderCheck>{};
        vm.addListener(() => gorulen.add(vm.orderCheck));
        vm.buyDailyOffer();
        z.elapse(const Duration(seconds: 125));
        expect(vm.lastOpening?.packSlug, 'teklif');
        expect(gorulen, contains(OrderCheck.checking));
        expect(gorulen, isNot(contains(OrderCheck.notCharged)));
        expect(sunucu.acilis, 1);
        expect(vm.coins, 4500);
        expect(vm.dailyOffer?.boughtToday, isTrue, reason: 'teklif kartı da güncellenir');
        expect(t.anahtarlar.toSet(), hasLength(1));
        late List<PendingOperation> kalan;
        bekleyen('u1').then((l) => kalan = l);
        z.flushMicrotasks();
        expect(kalan, isEmpty);
      });
    });

    test('uygulama yeniden açılınca sonuç gösterilir', () async {
      final t = _Teklif(sunucu)..kayipCevap = 2;
      expect(await (await magaza(teklif: t)).buyDailyOffer(), isFalse);
      final yeni = await magaza(teklif: t);
      expect(yeni.lastOpening?.packSlug, 'teklif');
      expect(yeni.coins, 4500);
      expect(sunucu.acilis, 1);
      expect(await bekleyen('u1'), isEmpty);
    });

    test('23.59 teklifi 00.01\'de onaylanır: harcama yok, yenisi gösterilir, ikinci onay yeni fiyatla alır', () async {
      final t = _Teklif(sunucu);
      final vm = await magaza(teklif: t);
      t
        ..gun = '2026-12-27'
        ..fiyat = 1875;
      expect(await vm.buyDailyOffer(), isFalse);
      expect(vm.errorMessage, contains('Altının harcanmadı'));
      expect(vm.dailyOffer?.discountedPrice, 1875);
      expect(sunucu.acilis, 0);
      expect(vm.coins, 5000);
      expect(await bekleyen('u1'), isEmpty);
      expect(await vm.buyDailyOffer(), isTrue);
      expect(sunucu.acilis, 1);
      expect(t.anahtarlar.toSet(), hasLength(2));
    });

    test('dünkü alışın cevabı kayıpken bugünün teklifi ayrı sipariştir', () async {
      final t = _Teklif(sunucu)..kayipCevap = 2;
      final vm = await magaza(teklif: t);
      await vm.buyDailyOffer();
      t.gun = '2026-12-27';
      await vm.loadDailyOffer();
      expect(await vm.buyDailyOffer(), isTrue);
      expect(sunucu.acilis, 2);
      vm.clearOpening(); // sıradaki siparişi kendisi sorar
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(vm.lastOpening?.packSlug, 'teklif', reason: 'dünkü paket de gösterilir');
      expect(sunucu.altin['u1'], 4000);
      expect(await bekleyen('u1'), isEmpty);
    });

    test('mağaza açıkken süre dolunca teklif kendiliğinden yenilenir', () {
      fakeAsync((z) {
        final t = _Teklif(sunucu)..kalan = const Duration(minutes: 1);
        late StoreViewModel vm;
        magaza(teklif: t).then((v) => vm = v);
        z.flushMicrotasks();
        t.fiyat = 1875;
        z.elapse(const Duration(seconds: 59));
        expect(vm.dailyOffer?.discountedPrice, 500);
        z.elapse(const Duration(seconds: 3));
        expect(vm.dailyOffer?.discountedPrice, 1875);
      });
    });

    test('art arda dokunma tek alış yapar', () async {
      final t = _Teklif(sunucu);
      final vm = await magaza(teklif: t);
      await Future.wait([vm.buyDailyOffer(), vm.buyDailyOffer(), vm.buyDailyOffer()]);
      expect(t.anahtarlar, hasLength(1));
      expect(sunucu.acilis, 1);
    });
  });
}

/// Diske yazamayan cihaz (dolu ya da bozuk depo)
class _YazmayanDepo extends InMemorySharedPreferencesStore {
  _YazmayanDepo() : super.empty();
  bool yazar = false;
  @override
  Future<bool> setValue(String valueType, String key, Object value) async => yazar && await super.setValue(valueType, key, value);
  @override
  Future<bool> remove(String key) async => yazar && await super.remove(key);
}
