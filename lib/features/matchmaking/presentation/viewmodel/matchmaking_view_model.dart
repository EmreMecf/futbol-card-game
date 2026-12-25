import 'dart:async';

import 'package:shared_models/shared_models.dart';

import '../../../../core/auth/session_manager.dart';
import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/error/app_exception.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/websocket_service.dart';
import '../../../../core/utils/logger.dart';
import '../../../deck/domain/deck_rules.dart';
import '../../domain/repositories/matchmaking_repository.dart';
import '../../../../core/l10n/app_language.dart';

/// Eslestirme ekraninin asamalari
enum MatchmakingStage {
  /// Kadro ve koruma secimi
  preparing,

  /// Kuyrukta rakip bekleniyor
  searching,

  /// Rakip bulundu, oyun ekranina geciliyor
  found,
}

/// Eslestirme ekraninin beyni.
///
/// RAKIP NASIL BULUNUYOR? (iki kanal birden)
///
///   1. WebSocket  -> Rakip bulundugunda sunucu ANINDA haber verir.
///                    Normal durumda eslesme bu kanaldan gelir.
///
///   2. Yoklama    -> Her 4 saniyede bir find_match tekrar cagrilir.
///                    Iki isi birden yapar:
///                      a) WebSocket koptuysa yedek kanal olur,
///                      b) kuyruk kaydinin `updated_at` alanini tazeler.
///                         Sunucu 2 dakikadir guncellenmeyen kayitlari
///                         "bayat" sayip siliyor; yoklama olmasa uzun
///                         bekleyen oyuncu kuyruktan dusederdi.
class MatchmakingViewModel extends BaseViewModel {
  final MatchmakingRepository _repository;
  final WebSocketService _socket;
  final SessionManager _session;

  StreamSubscription<RealtimeEvent>? _olayAboneligi;
  Timer? _yoklamaZamanlayici;
  // Yoklama hataları iki cihazı da sessiz bir arama ekranında bırakmasın

  /// Süren aramanın kimliği. Her arama yeni kimlik alır; önceki aramanın geç
  /// gelen cevabı yeni aramayı ya da zamanlayıcısını etkilemez.
  String? _aramaId;

  /// Cevabı beklenen yoklamanın arama kimliği
  String? _yoklanan;

  /// Oyuncunun zaten yönlendirildiği maç: ikinci kez açılmaz
  String? _girilenMac;

  Timer? _iptalTekrari;
  bool _kapandi = false;
  int _consecutivePollFailures = 0;
  String? _searchWarning;
  String? get searchWarning => _searchWarning;


  MatchmakingViewModel(
    this._repository,
    this._socket,
    this._session, {
    Future<bool> Function()? cardLossEnabled,
    Future<(bool, Duration)> Function()? trainingOffer,
    Future<bool> Function()? rankedBots,
    Future<TutorialStatus?> Function()? tutorialStatus,
  })  // ignore: prefer_initializing_formals
      : _kartKaybiSor = cardLossEnabled,
        // ignore: prefer_initializing_formals
        _antrenmanSor = trainingOffer,
        // ignore: prefer_initializing_formals
        _dereceliBotSor = rankedBots,
        // ignore: prefer_initializing_formals
        _ogreticiSor = tutorialStatus;

  /// 042: öğretici durumu. Kayıt yoksa (testler) yok sayılır.
  final Future<TutorialStatus?> Function()? _ogreticiSor;
  TutorialStatus? _ogretici;
  TutorialStatus? get tutorial => _ogretici;

  /// 041: antrenman modu açık mı? Kayıt yoksa (testler) kapalı.
  final Future<(bool, Duration)> Function()? _antrenmanSor;
  bool _antrenman = false;
  Duration _antrenmanOneri = const Duration(seconds: 20);
  bool get trainingEnabled => _antrenman;

  /// 108: dereceli maç uygun rakip çıkmazsa botla başlayabilir mi? Bilgi satırı.
  final Future<bool> Function()? _dereceliBotSor;
  bool _dereceliBot = false;
  bool get rankedBotsPossible => _dereceliBot;

  /// Aramada "Botla antrenman" düğmesi çıksın mı? (099: süre gruba göre)
  bool get offersTraining => _antrenman && searchDuration >= _antrenmanOneri;

