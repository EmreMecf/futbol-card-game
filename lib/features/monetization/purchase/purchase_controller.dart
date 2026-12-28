import 'dart:async';

import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../../../core/auth/session_manager.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/logger.dart';
import '../../../core/utils/result.dart';
import '../monetization_models.dart';
import 'store_client.dart';

/// Sunucu kataloğundaki ürün + mağazadaki gerçek fiyat
class ShopProduct {
  final String id;
  final String category;
  final String storeProductId;
  final bool consumable;
  final String name;
  final String description;
  final int paidGems;
  final bool owned;
  final StorePrice? price;

  /// 062: içerikteki kozmetikler (başlangıç paketi çerçevesi)
  final List<String> itemSlugs;
  const ShopProduct({
    required this.id,
    required this.category,
    required this.storeProductId,
    required this.consumable,
    required this.name,
    required this.description,
    this.paidGems = 0,
    this.owned = false,
    this.price,
    this.itemSlugs = const [],
  });

  factory ShopProduct.fromJson(Map<String, dynamic> j, StorePrice? price) => ShopProduct(
    id: j['id'].toString(),
    category: j['category']?.toString() ?? '',
    storeProductId: j['store_product_id'].toString(),
    consumable: j['product_type'] == 'consumable',
    name: j['name']?.toString() ?? '',
    description: j['description']?.toString() ?? '',
    paidGems: (j['contents'] is Map ? (j['contents']['paid_gems'] as num?)?.toInt() : null) ?? 0,
    owned: j['problem'] == 'already_owned',
    price: price,
    itemSlugs: [
      if (j['contents'] is Map && j['contents']['items'] is List)
        for (final i in j['contents']['items'] as List)
          if (i is Map && i['slug'] != null) i['slug'].toString(),
    ],
  );

  /// Mağaza fiyatı yoksa satılamaz (fiyat uydurulmaz)
  bool get purchasable => price != null && !owned;
}

class PurchaseApi {
  final ApiClient api;
  PurchaseApi(this.api);

  Future<Map<String, dynamic>> catalog() =>
      api.get('/purchases/catalog', sorgu: {'platform': purchasePlatform, 'app_version': kAppVersion});

  Future<Map<String, dynamic>> verify(StorePurchase p) => api.post(
    '/purchases/verify',
    oturumaBagli: true,
    govde: {
      'platform': purchasePlatform,
      'app_version': kAppVersion,
      'product_id': p.storeProductId,
      'purchase_token': ?p.purchaseToken,
      'transaction_id': ?p.transactionId,
    },
  );
}

enum PurchaseFlowState { idle, loading, purchasing, pending, verifying, success, failed, cancelled }

/// 061 — SATIN ALMA AKIŞI.
///
///   * Ürün listesi SUNUCUDAN, fiyat MAĞAZADAN (yerel para birimi). İkisi
///     birden yoksa ürün gösterilmez.
///   * Mağaza "satın alındı" deyince ödül VERİLMEZ: işlem sunucuya
///     gönderilir, sunucu mağaza API'siyle doğrular ve ödülü verir.
///     Mağazaya "tamamlandı" ancak bundan sonra denir; böylece uygulama
///     yarıda kapansa da işlem açılışta yeniden gelir ve kurtarılır.
///   * Bekleyen ödeme (ör. operatör faturası) ödül vermez; tamamlanınca
///     mağaza yeniden bildirir.
///   * Her bekleyişten (await) sonra oturum yeniden denetlenir: A→B→A geçişinde
///     bile önceki oturumun sonucu, bakiyesi ve mesajı yeni oturuma yazılmaz.
///     Ödemenin mağazada kapatılması oturuma bağlı değildir; teslim kaybolmaz.
///   * Uygulama boyunca TEK ÖRNEKTİR: [start] ile açılıştan itibaren dinler.
///     Ekranlar yalnız durumunu gösterir, kapatmaz (dispose etmez).
class PurchaseController extends ChangeNotifier {
  final PurchaseApi _api;
  final StoreClient _store;
  final SessionManager? _session;
  StreamSubscription<List<StorePurchase>>? _abone;

