import 'dart:async';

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
    Future<PackOpenResult> Function(String key)? buyDailyOffer,
    OnceOperation? once,
  })  // ignore: prefer_initializing_formals
      : _ayniOturum = _session.captureSession(),
        _teklifSor = dailyOffer,
        // ignore: prefer_initializing_formals
        _teklifAl = buyDailyOffer,
        _tekSefer = once ?? OnceOperation();

  final OnceOperation _tekSefer;
  final bool Function() _ayniOturum;

  // 044: GÜNÜN TEKLİFİ (kayıt yoksa ya da anahtar kapalıysa yok)
  final Future<DailyShopStatus?> Function()? _teklifSor;
  final Future<PackOpenResult> Function(String key)? _teklifAl;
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
          await kayit.remove(p.key);
          if (dur()) return;
          _sonAcilis = acilis;
          await _altiniYaz(p, acilis);
          durum = OrderCheck.none;
          break;
        }
        if (p.age < _yoldaOlabilir) {
          durum = OrderCheck.checking;
        } else {
          await kayit.remove(p.key);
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

  /// Başarı + null: işlem yapılmamış. null: sorulamıyor.
  Future<Result<PackOpenResult?>?> _siparisSonucu(PendingOperation p) async {
    if (p.intent != _teklifNiyeti) {
      final r = await _repository.findOrder(p.intent, idempotencyKey: p.key);
      // Ucu tanımayan eski sunucu
      return r.errorOrNull?.type == AppErrorType.unknown ? null : r;
    }
    // Günün teklifi günde bir kez alınır: "alındı" diyorsa aynı anahtar ilk
    // sonucu döner, yeni alış yapmaz.
    final teklif = _teklif;
    final al = _teklifAl;
    if (teklif == null || al == null) return null;
    if (!teklif.boughtToday) return const Success(null);
    final r = await Result.guard(() => al(p.key));
    if (r.errorOrNull?.type == AppErrorType.gameRule && r.errorOrNull?.technicalDetail != 'idempotency_in_progress') {
      return const Success(null);
    }
    return r;
  }

  Future<void> _altiniYaz(PendingOperation p, PackOpenResult acilis) async {
    // Teklifin saklı cevabındaki bakiye o ana aittir; paketinki günceldir (112)
    if (p.intent == _teklifNiyeti && p.age > _yoldaOlabilir) return;
    final kullanici = _session.user;
    if (kullanici != null) await _session.updateUser(kullanici.copyWith(coins: acilis.coinsLeft));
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
    super.dispose();
  }

  Future<void> loadDailyOffer() async {
    final sor = _teklifSor;
    if (sor == null || !_ayniOturum()) return;
    final teklif = await sor();
    if (!_ayniOturum()) return;
    _teklif = teklif;
    safeNotify();
  }

  /// 044: günün teklifini al; başarılıysa [lastOpening] dolar (aynı açılış).
  Future<bool> buyDailyOffer() async {
    final al = _teklifAl;
    if (al == null || !canBuyDailyOffer) return false;
    _acilanPaket = dailyOffer!.packSlug;
    _sonAcilis = null;
    safeNotify();
    _kontrol = OrderCheck.none;
    final sonuc = await _tekSefer.run(_teklifNiyeti, (k) => Result.guard(() => al(k)), isCurrent: _ayniOturum);
    _acilanPaket = null;
    if (!_ayniOturum()) return false;
    if (sonuc.errorOrNull case final hata?) {
      setError(_belirsizse(AppException(
        message: 'Günün teklifi alınamadı. Tekrar dene.'.tr,
        technicalDetail: hata.technicalDetail,
        type: hata.type,
      )));
      _belirsizseKontrolEt();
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
