import '../../core/config/client_platform.dart';
import '../../core/l10n/app_language.dart';
import '../daily/domain/daily_texts.dart';

export '../../core/config/client_platform.dart' show clientPlatform;

/// 060 — Monetizasyon alan modelleri (sunucu sözleşmesiyle birebir).
///
/// Ödülü İSTEMCİ VERMEZ: reklam bitince durum yalnız "doğrulanıyor" olur;
/// ödül sunucudaki imzalı AdMob geri çağrısıyla verilir.

/// Uygulama sürümü. Kaynağı pubspec `version` satırıdır: yayın derlemeleri
/// oradan okuyup `--dart-define=APP_VERSION=` ile verir, tanımsız derlemede
/// (hata ayıklama) aşağıdaki değer kullanılır. test/app_version_test.dart
/// ikisi ayrılırsa CI'ı durdurur.
const String kAppVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.1.0');

/// Only explicitly built for the exact isolated staging endpoint.
const bool kStagingMonetizationTest = bool.fromEnvironment('STAGING_MONETIZATION_TEST') &&
    String.fromEnvironment('API_BASE_URL') == 'https://futbol-card-staging-api-lzq3.onrender.com';

String get purchasePlatform => kStagingMonetizationTest ? 'test' : clientPlatform;


/// Ödüllü reklam yerleri
enum AdPlacement {
  dailyReward('daily_reward'),
  chestSpeedup('chest_speedup'),
  postMatch('post_match'),
  // 093
  postMatchCoins('post_match_coins'),
  postMatchGems('post_match_gems'),
  energyRefill('energy_refill'),
  // 127
  dailyChest('daily_chest');

  final String code;
  const AdPlacement(this.code);
}

int _i(Object? v, [int d = 0]) => v is num ? v.toInt() : int.tryParse('$v') ?? d;

/// Ödül: {"type": "style_points", "amount": 10} | {"type": "chest_minutes", "amount": 10}
/// (065: altın ödülü kaldırıldı; stil puanı yalnız kozmetikte harcanır)
class AdReward {
  final String type;
  final int amount;

  /// Ödül sandıksa türü ('bronze', 'silver')
  final String chestType;
  const AdReward({required this.type, required this.amount, this.chestType = ''});

  factory AdReward.fromJson(Object? j) {
    final m = j is Map ? j : const {};
    return AdReward(type: m['type']?.toString() ?? '', amount: _i(m['amount']), chestType: m['chest_type']?.toString() ?? '');
  }

  bool get isCoins => type == 'coins';
  bool get isChestMinutes => type == 'chest_minutes';

  bool get isGems => type == 'gems';
  bool get isMatchEnergy => type == 'match_energy';
  bool get isChest => type == 'chest';
  bool get isStylePoints => type == 'style_points';

  /// "10 stil puanı", "Sandık süresi −10 dk"
  String get label {
    if (isStylePoints) return '{n} stil puanı'.trArgs({'n': amount});
    if (isGems) return '{n} elmas'.trArgs({'n': amount});
    if (isMatchEnergy) return '{n} enerji'.trArgs({'n': amount});
    if (isCoins) return '{n} altın'.trArgs({'n': amount});
    if (isChestMinutes) return 'Sandık süresi −{n} dk'.trArgs({'n': amount});
    if (isChest) return '{ad} sandık'.trArgs({'ad': DailyPanelTexts.sandikAdi(chestType)});
    return '$amount';
  }
}

/// Bir yerleşimin şu anki uygunluğu (sunucu hesaplar)
class AdEligibility {
  final String placement;
  final bool eligible;
  final String? reason;
  final AdReward reward;
  final int remainingToday;
  final int placementLimit;
  final int usedToday;
  final int globalLimit;

  const AdEligibility({
    required this.placement,
    required this.eligible,
    this.reason,
    this.reward = const AdReward(type: '', amount: 0),
    this.remainingToday = 0,
    this.placementLimit = 0,
    this.usedToday = 0,
    this.globalLimit = 0,
  });

  factory AdEligibility.fromJson(Map<String, dynamic> j) => AdEligibility(
    placement: j['placement']?.toString() ?? '',
    eligible: j['eligible'] == true,
    reason: j['reason']?.toString(),
    reward: AdReward.fromJson(j['reward']),
    remainingToday: _i(j['remaining_today']),
    placementLimit: _i(j['placement_limit']),
    usedToday: _i(j['used_today']),
    globalLimit: _i(j['global_limit']),
  );

