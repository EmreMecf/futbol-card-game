import 'dart:async';

import '../../core/auth/session_manager.dart';
import '../../core/base/base_view_model.dart';
import '../../core/base/view_state.dart';
import '../../core/error/app_exception.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/result.dart';
import '../hub/arena_hub.dart';
import 'social_api.dart';
import '../../core/l10n/app_language.dart';

/// Sosyal hata kodları → Türkçe
String socialErrorText(AppException e) => switch (e.technicalDetail) {
  'friend_self' => 'Kendine arkadaşlık isteği gönderemezsin.'.tr,
  'player_not_found' => 'Oyuncu bulunamadı.'.tr,
  'friend_limit' => 'En fazla 100 arkadaşın olabilir.'.tr,
  'friend_limit_other' => 'Bu oyuncunun arkadaş listesi dolu.'.tr,
  'friend_request_limit' => 'Bekleyen çok fazla isteğin var. Önce bazılarını geri çek.'.tr,
  'friend_request_not_found' => 'Bu istek artık geçerli değil.'.tr,
  'match_not_found' => 'Maç bulunamadı.'.tr,
  'match_not_finished' => 'Rakibin kadrosu maç bitince görünür.'.tr,
  'not_enough_gems' => 'Yeterli elmas yok.'.tr,
  'paid_gems_cosmetic_only' => 'Satın alınan elmas yalnız kozmetikte kullanılır.'.tr,
  'daily_limit' => 'Günlük elmas işlem sınırına ulaştın.'.tr,
  'offer_not_found' => 'Teklif bulunamadı.'.tr,
  'idempotency_in_progress' => 'İstek hâlâ işleniyor, birazdan tekrar dene.'.tr,
  // 088: oyuncu güvenliği
  'player_blocked' => 'Bu oyuncuyla etkileşim kapalı (engellendi).'.tr,
  'block_self' => 'Kendini engelleyemezsin.'.tr,
  'block_limit' => 'En fazla 1000 oyuncu engellenebilir.'.tr,
  'report_self' => 'Kendini bildiremezsin.'.tr,
  'report_limit' => 'Bugün çok fazla bildirim gönderdin. Yarın tekrar dene.'.tr,
  'invalid_reason' => 'Bir bildirim nedeni seç.'.tr,
  _ => e.message,
};

/// ARKADAŞLAR ekranı: liste, gelen/giden istekler, oyuncu arama
class FriendsViewModel extends BaseViewModel {
  final SocialApi _api;
  FriendsViewModel(this._api);

  FriendLists _listeler = const FriendLists();
  FriendLists get lists => _listeler;
  bool _yuklendi = false;
  bool get loaded => _yuklendi;

  String _arama = '';
  String get query => _arama;
  List<PlayerSummary> _sonuclar = const [];
  List<PlayerSummary> get results => _sonuclar;
  bool _araniyor = false;
  bool get searching => _araniyor;

  final Set<String> _islenen = {};
  bool isWorking(String id) => _islenen.contains(id);

  String? _hata;
  String? get actionError => _hata;
  String? _bilgi;
  String? get info => _bilgi;

  Timer? _gecikme;
  int _aramaNo = 0;

  Future<void> load() async {
    final l = await run(() => Result.guard(_api.friends), loadingState: ViewState.loading);
    if (l != null) {
      _listeler = l;
      ArenaHub.socialBadge.value = l.incoming.length;
      _yuklendi = true;
    }
    safeNotify();
  }

  Future<void> refresh() async {
    final l = (await Result.guard(_api.friends)).dataOrNull;
    if (l != null) {
      _listeler = l;
      ArenaHub.socialBadge.value = l.incoming.length;
    }
    safeNotify();
  }

  /// Yazarken arar (300 ms bekleyip son yazılanı); 2 harften kısa boş
  void setQuery(String q) {
    _arama = q.trim();
    _gecikme?.cancel();
    if (_arama.length < 2) {
      _sonuclar = const [];
      _araniyor = false;
      safeNotify();
      return;
    }
    _araniyor = true;
    safeNotify();
    _gecikme = Timer(const Duration(milliseconds: 300), search);
  }

  Future<void> search() async {
    final no = ++_aramaNo;
    final q = _arama;
    if (q.length < 2) return;
    final s = await Result.guard(() => _api.search(q));
    if (no != _aramaNo) return; // daha yeni bir arama var
    _araniyor = false;
    _sonuclar = s.dataOrNull ?? const [];
    final h = s.errorOrNull;
    _hata = h == null ? null : socialErrorText(h);
    safeNotify();
  }

  Future<void> _eylem(String id, Future<String> Function() is_, String basari) async {
    if (_islenen.contains(id)) return;
    _islenen.add(id);
    _hata = null;
    _bilgi = null;
    safeNotify();
    final s = await Result.guard(is_);
    _islenen.remove(id);
    final h = s.errorOrNull;
    if (h != null) {
      _hata = socialErrorText(h);
    } else {
      final durum = FriendStatus.parse(s.dataOrNull);
      _sonuclar = [for (final p in _sonuclar) p.id == id ? p.withStatus(durum) : p];
      _bilgi = durum == FriendStatus.friends ? 'Artık arkadaşsınız!'.tr : basari;
      await refresh();
    }
    safeNotify();
  }