  PurchaseController(this._api, this._store, {SessionManager? session})
    // ignore: prefer_initializing_formals
    : _session = session;

  bool _acik = false;

  /// Satın alma bu oyuncuya açık mı (sunucu bayrağı + mağaza hazır)
  bool get enabled => _acik;

  List<ShopProduct> _urunler = const [];
  List<ShopProduct> get products => _urunler;

  PurchaseFlowState _durum = PurchaseFlowState.idle;
  PurchaseFlowState get state => _durum;

  String? _mesaj;
  String? get message => _mesaj;

  String? _islenen;
  String? get busyProduct => _islenen;

  bool _bitti = false;
  String? _hesap;
  String? get _aktifHesap => (_session?.isSignedIn ?? false) ? _session!.user?.id : null;

  /// Bu oturum hâlâ sürüyor mu? Aynı oyuncu çıkıp yeniden girse de false olur.
  bool Function() _oturumuIzle() => _session?.captureSession() ?? () => true;

  /// Mağaza ürünü → satın almayı başlatan oyuncu (mağaza olayı hesabı söylemez)
  final Map<String, String> _alici = {};

  /// Bu oturumda onay bekleyen ödemeler: sonradan gelen iptal ya da hata oyuncuya söylenir
  final Set<String> _onayBekleyen = {};

  /// Açılışta bir kez çağrılır: oturum açık olduğu sürece ödemeleri dinler,
  /// her hesap girişinde yarım kalan ödemeleri tamamlar (mağaza ekranı
  /// hiç açılmasa da).
  void start() {
    if (_store is NoStoreClient) return;
    _session?.addListener(_oturumDegisti);
    _oturumDegisti();
  }

  void _oturumDegisti() {
    final hesap = _aktifHesap;
    if (hesap == _hesap) return;
    _hesap = hesap;
    // Önceki hesabın sahipliği ve mesajı yeni oyuncuya görünmesin
    _acik = false;
    _urunler = const [];
    _islenen = null;
    _onayBekleyen.clear();
    _git(PurchaseFlowState.idle);
    if (hesap != null) unawaited(load());
  }

  @override
  void notifyListeners() {
    if (!_bitti) super.notifyListeners();
  }

  void _git(PurchaseFlowState s, [String? m]) {
    _durum = s;
    _mesaj = m;
    notifyListeners();
  }

  /// Katalog + fiyatlar; ayrıca bekleyen/yarım kalmış işlemleri dinler
  Future<void> load() async {
    _abone ??= _store.updates.listen(_guncellemeler);
    _durum = PurchaseFlowState.loading;
    _mesaj = null;
    // Ekran kurulurken (initState) çağrılabilir: dinleyiciler çizim bitince haber alır
    scheduleMicrotask(notifyListeners);
    final ayni = _oturumuIzle();
    final k = (await Result.guard(_api.catalog)).dataOrNull;
    final hazir = (await Result.guard(_store.isAvailable)).dataOrNull ?? false;
    // Bu sırada hesap değiştiyse katalog eskidir; yeni hesap kendisi yükler
    if (!ayni()) return;
    if (k == null || k['enabled'] != true || !hazir) {
      _acik = false;
      _urunler = const [];
      _git(PurchaseFlowState.idle);
      // Satış kapalı olsa da ödenmiş işlem teslim edilir
      if (hazir) await _yarimKalanlariKurtar();
      return;
    }
    final ham = [for (final p in k['products'] as List? ?? const []) Map<String, dynamic>.from(p as Map)];
    // Mağaza cevap vermezse ürün gösterilmez; ekran yükleniyor durumunda kalmaz
    final fiyatlar =
        (await Result.guard(() => _store.prices({for (final p in ham) p['store_product_id'].toString()}))).dataOrNull ??
        const <String, StorePrice>{};
    if (!ayni()) return;
    _urunler = [
      for (final p in ham)
        if (fiyatlar.containsKey(p['store_product_id'])) ShopProduct.fromJson(p, fiyatlar[p['store_product_id']]),
    ];
    _acik = _urunler.isNotEmpty;
    _git(PurchaseFlowState.idle);
    await _yarimKalanlariKurtar();
  }