  /// Sunucuya gitmiş, cevabı beklenen arama isteği
  Future<void>? _aramaIstegi;

  /// 037 (R2): dereceli maçta kalıcı kart kaybı açık mı? Kayıt yoksa
  /// (testler) bugünkü davranış: açık.
  final Future<bool> Function()? _kartKaybiSor;
  bool _kartKaybi = true;
  bool get cardLossEnabled => _kartKaybi;

  // ------------------------------------------------------------------
  // DURUM
  // ------------------------------------------------------------------
  MatchmakingStage _asama = MatchmakingStage.preparing;
  MatchmakingStage get stage => _asama;

  List<DeckSummary> _desteler = [];
  List<DeckSummary> get decks => _desteler;

  DeckSummary? _seciliDeste;
  DeckSummary? get selectedDeck => _seciliDeste;

  List<InventoryCard> _desteKartlari = [];
  List<InventoryCard> get deckCards => _desteKartlari;

  DeckValidation? _dogrulama;
  DeckValidation? get validation => _dogrulama;

  final Set<String> _korunanlar = {};
  Set<String> get protectedCardIds => Set.unmodifiable(_korunanlar);

  String? _bulunanMacId;
  String? get foundMatchId => _bulunanMacId;

  DateTime? _aramaBaslangici;

  /// Kuyrukta ne kadardir bekliyoruz?
  Duration get searchDuration {
    final baslangic = _aramaBaslangici;
    if (baslangic == null) return Duration.zero;
    return DateTime.now().difference(baslangic);
  }

  /// Maca girerken en fazla kac kart korunabilir?
  int get maxProtection => _session.protectionSlots
      .clamp(0, GameRules.maxProtectionSlots);

  /// Daha kart korumaya alinabilir mi?
  bool get canProtectMore => _korunanlar.length < maxProtection;

  /// Mac aranabilir mi?
  bool _startingTutorial = false;

  bool get canSearch =>
      !_startingTutorial &&
      _seciliDeste != null &&
      (_dogrulama?.isValid ?? false) &&
      _asama == MatchmakingStage.preparing;

  // ------------------------------------------------------------------
  // HAZIRLIK
  // ------------------------------------------------------------------
  Future<void> initialize({bool startTutorialWhenAvailable = false}) async {
    // Once devam eden mac var mi diye bak; varsa dogrudan oraya git.
    final aktif = await _repository.activeMatchId();
    final macId = aktif.dataOrNull;

    if (macId != null) {
      AppLogger.info('Devam eden mac bulundu: $macId', tag: 'ESLESME');
      _bulunanMacId = macId;
      _asama = MatchmakingStage.found;
      safeNotify();
      return;
    }

    final sor = _kartKaybiSor;
    if (sor != null) {
      _kartKaybi = await sor();
      if (!_kartKaybi) _korunanlar.clear();
    }
    final antrenman = _antrenmanSor;
    if (antrenman != null) {
      final (acik, sure) = await antrenman();
      _antrenman = acik;
      _antrenmanOneri = sure;
    }
    final dereceliBot = _dereceliBotSor;
    if (dereceliBot != null) _dereceliBot = await dereceliBot();
    final ogretici = _ogreticiSor;
    if (ogretici != null) _ogretici = await ogretici();
    await loadDecks();
    if (startTutorialWhenAvailable && (_ogretici?.shouldOffer ?? false) && canSearch) {
      await startTutorial();
    }
  }

  Future<void> loadDecks() async {
    final liste = await run(
      () => _repository.fetchDecks(),
      loadingState: ViewState.loading,
    );

    if (liste == null) return;

    _desteler = liste;

    // Aktif desteyi sec, yoksa ilkini
    final aktif = liste.where((d) => d.isActive);
    await selectDeck(aktif.isNotEmpty ? aktif.first : liste.firstOrNull);
  }

  Future<void> selectDeck(DeckSummary? deste) async {
    _seciliDeste = deste;
    _korunanlar.clear();
    _desteKartlari = [];
    _dogrulama = null;
    safeNotify();

    if (deste == null) return;

    // Kadro gecerli mi + kartlari getir (koruma secimi icin)
    final kartlar = await run(
      () => _repository.fetchDeckCards(deste.id),
      showLoading: false,
    );
    if (kartlar != null) _desteKartlari = kartlar;

    final sonuc = await run(
      () => _repository.validateDeck(deste.id),
      showLoading: false,
    );
    // Sunucu kabul etse de aynı futbolcu iki kez olan kadroyla maça girilmez
    final tekrar = duplicatePlayerMessage(_desteKartlari);
    _dogrulama = tekrar != null && sonuc != null ? DeckValidation(isValid: false, message: tekrar) : sonuc;

    safeNotify();
  }

