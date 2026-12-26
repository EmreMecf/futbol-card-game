import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/features/monetization/purchase/purchase_controller.dart';
import 'package:futbol_card/features/monetization/purchase/store_client.dart';
import 'package:futbol_card/core/storage/token_storage.dart';
import 'package:shared_models/shared_models.dart';

/// 061: satın alma akışı — ödül yalnız sunucu doğrulayınca, mağazaya
/// "tamam" yalnız sunucu cevap verince (geçici hatada işlem korunur).

class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class FakePurchaseApi extends PurchaseApi {
  FakePurchaseApi() : super(_NoApi());

  bool enabled = true;
  Map<String, dynamic>? verifyResult = {'status': 'granted', 'paid_gems': 100};
  String? verifyError;
  int verifyCalls = 0;
  Completer<void>? verifyGate;

  Completer<void>? catalogGate;

  @override
  Future<Map<String, dynamic>> catalog() async {
    await catalogGate?.future;
    return _katalog();
  }

  Map<String, dynamic> _katalog() => {
    'enabled': enabled,
    'products': [
      {
        'id': 'gems_starter_100',
        'category': 'gems',
        'store_product_id': 'gems_100',
        'product_type': 'consumable',
        'name': 'Başlangıç',
        'contents': {'paid_gems': 100},
      },
      {
        'id': 'gems_popular_300',
        'category': 'gems',
        'store_product_id': 'gems_300',
        'product_type': 'consumable',
        'name': 'Popüler',
        'contents': {'paid_gems': 300},
      },
    ],
  };

  @override
  Future<Map<String, dynamic>> verify(StorePurchase p) async {
    verifyCalls++;
    await verifyGate?.future;
    if (verifyError != null) throw AppException(message: 'x', technicalDetail: verifyError);
    return verifyResult!;
  }
}

class FakeStore implements StoreClient {
  bool available = true;
  final completed = <StorePurchase>[];

  /// Sıradaki bu kadar kapatma isteği hata verir
  int completeFailures = 0;
  int completeCalls = 0;
  Completer<void>? completeGate;
  final consumed = <StorePurchase>[];
  final _c = StreamController<List<StorePurchase>>.broadcast();

  @override
  Future<bool> isAvailable() async => available;
  @override
  Future<Map<String, StorePrice>> prices(Set<String> ids) async => priceError ? throw StateError('mağaza') : {
    // gems_300 mağazada yok: fiyat uydurulmaz, ürün gösterilmez
    if (ids.contains('gems_100')) 'gems_100': const StorePrice('₺39,99', 39.99, 'TRY'),
  };
  bool priceError = false;
  @override
  Future<bool> buy(String id, {required bool consumable, required String accountId}) => buyGate?.future ?? Future.value(true);
  Completer<bool>? buyGate;
  @override
  Stream<List<StorePurchase>> get updates => _c.stream;
  void bildir(List<StorePurchase> l) => _c.add(l);
  @override
  Future<void> complete(StorePurchase p, {bool consume = false}) async {
    completeCalls++;
    await completeGate?.future;
    if (completeFailures-- > 0) throw StateError('mağaza cevap vermedi');
    completed.add(p);
    if (consume) consumed.add(p);
  }

  /// Android'de yarım kalmış işlemler (açılışta sorulur)
  List<StorePurchase> pendingOnDevice = const [];
  Set<String>? askedConsumables;
  int unfinishedCalls = 0;
  @override
  Future<List<StorePurchase>> unfinished(Set<String> consumableStoreIds) async {
    unfinishedCalls++;
    askedConsumables = consumableStoreIds;
    return pendingOnDevice;
  }

  @override
  Future<void> restore() async {}
}

const _alindi = StorePurchase(
  storeProductId: 'gems_100',
  status: StorePurchaseStatus.purchased,
  purchaseToken: 'tok',
  needsCompletion: true,
);

