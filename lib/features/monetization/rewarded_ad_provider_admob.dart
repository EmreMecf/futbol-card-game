import 'dart:async';
import 'dart:io';

import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'forced_ad_provider.dart';
import 'rewarded_ad_provider.dart';
import 'monetization_models.dart';

/// Mobil: AdMob ödüllü reklam (`google_mobile_ads`).
RewardedAdProvider createRewardedAdProvider() =>
    (Platform.isAndroid || Platform.isIOS) ? AdMobRewardedProvider() : const NoAdProvider();

/// 093: geçiş reklamı
ForcedAdProvider createForcedAdProvider() =>
    (Platform.isAndroid || Platform.isIOS) ? AdMobForcedProvider() : const NoForcedAdProvider();

bool _sdkHazir = false;

/// Kritik akıştan ayrı, yalnız ilk reklam gerektiğinde başlatılır
Future<void> _sdkBaslat() async {
  if (_sdkHazir) return;
  await MobileAds.instance.initialize();
  _sdkHazir = true;
}

/// UMP: rıza alınamadıysa reklam İSTENMEZ (AEA/UK'de form gösterir)
Future<bool> _rizaAl() async {
  final bitti = Completer<void>();
  ConsentInformation.instance.requestConsentInfoUpdate(
    ConsentRequestParameters(),
    () async {
      await ConsentForm.loadAndShowConsentFormIfRequired((_) {
        if (!bitti.isCompleted) bitti.complete();
      });
    },
    (_) {
      if (!bitti.isCompleted) bitti.complete();
    },
  );
  await bitti.future.timeout(const Duration(seconds: 20), onTimeout: () {});
  return ConsentInformation.instance.canRequestAds();
}

/// Reklam birimi kimlikleri. Varsayılan GOOGLE'IN RESMİ TEST kimlikleridir.
/// Gerçek kimlik yalnız yayın derlemesinde verilir:
///   --dart-define=ADMOB_REWARDED_ANDROID=ca-app-pub-xxx/yyy
///   --dart-define=ADMOB_REWARDED_IOS=ca-app-pub-xxx/yyy
/// Koda gerçek kimlik yazılmaz (docs/monetization/ADMOB_SETUP.md).
abstract final class AdUnitIds {
  static const String _android = String.fromEnvironment(
    'ADMOB_REWARDED_ANDROID',
    defaultValue: 'ca-app-pub-3940256099942544/5224354917',
  );
  static const String _ios = String.fromEnvironment(
    'ADMOB_REWARDED_IOS',
    defaultValue: 'ca-app-pub-3940256099942544/1712485313',
  );
  static String get rewarded => kStagingMonetizationTest
      ? (Platform.isIOS ? 'ca-app-pub-3940256099942544/1712485313' : 'ca-app-pub-3940256099942544/5224354917')
      : (Platform.isIOS ? _ios : _android);

  static const _testGecisAndroid = 'ca-app-pub-3940256099942544/1033173712';
  static const _testGecisIos = 'ca-app-pub-3940256099942544/4411468910';
  static const String _gecisAndroid = String.fromEnvironment(
    'ADMOB_INTERSTITIAL_ANDROID',
    defaultValue: _testGecisAndroid,
  );
  static const String _gecisIos = String.fromEnvironment('ADMOB_INTERSTITIAL_IOS', defaultValue: _testGecisIos);

  /// Yayın derlemesi BOŞ verirse (birim henüz açılmadı) geçiş reklamı yoktur
  static String get interstitial => kStagingMonetizationTest
      ? (Platform.isIOS ? _testGecisIos : _testGecisAndroid)
      : (Platform.isIOS ? _gecisIos : _gecisAndroid);
}

class AdMobRewardedProvider implements RewardedAdProvider {
  RewardedAd? _reklam;

  @override
  int? lastLoadErrorCode;

  /// Her yükleme/bırakma yeni bir kuşak: geç gelen (zaman aşımına uğramış ya
  /// da bırakılmış) reklam gösterilmeden yok edilir, sızıntı olmaz
  int _kusak = 0;

  @override
  Future<bool> ensureConsent() => _rizaAl();

  @override
  Future<bool> canShowAds() => ConsentInformation.instance.canRequestAds();