  // ------------------------------------------------------------------
  // KART KORUMA
  // ------------------------------------------------------------------
  /// Kartin korumasini ac/kapat.
  ///
  /// KURAL: Maci kaybedersen korumaya ALMADIGIN kartlardan 3 tanesi
  /// rastgele secilip kalici olarak rakibe gecer. Koruma hakki her
  /// galibiyette 1 artar.
  void toggleProtection(String userCardId) {
    if (_korunanlar.contains(userCardId)) {
      _korunanlar.remove(userCardId);
    } else {
      if (!canProtectMore) return;
      _korunanlar.add(userCardId);
    }
    safeNotify();
  }

  bool isProtected(String userCardId) => _korunanlar.contains(userCardId);

  /// En degerli kartlari otomatik korumaya al (kolaylik butonu)
  void autoProtectBest() {
    _korunanlar.clear();

    final sirali = [..._desteKartlari]..sort((a, b) {
        if (a.tier.rank != b.tier.rank) {
          return b.tier.rank.compareTo(a.tier.rank);
        }
        return b.power.compareTo(a.power);
      });

    for (final kart in sirali.take(maxProtection)) {
      _korunanlar.add(kart.userCardId);
    }
    safeNotify();
  }

  // ------------------------------------------------------------------
  // MAC ARAMA
  // ------------------------------------------------------------------
  Future<void> startSearch() async {
    final deste = _seciliDeste;
    if (deste == null || _asama != MatchmakingStage.preparing) return;

    _iptalTekrari?.cancel();
    final arama = _aramaId = ApiClient.newIdempotencyKey();

    _asama = MatchmakingStage.searching;
    _consecutivePollFailures = 0;
    _searchWarning = null;
    _aramaBaslangici = DateTime.now();
    safeNotify();

    _olaylariDinle();

    final istek = _repository.findMatch(
      deckId: deste.id,
      protectedCardIds: _kartKaybi ? _korunanlar.toList() : const [],
      searchId: arama,
    );
    _aramaIstegi = istek;
    final cevap = await istek;
    final sonuc = cevap.dataOrNull;

    if (sonuc != null && sonuc.shouldEnterMatch) {
      _macBulundu(sonuc.matchId!);
      return;
    }
    // Bu arada iptal edilmiş ya da yeni arama başlamış olabilir
    if (_aramaId != arama || _asama != MatchmakingStage.searching) return;

    if (sonuc == null) {
      // Hata olustu (ornek: kadro gecersiz) -> hazirliga geri don
      _aramayiBitir();
      setError(cevap.errorOrNull!);
      // Ağ hatasında istek sunucuya ulaşmış olabilir: kuyrukta kalınmasın
      if (cevap.errorOrNull!.type != AppErrorType.gameRule) _iptaliDogrula(arama);
      return;
    }

    // Kuyruga alindik: yoklamayi baslat
    if (!_cikiliyor) _yoklamayiBaslat();
  }

  /// 041: bota karşı antrenman (ödülsüz, puansız). Kuyruğa girilmez;
  /// sunucu maçı hemen kurar.
  Future<void> startTraining() async {
    final deste = _seciliDeste;
    if (deste == null || !_antrenman || !canSearch) return;

    final sonuc = await run(
      () => _repository.startTraining(deckId: deste.id),
      showLoading: false,
    );
    if (sonuc != null && sonuc.shouldEnterMatch) {
      _macBulundu(sonuc.matchId!);
    }
  }

  /// 042: öğreticinin sıradaki adımı (bota karşı kısa maç, ödülsüz;
  /// 3. adım bitince Gümüş sandık). Kuyruğa girilmez.
  Future<void> startTutorial() async {
    final deste = _seciliDeste;
    if (deste == null || !(_ogretici?.shouldOffer ?? false) || !canSearch) return;

    _startingTutorial = true;
    safeNotify();
    try {
      final sonuc = await run(
        () => _repository.startTutorial(deckId: deste.id),
        showLoading: false,
      );
      if (sonuc != null && sonuc.shouldEnterMatch) {
        _macBulundu(sonuc.matchId!);
      }
    } finally {
      _startingTutorial = false;
      safeNotify();
    }
  }

