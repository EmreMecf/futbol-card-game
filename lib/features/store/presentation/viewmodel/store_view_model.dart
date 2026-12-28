import 'dart:async';

import 'package:clock/clock.dart';
import 'package:shared_models/shared_models.dart';

import '../../../../core/audio/game_audio.dart';
import '../../../../core/auth/session_manager.dart';
import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/error/app_exception.dart';
import '../../../../core/network/once_operation.dart';
import '../../../../core/network/pending_operations.dart';
import '../../domain/repositories/store_repository.dart';
import '../../../../core/l10n/app_language.dart';
import '../../../../core/utils/result.dart';

/// Cevabı kaybolan siparişin durumu (oyuncuya yazılır)
enum OrderCheck {
  none,

  /// Sunucuya soruluyor
  checking,

  /// Sunucuya ulaşılamıyor; sipariş saklı, yeniden sorulacak
  offline,

  /// Sipariş sunucuda yok: altın harcanmadı
  notCharged,
}

/// Magaza ekraninin beyni.
class StoreViewModel extends BaseViewModel {
  final StoreRepository _repository;
  final SessionManager _session;

  StoreViewModel(
    this._repository,
    this._session, {
    Future<DailyShopStatus?> Function()? dailyOffer,
    Future<PackOpenResult> Function(String key, String? offerId)? buyDailyOffer,
    Future<PackOpenResult?> Function(String key)? findDailyOrder,
    OnceOperation? once,
  })  // ignore: prefer_initializing_formals
      : _ayniOturum = _session.captureSession(),
        _teklifSor = dailyOffer,
        // ignore: prefer_initializing_formals
        _teklifAl = buyDailyOffer,
        _teklifSiparisi = findDailyOrder,
        _tekSefer = once ?? OnceOperation();

  final OnceOperation _tekSefer;
  final bool Function() _ayniOturum;

  // 044: GÜNÜN TEKLİFİ (kayıt yoksa ya da anahtar kapalıysa yok)
  final Future<DailyShopStatus?> Function()? _teklifSor;
  final Future<PackOpenResult> Function(String key, String? offerId)? _teklifAl;
  final Future<PackOpenResult?> Function(String key)? _teklifSiparisi;
  Timer? _teklifSaati;
  DailyShopStatus? _teklif;
  DailyShopStatus? get dailyOffer => _ayniOturum() && (_teklif?.enabled ?? false) ? _teklif : null;
  bool get canBuyDailyOffer {
    final t = dailyOffer;
    return t != null && !t.boughtToday && coins >= t.discountedPrice && _acilanPaket == null;
  }

  List<PackType> _paketler = [];
  List<PackType> get packs => _paketler;

  /// Acilan paketin sonucu (acilis animasyonu icin)
  PackOpenResult? _sonAcilis;
  PackOpenResult? get lastOpening => _ayniOturum() ? _sonAcilis : null;

  /// Su an hangi paket aciliyor? (buton kilidi icin)
  String? _acilanPaket;
  String? get openingPackSlug => _acilanPaket;

  /// Oyuncunun coin'i
  int get coins => _session.user?.coins ?? 0;

  bool canAfford(PackType paket) => coins >= paket.priceCoins;

  /// Vitrinde one cikarilacak TEK paket.
  ///
  /// Elle bir "featured" bayragi tutmak yerine veriden turetiliyor:
  /// Legend cikma ihtimali EN YUKSEK olan satin alinabilir paket.
  /// Boylece yeni bir paket eklendiginde vitrin kendiliginden
  /// guncelleniyor.
  ///
  /// Hepsini one cikarmak hicbirini one cikarmamakla ayni sey; bu
  /// yuzden yalnizca bir tane donuyor.
  String? get featuredSlug {
    PackType? enIyi;
    var enYuksek = 0;

    for (final p in _paketler) {
      if (!p.isPurchasable || p.priceCoins <= 0) continue;
      final legend = p.legendOdds?.weight ?? 0;
      if (legend > enYuksek) {
        enYuksek = legend;
        enIyi = p;
      }
    }
    return enIyi?.slug;
  }

  Future<void> load() async {
    final liste = await run(() => _repository.fetchPacks(), loadingState: ViewState.loading);

    if (liste != null) {
      _paketler = liste;
      safeNotify();
    }
    await loadDailyOffer();
    await checkOrders();
  }

  // ------------------------------------------------------------------
  // CEVABI KAYBOLAN SİPARİŞLER
  // ------------------------------------------------------------------
  static const _teklifNiyeti = 'gunun_teklifi';

