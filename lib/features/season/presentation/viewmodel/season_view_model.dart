import 'package:shared_models/shared_models.dart';

import '../../../../core/audio/game_audio.dart';
import '../../../../core/auth/session_manager.dart';
import '../../../../core/base/base_view_model.dart';
import '../../../../core/base/view_state.dart';
import '../../../../core/error/app_exception.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/utils/result.dart';
import '../../../hub/arena_hub.dart';
import '../../domain/season_repository.dart';
import '../../../../core/l10n/app_language.dart';

/// SEZON YOLU (Ekonomi V2, FAZ 4). Ödül alma her eylemde bir idempotency
/// anahtarı taşır; ağ hatasında aynı eylem aynı anahtarla tekrar denenir,
/// kural reddinde (ör. kademe kilitli) anahtar bırakılır.
class SeasonViewModel extends BaseViewModel {
  final SeasonRepository _repository;
  final SessionManager? session;
  SeasonViewModel(this._repository, {this.session});

  SeasonOverview? _sezon;
  SeasonOverview? get overview => _sezon;

  MissionsOverview? _gorevler;
  MissionsOverview? get missions => _gorevler;

  /// İşlenen eylem: "free:3", "premium:1" ya da "all"
  String? _islenen;
  String? get busyAction => _islenen;
  bool isClaiming(int tier, String track) => _islenen == '$track:$tier' || _islenen == 'all';

  String? _hata;
  String? get actionError => _hata;

  String? _bilgi;
  String? get lastInfo => _bilgi;

  final Map<String, String> _anahtarlar = {};

  Future<void> load() async {
    final s = await run(() => _repository.fetchOverview(), loadingState: ViewState.loading);
    if (s != null) _sezon = s;
    _rozet();
    _gorevler = (await _repository.fetchMissions()).dataOrNull ?? _gorevler;
    safeNotify();
  }

  /// 106: alt menüdeki SEZON rozeti
  void _rozet() => ArenaHub.seasonBadge.value = _sezon?.enabled == true ? _sezon!.claimableCount : 0;

  Future<void> _tazele() async {
    _sezon = (await _repository.fetchOverview()).dataOrNull ?? _sezon;
    _rozet();
    _gorevler = (await _repository.fetchMissions()).dataOrNull ?? _gorevler;
  }

  bool canClaim(SeasonTier t, String track) {
    final s = _sezon;
    if (s == null || !s.isReached(t.tier)) return false;
    return track == 'free' ? !t.freeClaimed : s.premium && !t.premiumClaimed;
  }

  Future<bool> claim(SeasonTier t, String track) =>
      _eylem('$track:${t.tier}', 'claim:${t.tier}:$track', (k) => _repository.claim(t.tier, track, idempotencyKey: k),
          (sonuc) {
        GameAudio.sfx(Sfx.seasonClaim);
        _bilgi = '{tier}. kademe ödülü alındı: {p}.'.trArgs({'tier': t.tier, 'p': rewardLabel(track == 'free' ? t.free : t.premium)});
      });

  Future<bool> claimAll() {
    final s = _sezon;
    return _eylem('all', 'all:${s?.xp}:${s?.claimableCount}', (k) => _repository.claimAll(idempotencyKey: k), (sonuc) {
      final n = (sonuc['count'] as num?)?.toInt() ?? 0;
      if (n > 0) GameAudio.sfx(Sfx.seasonClaim);
      _bilgi = n == 0 ? 'Alınacak ödül yok.'.tr : '{n} ödül alındı.'.trArgs({'n': n});
    });
  }

  Future<bool> _eylem(String islem, String eylem, Future<Result<Map<String, dynamic>>> Function(String) is_,
      void Function(Map<String, dynamic>) ok) async {
    if (_islenen != null) return false;
    final anahtar = _anahtarlar.putIfAbsent(eylem, ApiClient.newIdempotencyKey);
    _islenen = islem;
    _hata = null;
    _bilgi = null;
    safeNotify();
    final s = await is_(anahtar);
    _islenen = null;
    final hata = s.errorOrNull;
    if (hata != null) {
      if (hata.type != AppErrorType.network) _anahtarlar.remove(eylem);
      _hata = seasonErrorMessage(hata.technicalDetail, hata.message);
      safeNotify();
      return false;
    }
    _anahtarlar.remove(eylem);
    final result = s.dataOrNull ?? const <String, dynamic>{};
    final u = session?.user;
    final gems = (result['wallet_gems'] as num?)?.toInt();
    final paid = (result['wallet_paid_gems'] as num?)?.toInt();
    if (u != null && (gems != null || paid != null)) {
      await session!.updateUser(u.copyWith(gems: gems ?? u.gems, paidGems: paid ?? u.paidGems));
    }
    ok(result);
    await _tazele();
    safeNotify();
    return true;
  }
}

/// "93 altın", "Gümüş sandık", "Altın joker parça ×3"
String rewardLabel(SeasonReward r) {
  final base = _baseRewardLabel(r);
  final bonus = '{n} stil puanı'.trArgs({'n': r.bonusStylePoints});
  return [
    base,
    if (r.bonusAvatar != null) r.bonusAvatarName ?? r.bonusAvatar!,
    if (r.bonusStylePoints > 0) bonus,
  ].join(' + ');
}

String _baseRewardLabel(SeasonReward r) {
  if (r.isCoins) return '{amount} altın'.trArgs({'amount': r.amount});
  // 063: güçsüz premium yol
  // 083: premium yol elmasi normal elmas (sandikta da harcanir)
  if (r.isPaidGems) return '{amount} elmas'.trArgs({'amount': r.amount});
  if (r.isStylePoints) return '{n} stil puanı'.trArgs({'n': r.amount});
  if (r.isChest) {
    final ad = switch (r.chestType) {
      'bronze' => 'Bronz'.tr,
      'silver' => 'Gümüş'.tr,
      'gold' => 'Altın'.tr,
      'legend' => 'Efsane'.tr,
      _ => r.chestType ?? '',
    };
    return '{ad} sandık'.trArgs({'ad': ad});
  }
  final ad = r.name ?? r.slug ?? 'Item';
  return r.qty > 1 ? '$ad ×${r.qty}' : ad;
}