  bool _cikiliyor = false;

  /// Yoldaki arama isteği iptalden SONRA işlenirse oyuncuyu yeniden kuyruğa
  /// sokar ve haberi olmadan maç kurulabilir: önce onun cevabı beklenir.
  /// Olağan dışı yavaş ağda en çok 5 saniye bekletilir.
  Future<void> _aramayiSustur() async {
    _yoklamaZamanlayici?.cancel();
    try {
      await _aramaIstegi?.timeout(const Duration(seconds: 5));
    } catch (_) {}
    _yoklamaZamanlayici?.cancel();
  }

  Future<void> _tekSefer(Future<void> Function() is_) async {
    if (_cikiliyor || _asama != MatchmakingStage.searching) return;
    _cikiliyor = true;
    try {
      await _aramayiSustur();
      if (_bulunanMacId == null) await is_();
    } finally {
      _cikiliyor = false;
    }
  }

  /// Oyuncu aramayı bırakıp antrenmanı seçti. Tek istek: sunucu aynı işlemde
  /// kuyruktan çıkarır ve maçı kurar. O anda canlı rakip bulunduysa sunucu
  /// O maçı döner; canlı rakip botla değiştirilmez.
  Future<void> switchToTraining() => _tekSefer(() async {
    final deste = _seciliDeste;
    if (deste == null || !_antrenman) return;
    final sonuc = await run(() => _repository.startTraining(deckId: deste.id), showLoading: false);
    if (sonuc != null && sonuc.shouldEnterMatch) {
      _macBulundu(sonuc.matchId!);
    } else if (_asama == MatchmakingStage.searching) {
      _yoklamayiBaslat(); // antrenman kurulamadı: arama sürer
    }
  });

  Future<void> cancelSearch() => _tekSefer(_iptal);

  Future<void> _iptal() async {
    final arama = _aramaId;
    final sonuc = await run(
      () => _repository.cancelMatchmaking(searchId: arama),
      showLoading: false,
    );
    if (_bulunanMacId != null) return; // WebSocket daha önce haber verdi

    // Iptal ederken bu arada eslesmis olabiliriz
    if (sonuc != null && sonuc.shouldEnterMatch) {
      _macBulundu(sonuc.matchId!);
      return;
    }

    _aramayiBitir();
    if (sonuc == null && arama != null) _iptaliDogrula(arama);
  }

  void _aramayiBitir() {
    _durdur();
    _aramaId = null;
    _asama = MatchmakingStage.preparing;
    _aramaBaslangici = null;
    safeNotify();
  }

  /// Sunucu iptali doğrulamadı: oyuncu hâlâ kuyrukta olabilir ve maç
  /// kurulabilir. Kuyruk kaydı 20 sn'de bayatlar; o süre boyunca iptal
  /// yeniden gönderilir, bu arada maç kurulduysa oyuncu maça götürülür.
  void _iptaliDogrula(String arama, [int kalan = 4]) {
    if (_kapandi || kalan == 0) return;
    _olaylariDinle();
    _iptalTekrari?.cancel();
    _iptalTekrari = Timer(const Duration(seconds: 5), () async {
      final sonuc = (await _repository.cancelMatchmaking(searchId: arama)).dataOrNull;
      if (_kapandi || _aramaId != null || _bulunanMacId != null) return;
      if (sonuc == null) return _iptaliDogrula(arama, kalan - 1);
      _durdur();
      if (sonuc.shouldEnterMatch) _macBulundu(sonuc.matchId!);
    });
  }

  /// Uygulama arka plana geçti: oyuncu başında değilken dereceli maç
  /// kurulmasın. Cevabı beklenen ilk istek varken de hemen iptal gönderilir;
  /// sunucu iptal edilmiş arama kimliğini kuyruğa yeniden almaz. O sırada maç
  /// kurulduysa oyuncu dönünce maça girer.
  Future<void> onHidden() async {
    if (_asama != MatchmakingStage.searching) return;
    if (_cikiliyor) {
      // İptal yoldaki cevabı bekliyor; arka planda o bekleyiş uyuyabilir
      unawaited(_repository.cancelMatchmaking(searchId: _aramaId));
      return;
    }
    _cikiliyor = true;
    _yoklamaZamanlayici?.cancel();
    try {
      await _iptal();
    } finally {
      _cikiliyor = false;
    }
  }