  /// Özellik bu oyuncuya hiç açık değil (düğme hiç gösterilmez)
  bool get featureOff => const {
    'config_unavailable',
    'monetization_disabled',
    'feature_disabled',
    'platform_not_supported',
    'app_version_too_old',
    'not_in_rollout',
    'unknown_placement',
    'account_not_eligible',
  }.contains(reason);

  /// Oyuncuya kısa açıklama (düğme pasifken)
  String get reasonText => switch (reason) {
    null => '',
    'in_match' => 'Maç sürerken reklam yok.'.tr,
    'first_session' => 'İlk gün reklam gösterilmez.'.tr,
    'daily_limit' => 'Bugünkü reklam hakkın doldu.'.tr,
    'placement_limit' => 'Bugünkü hakkını kullandın.'.tr,
    'chest_not_eligible' => 'Bu sandık hızlandırılamaz.'.tr,
    'match_not_eligible' => 'Bu maç için teklif yok.'.tr,
    'energy_not_empty' => 'Enerjin varken gerek yok.'.tr,
    _ => 'Şu an kullanılamıyor.'.tr,
  };
}

/// Ekran özeti (her yerleşim + kullanılmamış sandık kredileri)
class AdStatus {
  final Map<String, AdEligibility> placements;
  final List<String> creditSessionIds;
  final DateTime? resetsAt;
  const AdStatus({this.placements = const {}, this.creditSessionIds = const [], this.resetsAt});

  AdEligibility? of(AdPlacement p) => placements[p.code];

  factory AdStatus.fromJson(Map<String, dynamic> j) {
    final p = j['placements'] is Map ? Map<String, dynamic>.from(j['placements'] as Map) : const <String, dynamic>{};
    return AdStatus(
      placements: {
        for (final e in p.entries)
          if (e.value is Map) e.key: AdEligibility.fromJson(Map<String, dynamic>.from(e.value as Map)),
      },
      creditSessionIds: [
        for (final c in j['credits'] as List? ?? const [])
          if (c is Map) c['session_id'].toString(),
      ],
      resetsAt: DateTime.tryParse('${j['resets_at']}')?.toLocal(),
    );
  }
}

/// Sunucunun açtığı reklam oturumu (süreli hak rezervasyonu)
class AdSession {
  final String sessionId;
  final String ssvUserId;
  final String customData;
  final AdReward reward;

  /// Oyuncunun açık rızası yoksa false: kişiselleştirilmemiş reklam istenir
  final bool personalizedAds;
  const AdSession({
    required this.sessionId,
    required this.ssvUserId,
    required this.customData,
    required this.reward,
    this.personalizedAds = false,
  });

  factory AdSession.fromJson(Map<String, dynamic> j) => AdSession(
    sessionId: j['session_id'].toString(),
    ssvUserId: j['ssv_user_id'].toString(),
    customData: j['custom_data'].toString(),
    reward: AdReward.fromJson(j['reward']),
    personalizedAds: j['personalized_ads'] == true,
  );
}

/// Oturum durumu: reserved | verifying | granted | credit | rejected | cancelled
class AdSessionState {
  final String status;
  final String? rejectReason;
  final int? coinsAfter;
  final int? gemsAfter;
  final int? stylePointsAfter;

  /// "shown" olayının cevabı: false ise reklam AÇILMAZ (maç başlamış olabilir)
  final bool canShow;
  final String? blockReason;
  const AdSessionState({
    required this.status,
    this.rejectReason,
    this.coinsAfter,
    this.gemsAfter,
    this.stylePointsAfter,
    this.canShow = true,
    this.blockReason,
  });

  factory AdSessionState.fromJson(Map<String, dynamic> j) => AdSessionState(
    status: j['status']?.toString() ?? 'reserved',
    rejectReason: j['reject_reason']?.toString(),
    coinsAfter: j['coins_after'] is num ? (j['coins_after'] as num).toInt() : null,
    gemsAfter: j['gems_after'] is num ? (j['gems_after'] as num).toInt() : null,
    stylePointsAfter: j['style_points_after'] is num ? (j['style_points_after'] as num).toInt() : null,
    canShow: j['can_show'] != false,
    blockReason: j['reason']?.toString(),
  );

  bool get isFinal => const {'granted', 'credit', 'rejected', 'cancelled'}.contains(status);
}

/// Reklam yaşam döngüsü (durum makinesi)
enum AdLifecycleState {
  idle,
  eligibilityChecking,
  loading,
  ready,
  showing,
  awaitingVerification,
  rewardGranted,
  cancelled,
  failed,
  disposed,
}