  /// Kurtarmanın denendiği oyuncu (hesap değişince yeniden denenir)
  String? _kurtarilanHesap;

  /// Teslim edilemeyen işlemler ve onları reddeden hesap (null: geçici
  /// hata, her yüklemede yeniden denenir; dolu: o hesapta denenmez)
  final Map<String, (StorePurchase, String?)> _ertelenen = {};
  bool _kurtariliyor = false;

  /// Sunucuda sonucu KESİN ama mağazada kapatılamamış işlemler (anahtar →
  /// işlem, tüketilecek mi). Ödül takibinden ayrıdır: yeniden doğrulanmaz,
  /// oyuncuya gösterilmez; her yüklemede yalnız kapatma yeniden denenir.
  final Map<String, (StorePurchase, bool)> _kapanacak = {};

  /// Mağazaya "tamam" de. Hata ya da cevapsızlık akışı durdurmaz: işlem
  /// saklanır. Uygulama kapanırsa mağaza onu açılışta yeniden bildirir ve
  /// sunucu ikinci kez ödül vermez.
  Future<void> _kapat(StorePurchase p, {bool consume = false}) async {
    final r = await Result.guard(() => _store.complete(p, consume: consume).timeout(_kapatmaSuresi));
    if (r.isFailure) {
      _kapanacak[_anahtar(p)] = (p, consume);
      AppLogger.warning('Mağaza onayı tamamlanamadı, yeniden denenecek: ${r.errorOrNull?.technicalDetail}', tag: 'IAP');
    } else {
      _kapanacak.remove(_anahtar(p));
    }
  }

  static const _kapatmaSuresi = Duration(seconds: 20);

  static String _anahtar(StorePurchase p) => p.transactionId ?? p.purchaseToken ?? p.storeProductId;

  /// Ödenmiş ama teslim edilmemiş / tüketilmemiş işlemleri her hesap için
  /// BİR KEZ mağazadan sorup sunucuya doğrulat (uygulama satın alma
  /// sırasında kapandıysa). Sunucu aynı işleme ikinci kez ödül vermez;
  /// yalnız eksik teslimi tamamlar. Geçici hatada kalanlar sonraki
  /// yüklemede yeniden denenir.
  Future<void> _yarimKalanlariKurtar() async {
    final hesap = _aktifHesap;
    // Doğrulama başarılı olunca load() yeniden çağrılır: iç içe girmesin
    if (hesap == null || _kurtariliyor) return;
    _kurtariliyor = true;
    try {
      for (final (p, consume) in [..._kapanacak.values]) {
        await _kapat(p, consume: consume);
      }
      final kalan = {
        for (final e in _ertelenen.entries)
          if (e.value.$2 != hesap) e.key: e.value.$1,
      };
      if (_kurtarilanHesap != hesap) {
        final tuketilebilir = {for (final p in _urunler) if (p.consumable) p.storeProductId};
        final sorulan = (await Result.guard(() => _store.unfinished(tuketilebilir))).dataOrNull;
        if (sorulan != null) {
          // Katalog okunamadıysa liste eksik olabilir: sonraki yüklemede yine sorulur
          if (_urunler.isNotEmpty) _kurtarilanHesap = hesap;
          for (final p in sorulan) {
            if (_ertelenen[_anahtar(p)]?.$2 != hesap && !_kapanacak.containsKey(_anahtar(p))) kalan[_anahtar(p)] = p;
          }
        }
      }
      if (kalan.isNotEmpty && _aktifHesap == hesap) await _guncellemeler([...kalan.values], kurtarma: true);
    } finally {
      _kurtariliyor = false;
    }
    // Bu sırada başka hesaba geçildiyse onun ödemelerine de bakılır
    final simdi = _aktifHesap;
    if (simdi != null && simdi != hesap) await _yarimKalanlariKurtar();
  }