  /// Her teklif ayrı niyettir: gece yarısından sonraki alış, dünkü teklifin
  /// sonucu bilinmeyen anahtarını kullanmaz. Kimlik göndermeyen eski sunucuda
  /// ve eski sürümün kaydında niyet yalındır.
  static String _teklifNiyetiOf(DailyShopStatus t) => t.offerId == null ? _teklifNiyeti : '$_teklifNiyeti:${t.offerId}';

  /// İstek hâlâ yolda olabilir; bu süreden önce "yapılmadı" denmez
  static const _yoldaOlabilir = Duration(minutes: 2);
  static const _yenidenSor = Duration(seconds: 5);

  OrderCheck _kontrol = OrderCheck.none;
  OrderCheck get orderCheck => _ayniOturum() ? _kontrol : OrderCheck.none;
  bool _soruluyor = false;
  bool _kapandi = false;
  Timer? _kontrolSaati;

  void _kontrolYaz(OrderCheck d) {
    if (_kontrol == d) return;
    _kontrol = d;
    safeNotify();
  }

  /// Önceki siparişlerin sonucunu sunucudan sorar; HİÇBİR ŞEY satın almaz.
  /// Yapılmışsa paket açılışı gösterilir, yapılmamışsa kayıt silinir.
  Future<void> checkOrders() async {
    final kayit = _tekSefer.pending;
    bool dur() => _kapandi || !_ayniOturum() || _acilanPaket != null || _sonAcilis != null;
    if (kayit == null || _soruluyor || dur()) return;
    _kontrolSaati?.cancel();
    _soruluyor = true;
    var durum = _kontrol == OrderCheck.notCharged ? OrderCheck.notCharged : OrderCheck.none;
    try {
      for (final p in await kayit.all()) {
        if (dur()) return;
        _kontrolYaz(OrderCheck.checking);
        final r = await _siparisSonucu(p);
        if (dur()) return;
        if (r == null) continue; // bu sunucu soramıyor; kayıt durur
        if (const {AppErrorType.network, AppErrorType.server}.contains(r.errorOrNull?.type)) {
          durum = OrderCheck.offline;
          break;
        }
        if (r.isFailure) continue;
        if (r.dataOrNull case final acilis?) {
          await _tekSefer.settle(p.key);
          if (dur()) return;
          _sonAcilis = acilis;
          final kullanici = _session.user;
          if (kullanici != null) await _session.updateUser(kullanici.copyWith(coins: acilis.coinsLeft));
          if (_teklifKaydi(p)) await loadDailyOffer();
          durum = OrderCheck.none;
          break;
        }
        if (p.age < _yoldaOlabilir) {
          durum = OrderCheck.checking;
        } else {
          await _tekSefer.settle(p.key);
          if (durum == OrderCheck.none) durum = OrderCheck.notCharged;
        }
      }
    } finally {
      _soruluyor = false;
      if (!dur() || _sonAcilis != null) _kontrolYaz(durum);
      if (!dur() && (durum == OrderCheck.checking || durum == OrderCheck.offline)) {
        _kontrolSaati = Timer(_yenidenSor, checkOrders);
      }
    }
  }

  static bool _teklifKaydi(PendingOperation p) => p.intent == _teklifNiyeti || p.intent.startsWith('$_teklifNiyeti:');

  /// Başarı + null: işlem yapılmamış. null: sorulamıyor.
  ///
  /// Cevap yalnız SUNUCUNUN sipariş kaydından gelir; ekrandaki "bugün alındı"
  /// bilgisi mağaza açıldığı andan kalma olabilir, kanıt sayılmaz.
  Future<Result<PackOpenResult?>?> _siparisSonucu(PendingOperation p) async {
    final sor = _teklifSiparisi;
    if (_teklifKaydi(p) && sor == null) return null;
    final r = _teklifKaydi(p)
        ? await Result.guard(() => sor!(p.key))
        : await _repository.findOrder(p.intent, idempotencyKey: p.key);
    // Ucu tanımayan eski sunucu
    return r.errorOrNull?.type == AppErrorType.unknown ? null : r;
  }

  AppException _belirsizse(AppException hata) => !_tekSefer.isUncertain
      ? hata
      : AppException(
          message: 'Sonuç alınamadı. İşlem kontrol ediliyor; altının ikinci kez harcanmaz.'.tr,
          type: hata.type,
          technicalDetail: hata.technicalDetail,
        );

  void _belirsizseKontrolEt() {
    if (_tekSefer.pending == null || !_tekSefer.isUncertain) return;
    _kontrolYaz(OrderCheck.checking);
    _kontrolSaati?.cancel();
    _kontrolSaati = Timer(_yenidenSor, checkOrders);
  }