void main() {
  late FakePurchaseApi api;
  late FakeStore store;
  late PurchaseController c;

  setUpAll(() => dotenv.loadFromString(envString: 'ENABLE_LOGGING=false'));

  setUp(() {
    api = FakePurchaseApi();
    store = FakeStore();
    c = PurchaseController(api, store);
  });

  test('katalog: yalnız mağaza fiyatı olan ürünler, gerçek fiyatla', () async {
    await c.load();
    expect(c.enabled, isTrue);
    expect(c.products.map((p) => p.id), ['gems_starter_100']);
    expect(c.products.single.price!.price, '₺39,99');
    expect(c.products.single.paidGems, 100);
  });

  test('sunucu bayrağı kapalı ya da mağaza yoksa satış görünmez', () async {
    api.enabled = false;
    await c.load();
    expect(c.enabled, isFalse);
    api.enabled = true;
    store.available = false;
    await c.load();
    expect(c.enabled, isFalse);
    expect(c.products, isEmpty);
  });

  test('satın alındı → sunucu doğrular → mağazaya tamam denir', () async {
    await c.handleUpdates([_alindi]);
    expect(api.verifyCalls, 1);
    expect(store.completed, hasLength(1));
    expect(c.state, PurchaseFlowState.success);
  });

  test('geçici doğrulama hatasında mağazaya tamam DENMEZ (ödeme kaybolmaz)', () async {
    api.verifyError = 'store_unavailable';
    await c.handleUpdates([_alindi]);
    expect(store.completed, isEmpty);
    expect(c.state, PurchaseFlowState.failed);
  });

  test('kalıcı hata (geçersiz makbuz) işlemi kapatır', () async {
    api.verifyError = 'invalid_receipt';
    await c.handleUpdates([_alindi]);
    expect(store.completed, hasLength(1));
    expect(c.state, PurchaseFlowState.failed);
  });

  test('sunucu "pending" derse ödül yok, mağazaya tamam denmez', () async {
    api.verifyResult = {'status': 'pending'};
    await c.handleUpdates([_alindi]);
    expect(store.completed, isEmpty);
    expect(c.state, PurchaseFlowState.pending);
  });

  test('bekleyen ödeme sunucuya gitmez; iptal mağazada kapanır', () async {
    await c.handleUpdates([
      const StorePurchase(storeProductId: 'gems_100', status: StorePurchaseStatus.pending),
    ]);
    expect(api.verifyCalls, 0);
    expect(c.state, PurchaseFlowState.pending);
    await c.handleUpdates([
      const StorePurchase(storeProductId: 'gems_100', status: StorePurchaseStatus.canceled),
    ]);
    expect(api.verifyCalls, 0);
    expect(store.completed, hasLength(1));
    expect(c.state, PurchaseFlowState.cancelled);
  });

  test('Android: elmas paketi ancak sunucu ödülü verdikten SONRA tüketilir', () async {
    await c.load();
    api.verifyResult = {'status': 'granted', 'paid_gems': 100, 'consumable': true};
    await c.handleUpdates([_alindi]);
    expect(store.consumed, hasLength(1), reason: 'yeniden satın alınabilsin');
  });

  test('geçici hatada ürün TÜKETİLMEZ (ödeme cihazda kalır, sonra kurtarılır)', () async {
    await c.load();
    api.verifyError = 'store_unavailable';
    await c.handleUpdates([_alindi]);
    expect(store.consumed, isEmpty);
    expect(store.completed, isEmpty);
  });

  test('tek seferlik ürün (sunucu: consumable=false) tüketilmez, yalnız teslim edilir', () async {
    api.verifyResult = {'status': 'granted', 'paid_gems': 0, 'consumable': false};
    await c.handleUpdates([_alindi]);
    expect(store.completed, hasLength(1));
    expect(store.consumed, isEmpty);
  });

  test('sunucu cevabında tür yoksa katalogdan bakılır', () async {
    await c.load();
    api.verifyResult = {'status': 'granted', 'paid_gems': 100};
    await c.handleUpdates([_alindi]);
    expect(store.consumed, hasLength(1));
  });

  test('başka oyun hesabının ödemesine DOKUNULMAZ (asıl sahibi alabilsin)', () async {
    await c.load();
    for (final kod in ['account_mismatch', 'purchase_belongs_to_another_account']) {
      api.verifyError = kod;
      await c.handleUpdates([_alindi]);
      expect(store.completed, isEmpty, reason: kod);
      expect(store.consumed, isEmpty, reason: kod);
      expect(c.message, contains('başka bir oyun hesabına'));
    }
  });

  group('yarım kalmış satın almanın kurtarılması (Android)', () {
    late SessionManager oturum;
    setUp(() async {
      oturum = SessionManager(_Depo());
      await oturum.save(
        tokens: const AuthTokens(accessToken: 'a', refreshToken: 'r'),
        user: const UserModel(id: 'u1', username: 'test'),
      );
      c = PurchaseController(api, store, session: oturum);
      addTearDown(c.dispose);
    });

    Future<void> girisYap(String id) => oturum.save(
      tokens: const AuthTokens(accessToken: 'a', refreshToken: 'r'),
      user: UserModel(id: id, username: id),
    );

    test('açılışta sorulur, sunucuya doğrulatılır ve tüketilir', () async {
      store.pendingOnDevice = [_alindi];
      api.verifyResult = {'status': 'granted', 'paid_gems': 100, 'consumable': true};
      await c.load();
      expect(store.askedConsumables, {'gems_100'});
      expect(api.verifyCalls, 1);
      expect(store.consumed, hasLength(1));
    });

    test('aynı hesap için bir kez denenir (her yüklemede değil); hesap değişince yeniden', () async {
      store.pendingOnDevice = [_alindi];
      await c.load();
      await c.load();
      expect(store.unfinishedCalls, 1);
      await girisYap('u2');
      await c.load();
      expect(store.unfinishedCalls, 2);
    });

    test('mağaza ekranı açılmadan, uygulama açılışında teslim edilir', () async {
      store.pendingOnDevice = [_alindi];
      api.verifyResult = {'status': 'granted', 'consumable': true, 'wallet_gems': 100};
      c.start();
      await pumpEventQueue();
      expect(store.consumed, hasLength(1));
      expect(oturum.user!.gems, 100);
    });

    test('oturum kapalıyken gelen ödeme girişten sonra doğrulanır', () async {
      c.start();
      await pumpEventQueue();
      await oturum.clear();
      store.bildir([_alindi]);
      await pumpEventQueue();
      expect(api.verifyCalls, 0);
      await girisYap('u1');
      await pumpEventQueue();
      expect(api.verifyCalls, 1);
      expect(store.completed, hasLength(1));
    });

    test('geçici hatada kalan ödeme sonraki yüklemede yeniden denenir', () async {
      api.verifyError = 'store_unavailable';
      c.start();
      await pumpEventQueue();
      store.bildir([_alindi]);
      await pumpEventQueue();
      expect(store.completed, isEmpty);
      api.verifyError = null;
      await c.load();
      expect(store.completed, hasLength(1));
      await c.load();
      expect(api.verifyCalls, 2, reason: 'teslim edilen yeniden sorulmaz');
    });

    test('başka hesabın ödemesi o hesap açılınca teslim edilir', () async {
      api.verifyError = 'account_mismatch';
      c.start();
      await pumpEventQueue();
      store.bildir([_alindi]);
      await pumpEventQueue();
      await c.load();
      expect(api.verifyCalls, 1, reason: 'aynı hesapta yeniden denenmez');
      api.verifyError = null;
      await girisYap('u2');
      await pumpEventQueue();
      expect(api.verifyCalls, 2);
      expect(store.completed, hasLength(1));
    });

    test('doğrulama sürerken hesap değişirse yeni oyuncu eski bakiyeyi görmez', () async {
      c.start();
      await pumpEventQueue();
      final kapi = api.verifyGate = Completer<void>();
      api.verifyResult = {'status': 'granted', 'consumable': true, 'wallet_gems': 999};
      store.bildir([_alindi]);
      await pumpEventQueue();
      await girisYap('u2');
      kapi.complete();
      await pumpEventQueue();
      expect(oturum.user!.id, 'u2');
      expect(oturum.user!.gems, isNot(999));
      expect(c.state, isNot(PurchaseFlowState.success));
      expect(store.completed, hasLength(1), reason: 'ödeme yine de teslim edildi');
    });

    test('A→B→A: ilk oturumun cevabı ikinci A oturumuna mesaj ve bakiye yazmaz', () async {
      c.start();
      await pumpEventQueue();
      final kapi = api.verifyGate = Completer<void>();
      api.verifyResult = {'status': 'granted', 'consumable': true, 'wallet_gems': 999};
      store.bildir([_alindi]);
      await pumpEventQueue();
      await girisYap('u2');
      await girisYap('u1');
      kapi.complete();
      await pumpEventQueue();
      expect(oturum.user!.gems, isNot(999), reason: 'bakiye yeni oturumda sunucudan gelir');
      expect(c.state, PurchaseFlowState.idle);
      expect(c.message, isNull);
      expect(store.completed, hasLength(1));
    });

    test('ödeme sonrası katalog yüklenirken hesap değişirse başarı mesajı yeni oyuncuya çıkmaz', () async {
      c.start();
      await pumpEventQueue();
      store.bildir([_alindi]);
      final kapi = api.catalogGate = Completer<void>();
      await pumpEventQueue();
      api.catalogGate = null;
      await girisYap('u2');
      await pumpEventQueue();
      kapi.complete();
      await pumpEventQueue();
      expect(c.state, PurchaseFlowState.idle);
      expect(c.message, isNull);
    });

    for (final durum in [StorePurchaseStatus.canceled, StorePurchaseStatus.error, StorePurchaseStatus.pending]) {
      test('A\'nın mağaza olayı ($durum) B\'nin ekranına yazılmaz', () async {
        c.start();
        await pumpEventQueue();
        await c.buy(c.products.single);
        expect(c.busyProduct, isNotNull);
        await girisYap('u2');
        await pumpEventQueue();
        store.bildir([StorePurchase(storeProductId: 'gems_100', status: durum)]);
        await pumpEventQueue();
        expect(c.state, PurchaseFlowState.idle);
        expect(c.message, isNull);
      });
    }

    test('A\'nın ödemesi B açıkken gelir: B adına sorulmaz, A dönünce teslim edilir', () async {
      c.start();
      await pumpEventQueue();
      await c.buy(c.products.single);
      await girisYap('u2');
      await pumpEventQueue();
      store.bildir([_alindi]);
      await pumpEventQueue();
      expect(api.verifyCalls, 0);
      expect(store.completed, isEmpty);
      expect(c.message, isNull);
      await girisYap('u1');
      await pumpEventQueue();
      expect(api.verifyCalls, 1);
      expect(store.completed, hasLength(1));
    });

    test('satın alma başlatılırken hesap değişirse B kilitlenmez ve hata görmez', () async {
      c.start();
      await pumpEventQueue();
      final kapi = store.buyGate = Completer<bool>();
      final islem = c.buy(c.products.single);
      await girisYap('u2');
      await pumpEventQueue();
      kapi.complete(false);
      await islem;
      expect(c.message, isNull);
      expect(c.busyProduct, isNull);
      expect(c.state, PurchaseFlowState.idle);
    });

    test('gecikmiş profil cevabı hesabı değiştirmez', () async {
      await girisYap('u2');
      await oturum.updateUser(const UserModel(id: 'u1', username: 'eski', gems: 999));
      expect(oturum.user!.id, 'u2');
      await oturum.clear();
      await oturum.updateUser(const UserModel(id: 'u1', username: 'eski'));
      expect(oturum.user, isNull);
    });
  });

  group('mağaza onayı başarısız', () {
    setUp(() async {
      final oturum = SessionManager(_Depo());
      await oturum.save(
        tokens: const AuthTokens(accessToken: 'a', refreshToken: 'r'),
        user: const UserModel(id: 'u1', username: 'test'),
      );
      c = PurchaseController(api, store, session: oturum);
      addTearDown(c.dispose);
    });

    test('ödül verildi, onay hata verdi: ekran kilitlenmez, başarı yazılır, onay yeniden denenir', () async {
      await c.load();
      await c.buy(c.products.single);
      expect(c.busyProduct, isNotNull);
      store.completeFailures = 1;
      await c.handleUpdates([_alindi]);
      expect(c.busyProduct, isNull);
      expect(c.state, PurchaseFlowState.success);
      // Başarının ardından gelen yükleme onayı tamamlar; sunucuya ikinci kez sorulmaz
      expect(store.consumed, hasLength(1));
      expect(api.verifyCalls, 1);
    });

    test('onay hep hata verirse her yüklemede bir kez denenir, sonra kapanır', () async {
      await c.load();
      store.completeFailures = 3;
      await c.handleUpdates([_alindi]);
      expect(c.busyProduct, isNull);
      expect(store.completed, isEmpty);
      await c.load();
      expect(store.completed, isEmpty);
      await c.load();
      expect(store.consumed, hasLength(1));
      final once = store.completeCalls;
      await c.load();
      expect(store.completeCalls, once, reason: 'kapanan işlem bir daha kapatılmaz');
      expect(api.verifyCalls, 1);
    });

    for (final durum in [StorePurchaseStatus.canceled, StorePurchaseStatus.error]) {
      test('$durum onayı hata verince listedeki öteki işlem yine teslim edilir', () async {
        await c.load();
        store.completeFailures = 1;
        await c.handleUpdates([StorePurchase(storeProductId: 'gems_100', status: durum, transactionId: 'x'), _alindi]);
        expect(store.completed, contains(_alindi));
        expect(c.busyProduct, isNull);
      });
    }

    test('bekleyen ödeme mağazayı kilitlemez', () async {
      await c.load();
      await c.buy(c.products.single);
      await c.handleUpdates([const StorePurchase(storeProductId: 'gems_100', status: StorePurchaseStatus.pending)]);
      expect(c.state, PurchaseFlowState.pending);
      expect(c.busyProduct, isNull);
      // Sonradan iptal edilirse oyuncu yine öğrenir
      await c.handleUpdates([const StorePurchase(storeProductId: 'gems_100', status: StorePurchaseStatus.canceled)]);
      expect(c.state, PurchaseFlowState.cancelled);
    });

    test('mağaza hiç cevap vermezse yirmi saniye sonra ekran açılır', () {
      fakeAsync((z) {
        c.load();
        z.flushMicrotasks();
        c.buy(c.products.single);
        store.completeGate = Completer();
        c.handleUpdates([_alindi]);
        z.elapse(const Duration(seconds: 45));
        expect(c.busyProduct, isNull);
        expect(c.state, PurchaseFlowState.success);
      });
    });

    test('mağaza sorgusu hata verirse yükleme ekranında kalınmaz', () async {
      store.priceError = true;
      await c.load();
      expect(c.state, PurchaseFlowState.idle);
      expect(c.enabled, isFalse);
      store.priceError = false;
      await c.load();
      expect(c.enabled, isTrue);
    });
  });

  test('oturum yoksa satın alma başlamaz', () async {
    await c.load();
    await c.buy(c.products.single);
    expect(c.busyProduct, isNull);
    expect(c.state, PurchaseFlowState.idle);
  });
}

class _Depo extends TokenStorage {
  Map<String, dynamic>? _k;
  @override
  Future<String?> readAccessToken() async => 'a';
  @override
  Future<String?> readRefreshToken() async => 'r';
  @override
  Future<void> saveTokens({required String accessToken, required String refreshToken}) async {}
  @override
  Future<void> saveUser(Map<String, dynamic> user) async => _k = user;
  @override
  Future<Map<String, dynamic>?> readUser() async => _k;
  @override
  Future<void> clear() async => _k = null;
}