  @override
  Future<bool> load({required String ssvUserId, required String customData, bool personalized = false}) async {
    await _sdkBaslat();
    discard();
    final kusak = _kusak;
    lastLoadErrorCode = null;
    final sonuc = Completer<RewardedAd?>();
    await RewardedAd.load(
      adUnitId: AdUnitIds.rewarded,
      request: AdRequest(nonPersonalizedAds: !personalized),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          if (sonuc.isCompleted || kusak != _kusak) {
            ad.dispose();
          } else {
            sonuc.complete(ad);
          }
        },
        onAdFailedToLoad: (hata) {
          // Kod yalnız teşhis için (hassas bilgi içermez)
          if (kusak == _kusak) lastLoadErrorCode = hata.code;
          if (!sonuc.isCompleted) sonuc.complete(null);
        },
      ),
    );
    final ad = await sonuc.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () {
        sonuc.complete(null);
        return null;
      },
    );
    if (ad == null) return false;
    if (kusak != _kusak) {
      unawaited(ad.dispose());
      return false;
    }
    // SSV: sunucu geri çağrıyı bu oturuma bağlar
    await ad.setServerSideOptions(ServerSideVerificationOptions(userId: ssvUserId, customData: customData));
    _reklam = ad;
    return true;
  }

  @override
  void discard() {
    _kusak++;
    final eski = _reklam;
    _reklam = null;
    if (eski != null) unawaited(eski.dispose());
  }

  @override
  Future<AdShowResult> show() async {
    final ad = _reklam;
    if (ad == null) return AdShowResult.failed;
    _reklam = null;
    final sonuc = Completer<AdShowResult>();
    var kazandi = false;
    ad.fullScreenContentCallback = FullScreenContentCallback<RewardedAd>(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        if (!sonuc.isCompleted) sonuc.complete(kazandi ? AdShowResult.earned : AdShowResult.closedWithoutReward);
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        if (!sonuc.isCompleted) sonuc.complete(AdShowResult.failed);
      },
    );
    await ad.show(onUserEarnedReward: (_, _) => kazandi = true);
    return sonuc.future;
  }

  @override
  Future<bool> privacyOptionsRequired() async =>
      await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
      PrivacyOptionsRequirementStatus.required;

  @override
  Future<void> showPrivacyOptions() async {
    final bitti = Completer<void>();
    await ConsentForm.showPrivacyOptionsForm((_) {
      if (!bitti.isCompleted) bitti.complete();
    });
    await bitti.future.timeout(const Duration(minutes: 5), onTimeout: () {});
  }

  @override
  void dispose() => discard();
}

class AdMobForcedProvider implements ForcedAdProvider {
  InterstitialAd? _reklam;

  @override
  bool get supported => AdUnitIds.interstitial.isNotEmpty;

  @override
  Future<bool> canShowAds() => ConsentInformation.instance.canRequestAds();

  @override
  Future<bool> load({required bool personalized}) async {
    if (!await _rizaAl()) return false;
    await _sdkBaslat();
    unawaited(_reklam?.dispose());
    _reklam = null;
    final sonuc = Completer<bool>();
    await InterstitialAd.load(
      adUnitId: AdUnitIds.interstitial,
      request: AdRequest(nonPersonalizedAds: !personalized),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          if (sonuc.isCompleted) {
            ad.dispose();
            return;
          }
          _reklam = ad;
          sonuc.complete(true);
        },
        onAdFailedToLoad: (_) {
          if (!sonuc.isCompleted) sonuc.complete(false);
        },
      ),
    );
    return sonuc.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () {
        if (!sonuc.isCompleted) sonuc.complete(false);
        return false;
      },
    );
  }

  @override
  Future<bool> show() async {
    final ad = _reklam;
    if (ad == null) return false;
    _reklam = null;
    final sonuc = Completer<bool>();
    ad.fullScreenContentCallback = FullScreenContentCallback<InterstitialAd>(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        if (!sonuc.isCompleted) sonuc.complete(true);
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        if (!sonuc.isCompleted) sonuc.complete(false);
      },
    );
    await ad.show();
    // Kapanma bildirimi hiç gelmezse oyuncu ekranda kilitli kalmasın
    return sonuc.future.timeout(const Duration(minutes: 3), onTimeout: () => true);
  }
}