  Future<void> sendRequest(PlayerSummary p) => _eylem(p.id, () => _api.request(p.id), 'İstek gönderildi: {username}'.trArgs({'username': p.username}));
  Future<void> accept(PlayerSummary p) => _eylem(p.id, () => _api.accept(p.id), 'Artık arkadaşsınız!'.tr);
  Future<void> decline(PlayerSummary p) => _eylem(p.id, () => _api.decline(p.id), 'İstek reddedildi.'.tr);
  Future<void> remove(PlayerSummary p) => _eylem(p.id, () => _api.remove(p.id), '{username} listeden çıkarıldı.'.trArgs({'username': p.username}));

  @override
  void dispose() {
    _gecikme?.cancel();
    super.dispose();
  }
}

/// Başka bir oyuncunun açık profili
class PlayerProfileViewModel extends BaseViewModel {
  final SocialApi _api;
  final String playerId;
  final SessionManager? _session;
  PlayerProfileViewModel(this._api, this.playerId, {SessionManager? session})
    // ignore: prefer_initializing_formals
    : _session = session;

  PublicProfile? _profil;
  PublicProfile? get profile => _profil;

  bool get isSelf => _session?.user?.id == playerId || _profil?.friendStatus == FriendStatus.self;

  bool _calisiyor = false;
  bool get acting => _calisiyor;
  String? _hata;
  String? get actionError => _hata;

  Future<void> load() async {
    final p = await run(() => Result.guard(() => _api.profile(playerId)), loadingState: ViewState.loading);
    if (p != null) _profil = p;
    safeNotify();
  }

  Future<void> _eylem(Future<String> Function() is_) async {
    final p = _profil;
    if (p == null || _calisiyor) return;
    _calisiyor = true;
    _hata = null;
    safeNotify();
    final s = await Result.guard(is_);
    _calisiyor = false;
    final h = s.errorOrNull;
    if (h != null) {
      _hata = socialErrorText(h);
    } else {
      _profil = p.withStatus(FriendStatus.parse(s.dataOrNull));
    }
    safeNotify();
  }

  Future<void> addFriend() => _eylem(() => _api.request(playerId));
  Future<void> accept() => _eylem(() => _api.accept(playerId));
  Future<void> decline() => _eylem(() => _api.decline(playerId));
  Future<void> removeFriend() => _eylem(() => _api.remove(playerId));

  /// 088: bildirim gönderildi bilgisi (ekranda teşekkür)
  String? _bilgi;
  String? get info => _bilgi;

  /// 088: engelle (arkadaşlık sunucuda silinir) / engeli kaldır
  Future<bool> setBlocked(bool engelle) async {
    final p = _profil;
    if (p == null || _calisiyor) return false;
    _calisiyor = true;
    _hata = null;
    _bilgi = null;
    safeNotify();
    final s = await Result.guard(() => engelle ? _api.block(playerId) : _api.unblock(playerId));
    _calisiyor = false;
    final h = s.errorOrNull;
    if (h != null) {
      _hata = socialErrorText(h);
    } else {
      _profil = p.withStatus(engelle ? FriendStatus.none : p.friendStatus, blocked: engelle);
      _bilgi = engelle ? '{name} engellendi.'.trArgs({'name': p.username}) : 'Engel kaldırıldı.'.tr;
    }
    safeNotify();
    return h == null;
  }

  /// 088: bildir; [reason]: offensive_username | harassment | cheating | other
  Future<bool> report(String reason, {String? details, String? matchId}) async {
    if (_profil == null || _calisiyor) return false;
    _calisiyor = true;
    _hata = null;
    _bilgi = null;
    safeNotify();
    final metin = details?.trim();
    final s = await Result.guard(
      () => _api.report(playerId, reason, details: (metin == null || metin.isEmpty) ? null : metin, matchId: matchId),
    );
    _calisiyor = false;
    final h = s.errorOrNull;
    if (h != null) {
      _hata = socialErrorText(h);
    } else {
      _bilgi = 'Bildirimin alındı. Ekibimiz 24 saat içinde inceleyecek.'.tr;
    }
    safeNotify();
    return h == null;
  }
}

/// 088: Ayarlar → Engellenen oyuncular
class BlockedPlayersViewModel extends BaseViewModel {
  final SocialApi _api;
  BlockedPlayersViewModel(this._api);

  List<BlockedPlayer> _liste = const [];
  List<BlockedPlayer> get players => _liste;
  String? _islenen;
  String? get busyId => _islenen;
  String? _hata;
  String? get actionError => _hata;

  Future<void> load() async {
    final l = await run(() => Result.guard(_api.blocks), loadingState: ViewState.loading);
    if (l != null) _liste = l;
    safeNotify();
  }

