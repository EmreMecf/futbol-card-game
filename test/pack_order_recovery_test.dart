import 'package:clock/clock.dart';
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
  Future<StoreViewModel> magaza({
    Future<PackOpenResult> Function(String)? teklifAl,
    DailyShopStatus? teklif,
  }) async {
    final vm = StoreViewModel(
      depo,
      oturum,
      once: OnceOperation(retryDelay: Duration.zero, pending: PendingOperations(oturum.userId!)),
      dailyOffer: teklif == null ? null : () async => teklif,
      buyDailyOffer: teklifAl,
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

  test('günün teklifi: cevabı kaybolan alış aynı anahtarla bulunur', () async {
    final anahtarlar = <String>[];
    var kayip = 2;
    Future<PackOpenResult> al(String k) async {
      anahtarlar.add(k);
      final r = sunucu.ac('u1', 'teklif', k);
      if (kayip-- > 0) throw AppException.network();
      return r;
    }

    final vm = await magaza(
      teklif: const DailyShopStatus(enabled: true, packSlug: 'standard', discountedPrice: 500),
      teklifAl: al,
    );
    expect(await vm.buyDailyOffer(), isFalse);
    // Sunucu "bugün alındı" der; uygulama yeniden açılınca sonuç gösterilir
    final yeni = await magaza(
      teklif: const DailyShopStatus(enabled: true, packSlug: 'standard', discountedPrice: 500, boughtToday: true),
      teklifAl: al,
    );
    expect(yeni.lastOpening?.packSlug, 'teklif');
    expect(anahtarlar.toSet(), hasLength(1));
    expect(sunucu.acilis, 1);
    expect(await bekleyen('u1'), isEmpty);
  });
}