  /// Ürün tüketilebilir mi (elmas paketi)? Sunucu cevabı önceliklidir.
  bool _tuketilir(StorePurchase p, [Map<String, dynamic>? cevap]) {
    final s = cevap?['consumable'];
    if (s is bool) return s;
    for (final u in _urunler) {
      if (u.storeProductId == p.storeProductId) return u.consumable;
    }
    return false;
  }

  Future<void> buy(ShopProduct p) async {
    final kullanici = _session?.user;
    if (!p.purchasable || _islenen != null || kullanici == null) return;
    final ayni = _oturumuIzle();
    _islenen = p.id;
    _alici[p.storeProductId] = kullanici.id;
    _git(PurchaseFlowState.purchasing);
    final basladi =
        (await Result.guard(
          () => _store.buy(p.storeProductId, consumable: p.consumable, accountId: kullanici.id),
        )).dataOrNull ??
        false;
    if (!basladi) _alici.remove(p.storeProductId);
    if (!basladi && ayni()) {
      _islenen = null;
      _git(PurchaseFlowState.failed, 'Satın alma başlatılamadı.'.tr);
    }
    // Sonuç mağaza akışından (_guncellemeler) gelir
  }

  Future<void> restore() => _store.restore();

  /// [kurtarma]: mağazadan sorulan yarım işlemler. Onların sahibini yalnız
  /// sunucu bilir; canlı olaylarda satın almayı başlatan hesap bellidir.
  Future<void> _guncellemeler(List<StorePurchase> liste, {bool kurtarma = false}) async {
    for (final p in liste) {
      final sahip = kurtarma ? null : _alici[p.storeProductId];
      final baskasinin = _session != null && sahip != null && sahip != _aktifHesap;
      // İptal ve hata, yalnız bu oturumda satın alma sürüyorsa oyuncuya söylenir
      final goster = _session == null || (!baskasinin && (_islenen != null || _onayBekleyen.contains(p.storeProductId)));
      switch (p.status) {
        case StorePurchaseStatus.pending:
          if (baskasinin) continue;
          // Onay günler sürebilir: mağazanın geri kalanı kilitli kalmaz
          _islenen = null;
          _onayBekleyen.add(p.storeProductId);
          _git(PurchaseFlowState.pending, 'Ödeme onay bekliyor. Onaylanınca elmasların hesabına geçecek.'.tr);
        case StorePurchaseStatus.canceled:
          _alici.remove(p.storeProductId);
          _onayBekleyen.remove(p.storeProductId);
          if (goster) {
            _islenen = null;
            _git(PurchaseFlowState.cancelled, 'Satın alma iptal edildi.'.tr);
          }
          await _kapat(p);
        case StorePurchaseStatus.error:
          _alici.remove(p.storeProductId);
          _onayBekleyen.remove(p.storeProductId);
          if (goster) {
            _islenen = null;
            _git(PurchaseFlowState.failed, 'Satın alma tamamlanamadı. Ücret alınmadıysa tekrar deneyebilirsin.'.tr);
          }
          await _kapat(p);
        case StorePurchaseStatus.purchased:
        case StorePurchaseStatus.restored:
          if (baskasinin) {
            // Sahibi dönünce doğrulanır; bu oyuncuya sorulmaz ve gösterilmez
            _ertelenen[_anahtar(p)] = (p, _aktifHesap);
            continue;
          }
          _onayBekleyen.remove(p.storeProductId);
          await _dogrula(p, kurtarma: kurtarma);
      }
    }
  }