  Future<void> unblock(BlockedPlayer p) async {
    if (_islenen != null) return;
    _islenen = p.id;
    _hata = null;
    safeNotify();
    final s = await Result.guard(() => _api.unblock(p.id));
    _islenen = null;
    final h = s.errorOrNull;
    if (h != null) {
      _hata = socialErrorText(h);
    } else {
      _liste = [for (final x in _liste) if (x.id != p.id) x];
    }
    safeNotify();
  }
}

/// Bitmiş maçta rakibin kadrosu
class OpponentSquadViewModel extends BaseViewModel {
  final SocialApi _api;
  final String matchId;
  OpponentSquadViewModel(this._api, this.matchId);

  OpponentSquad? _kadro;
  OpponentSquad? get squad => _kadro;
  String? get errorText => error == null ? null : socialErrorText(error!);

  Future<void> load() async {
    final k = await run(() => Result.guard(() => _api.opponentSquad(matchId)), loadingState: ViewState.loading);
    if (k != null) _kadro = k;
    safeNotify();
  }
}

/// Mağazadaki elmas bölümü: elmasla altın
class GemStoreViewModel extends BaseViewModel {
  final SocialApi _api;
  final SessionManager? _session;
  GemStoreViewModel(this._api, {SessionManager? session})
    // ignore: prefer_initializing_formals
    : _session = session;

  GemStatus? _durum;
  GemStatus? get status => _durum;

  /// Bakiye oturumdan okunur: elmas başka bölümde harcanmış ya da alınmış olabilir
  int get gems => _session?.user?.gems ?? _durum?.gems ?? 0;
  int? get _paid => _session?.user?.paidGems ?? _durum?.paidGems;

  String? _islenen;
  String? get busyOffer => _islenen;
  String? _hata;
  String? get actionError => _hata;
  String? _bilgi;
  String? get info => _bilgi;

  final Map<String, String> _anahtarlar = {};

  Future<void> load() async {
    final d = await run(() => Result.guard(_api.gems), showLoading: false);
    if (d != null) {
      _durum = d;
      await _oturum(gems: d.gems, paid: d.paidGems);
    }
    safeNotify();
  }

  /// 084: satın alınan elmas da takasta harcanır (önce oyun elması)
  int get spendableGems {
    final toplam = gems + (_paid ?? 0);
    return (toplam - (_durum?.cosmeticOnlyGems ?? 0)).clamp(0, toplam < 0 ? 0 : toplam);
  }

  bool canBuy(GemOffer o) => spendableGems >= o.gems;

  Future<bool> buy(GemOffer o) async {
    if (_islenen != null) return false;
    if (!canBuy(o)) {
      _hata = gems >= o.gems
          ? 'Satın alınan elmas yalnız kozmetikte kullanılır ({gems} kullanılabilir).'.trArgs({'gems': spendableGems})
          : 'Yeterli elmas yok ({gems} gerekli).'.trArgs({'gems': o.gems});
      safeNotify();
      return false;
    }
    _islenen = o.slug;
    _hata = null;
    _bilgi = null;
    safeNotify();
    final eylem = 'ex:${o.slug}:$gems';
    final anahtar = _anahtarlar.putIfAbsent(eylem, ApiClient.newIdempotencyKey);
    final s = await Result.guard(() => _api.exchange(o.slug, key: anahtar));
    _islenen = null;
    final h = s.errorOrNull;
    if (h != null) {
      if (h.type != AppErrorType.network) _anahtarlar.remove(eylem);
      _hata = socialErrorText(h);
      safeNotify();
      return false;
    }
    _anahtarlar.remove(eylem);
    final r = s.dataOrNull!;
    final yeniElmas = (r['gems_after'] as num?)?.toInt();
    final yeniAltin = (r['coins_after'] as num?)?.toInt();
    // 084: sunucu önce oyun elmasını harcar, eksik kalanı satın alınandan
    final oyunOnce = gems;
    final ucretliOnce = _paid;
    final yeniUcretli = (yeniElmas == null || ucretliOnce == null)
        ? null
        : (ucretliOnce - (o.gems - oyunOnce).clamp(0, o.gems)).clamp(0, ucretliOnce);
    if (_durum != null && yeniElmas != null) {
      _durum = GemStatus(
        gems: yeniElmas,
        paidGems: yeniUcretli ?? _durum!.paidGems,
        unifiedWallet: _durum!.unifiedWallet,
        cosmeticOnlyGems: _durum!.cosmeticOnlyGems,
        exchange: _durum!.exchange,
        openCosts: _durum!.openCosts,
        openSecondsPerGem: _durum!.openSecondsPerGem,
      );
    }
    await _oturum(gems: yeniElmas, coins: yeniAltin, paid: yeniUcretli);
    _bilgi = '+{coins} altın hesabına eklendi.'.trArgs({'coins': o.coins});
    safeNotify();
    return true;
  }

  Future<void> _oturum({int? gems, int? coins, int? paid}) async {
    final u = _session?.user;
    if (u == null) return;
    if ((gems == null || gems == u.gems) && (coins == null || coins == u.coins) && (paid == null || paid == u.paidGems)) return;
    await _session!.updateUser(u.copyWith(gems: gems ?? u.gems, coins: coins ?? u.coins, paidGems: paid ?? u.paidGems));
  }
}