  /// Uygulama öne geldi: zamanlayıcılar durmuş, bildirim kaçmış olabilir
  void onResumed() => _yokla();

  // ------------------------------------------------------------------
  // KANAL 1: WEBSOCKET
  // ------------------------------------------------------------------
  void _olaylariDinle() {
    _olayAboneligi?.cancel();
    _olayAboneligi = _socket.events.listen((olay) {
      if (olay.isMatchFound) {
        AppLogger.info('Eslesme bildirimi geldi: ${olay.matchId}',
            tag: 'ESLESME');
        _macBulundu(olay.matchId!);
      }
    });
  }

  // ------------------------------------------------------------------
  // KANAL 2: YOKLAMA
  // ------------------------------------------------------------------
  void _yoklamayiBaslat() {
    _yoklamaZamanlayici?.cancel();
    _yoklamaZamanlayici = Timer.periodic(
      GameRules.matchmakingPollInterval,
      (_) => _yokla(),
    );
  }

  Future<void> _yokla() async {
    final arama = _aramaId;
    if (_asama != MatchmakingStage.searching || arama == null || _yoklanan == arama || _cikiliyor) return;
    final deste = _seciliDeste;
    if (deste == null) return;

    _yoklanan = arama;
    try {
      final istek = _repository.findMatch(
        deckId: deste.id,
        protectedCardIds: _kartKaybi ? _korunanlar.toList() : const [],
        searchId: arama,
      );
      _aramaIstegi = istek;
      final sonuc = await istek;

      final veri = sonuc.dataOrNull;
      if (veri != null && veri.shouldEnterMatch) {
        _macBulundu(veri.matchId!);
        return;
      }
      // HTTP yanıtı iptalden ya da yeni aramadan sonra da gelebilir
      if (_aramaId != arama || _asama != MatchmakingStage.searching) return;
      if (veri != null) {
        _consecutivePollFailures = 0;
        _searchWarning = null;
      } else {
        _consecutivePollFailures++;
        AppLogger.warning(
          'Eslestirme kontrolu basarisiz ($_consecutivePollFailures)',
          tag: 'ESLESME',
        );
        if (_consecutivePollFailures >= 2) {
          _searchWarning =
              'Sunucuya bağlantı kontrol ediliyor. Rakip arama otomatik sürüyor.'.tr;
        }
        // İstek başarısızsa kaçırılmış WebSocket bildirimini telafi et.
        // Kuyruk burada asla silinmez ya da yeniden kurulmaz.
        final active = await _repository.activeMatchId();
        if (_aramaId != arama) return;
        if (_asama == MatchmakingStage.searching &&
            active.dataOrNull != null) {
          _macBulundu(active.dataOrNull!);
          return;
        }
      }
      safeNotify();
    } finally {
      if (_yoklanan == arama) _yoklanan = null;
    }
  }

  void _macBulundu(String macId) {
    // İki kanaldan birden ya da maça girildikten sonra yeniden gelebilir
    if (_kapandi || _bulunanMacId != null || macId == _girilenMac) return;

    _bulunanMacId = macId;
    _asama = MatchmakingStage.found;
    _aramaId = null;
    _iptalTekrari?.cancel();
    _durdur();
    safeNotify();
  }

  void _durdur() {
    _yoklamaZamanlayici?.cancel();
    _yoklamaZamanlayici = null;
    _olayAboneligi?.cancel();
    _olayAboneligi = null;
  }

  /// Oyun ekranina gecildikten sonra cagrilir
  void consumeFoundMatch() {
    _girilenMac = _bulunanMacId;
    _bulunanMacId = null;
    _asama = MatchmakingStage.preparing;
    _aramaBaslangici = null;
  }

  @override
  void dispose() {
    _kapandi = true;
    _iptalTekrari?.cancel();
    // Ekran arama sürerken kapandı: oyuncu kuyrukta unutulmasın
    if (_asama == MatchmakingStage.searching) {
      unawaited(_repository.cancelMatchmaking(searchId: _aramaId));
    }
    _durdur();
    super.dispose();
  }
}