  @override
  void dispose() {
    _kapandi = true;
    _kontrolSaati?.cancel();
    _teklifSaati?.cancel();
    super.dispose();
  }

  Future<void> loadDailyOffer() async {
    final sor = _teklifSor;
    if (sor == null || !_ayniOturum()) return;
    final teklif = await sor();
    if (_kapandi || !_ayniOturum()) return;
    _teklif = teklif;
    _teklifSaati?.cancel();
    if (teklif?.nextResetAt case final bitis?) {
      // Mağaza açıkken teklif bitince yenisi gelir. Telefonun saati ileriyse
      // sunucu hâlâ eski teklifi verir; o zaman yarım dakikada bir sorulur.
      final kalan = bitis.difference(clock.now()) + const Duration(seconds: 1);
      _teklifSaati = Timer(kalan > Duration.zero ? kalan : const Duration(seconds: 30), loadDailyOffer);
    }
    safeNotify();
  }

  /// 044: günün teklifini al; başarılıysa [lastOpening] dolar (aynı açılış).
  /// Ekranda görülen teklifin kimliği gönderilir (125): sunucuda teklif
  /// değiştiyse alış yapılmaz, yenisi yüklenir ve oyuncu yeniden onaylar.
  Future<bool> buyDailyOffer() async {
    final al = _teklifAl;
    final teklif = dailyOffer;
    if (al == null || teklif == null || !canBuyDailyOffer) return false;
    _acilanPaket = teklif.packSlug;
    _sonAcilis = null;
    _kontrol = OrderCheck.none;
    safeNotify();
    final sonuc = await _tekSefer.run(
      _teklifNiyetiOf(teklif),
      (k) => Result.guard(() => al(k, teklif.offerId)),
      isCurrent: _ayniOturum,
    );
    _acilanPaket = null;
    if (!_ayniOturum()) return false;
    if (sonuc.errorOrNull case final hata?) {
      final degisti = hata.technicalDetail == 'offer_changed';
      setError(_belirsizse(AppException(
        message: degisti
            ? 'Günün teklifi yenilendi. Altının harcanmadı; yeni paketi ve fiyatı görüp tekrar onayla.'.tr
            : 'Günün teklifi alınamadı. Tekrar dene.'.tr,
        technicalDetail: hata.technicalDetail,
        type: hata.type,
      )));
      _belirsizseKontrolEt();
      // Kesin ret: ekrandaki teklif eskidir (gün döndü ya da başka cihazda alındı)
      if (!_tekSefer.isUncertain) await loadDailyOffer();
      return false;
    }
    _sonAcilis = sonuc.dataOrNull;
    safeNotify();
    GameAudio.sfx(Sfx.purchase);
    final kullanici = _session.user;
    final acilis = _sonAcilis;
    if (kullanici != null && acilis != null) {
      await _session.updateUser(kullanici.copyWith(coins: acilis.coinsLeft));
    }
    await loadDailyOffer();
    if (!_ayniOturum()) return false;
    safeNotify();
    return true;
  }

  /// Paketi acar. Basariliysa [lastOpening] doldurulur.
  Future<bool> openPack(PackType paket) async {
    if (!_ayniOturum() || _acilanPaket != null) return false;

    // Sunucu zaten kontrol ediyor; burasi sadece gereksiz istek atmamak icin
    if (!canAfford(paket)) {
      return false;
    }

    _acilanPaket = paket.slug;
    _sonAcilis = null;
    _kontrol = OrderCheck.none;
    safeNotify();

    final sonuc = await _tekSefer.run(
      paket.slug,
      (k) => _repository.openPack(paket.slug, idempotencyKey: k),
      isCurrent: _ayniOturum,
    );
    _acilanPaket = null;
    if (!_ayniOturum()) return false;

    final hata = sonuc.errorOrNull;
    if (hata != null) {
      setError(_belirsizse(hata));
      _belirsizseKontrolEt();
      safeNotify();
      return false;
    }

    _sonAcilis = sonuc.dataOrNull;

    // Coin degisti; oturumu guncelle ki ust bantta dogru gorunsun
    final kullanici = _session.user;
    final acilis = _sonAcilis;
    if (kullanici != null && acilis != null) {
      await _session.updateUser(kullanici.copyWith(coins: acilis.coinsLeft));
    }

    if (!_ayniOturum()) return false;
    safeNotify();
    GameAudio.sfx(Sfx.purchase);
    return true;
  }

  /// Acilis animasyonu bitince cagrilir
  void clearOpening() {
    _sonAcilis = null;
    safeNotify();
    // Sırada sonucu bilinmeyen başka sipariş olabilir
    unawaited(checkOrders());
  }
}