  Future<void> _dogrula(StorePurchase p, {bool kurtarma = false}) async {
    final hesap = _aktifHesap;
    // Oturum kapalıyken gelen ödeme saklanır, hesap açılınca doğrulanır
    if (_session != null && hesap == null) {
      _ertelenen[_anahtar(p)] = (p, null);
      return;
    }
    final ayni = _oturumuIzle();
    _git(PurchaseFlowState.verifying, 'Satın alma doğrulanıyor…'.tr);
    final r = await Result.guard(() => _api.verify(p));
    final cevap = r.dataOrNull;
    final hata = r.errorOrNull;
    // Cevap gelene kadar hesap değiştiyse sonuç ve bakiye yeni oyuncuya yazılmaz
    final ayniOturum = ayni();
    if (cevap != null) {
      _ertelenen.remove(_anahtar(p));
      if (cevap['status'] != 'pending' && _alici[p.storeProductId] == hesap) _alici.remove(p.storeProductId);
      final durum = cevap['status'];
      if (durum == 'pending') {
        if (!ayniOturum) return;
        _islenen = null;
        _git(PurchaseFlowState.pending, 'Ödeme onay bekliyor. Onaylanınca elmasların hesabına geçecek.'.tr);
        return;
      }
      // Sunucu ödülü verdi (ya da zaten vermişti): artık mağazaya "tamam" de.
      // Elmas paketi ancak şimdi tüketilir (yeniden satın alınabilsin).
      await _kapat(p, consume: _tuketilir(p, cevap));
      if (!ayni()) return;
      _islenen = null;
      final elmas = (cevap['wallet_gems'] as num?)?.toInt();
      final paid = ((cevap['wallet_paid_gems'] ?? cevap['paid_gems']) as num?)?.toInt();
      final u = _session?.user;
      if (u != null && (elmas != null || paid != null)) {
        await _session!.updateUser(u.copyWith(gems: elmas ?? u.gems, paidGems: paid ?? u.paidGems));
      }
      // Önce kataloğu yenile (sahiplik), sonra sonucu yaz: load() durumu
      // sıfırladığı için ters sırada başarı mesajı hemen kayboluyordu.
      if (!ayni()) return;
      await load();
      if (!ayni()) return;
      if (durum == 'failed') {
        _git(PurchaseFlowState.failed, 'Bu ürün zaten alınmış; ücret iadesi için destekle iletişime geç.'.tr);
      } else {
        _git(PurchaseFlowState.success, 'Satın alma tamamlandı!'.tr);
      }
      return;
    }
    // Geçici hata: mağazaya "tamam" DENMEZ; işlem saklanır, sonraki
    // yüklemede ya da açılışta doğrulama tekrar denenir (ödeme kaybolmaz).
    final kod = hata?.technicalDetail;
    // Ödeme BAŞKA bir oyun hesabına ait (aynı telefonda iki hesap): işleme
    // dokunulmaz. Tüketilirse asıl sahibi elmasını hiç alamaz; o hesap
    // açılınca işlem yeniden doğrulanır.
    final baskaHesap = const {'account_mismatch', 'purchase_belongs_to_another_account'}.contains(kod);
    final kalici = const {'invalid_receipt', 'purchase_cancelled', 'wrong_product', 'wrong_app'}.contains(kod);
    // Kalıcı ret: işlem kapatılır; tüketilebilir ürün takılı kalmasın
    if (kalici) {
      _ertelenen.remove(_anahtar(p));
      await _kapat(p, consume: _tuketilir(p));
    } else {
      _ertelenen[_anahtar(p)] = (p, baskaHesap ? hesap : null);
    }
    if (!ayni()) return;
    // Açılışta bulunan ödeme başkasının: bu oyuncunun bir işlemi yok
    if (baskaHesap && kurtarma) return _git(PurchaseFlowState.idle);
    _islenen = null;
    _git(
      PurchaseFlowState.failed,
      baskaHesap
          ? 'Bu satın alma başka bir oyun hesabına ait. O hesapla girince teslim edilir.'.tr
          : kalici
          ? 'Satın alma doğrulanamadı.'.tr
          : 'Satın alma şu an doğrulanamadı; ödemen kaybolmaz, uygulama açılınca yeniden denenecek.'.tr,
    );
  }

  /// Mağaza güncellemesini doğrudan işle (testler ve geri yükleme)
  Future<void> handleUpdates(List<StorePurchase> l) => _guncellemeler(l);

  @override
  void dispose() {
    _bitti = true;
    _session?.removeListener(_oturumDegisti);
    _abone?.cancel();
    super.dispose();
  }
}
