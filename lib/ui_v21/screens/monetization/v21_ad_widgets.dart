import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../features/monetization/forced_ads.dart';
import '../../../features/monetization/monetization_models.dart';
import '../../../features/monetization/rewarded_ad_controller.dart';
import '../../ui_v21.dart';

/// 060 — Ödüllü reklam arayüzü.
///
/// İLKELER (docs/monetization): reklam her zaman isteğe bağlı ve
/// "REKLAM" diye açıkça etiketli; ödül ve gereken eylem önceden yazılı;
/// izlemeyen ya da yarıda bırakan oyuncu cezalandırılmaz; sunucu onayı
/// gelmeden ödül animasyonu gösterilmez. Özellik kapalıysa hiçbir şey
/// çizilmez (oyun eskisi gibi).

RewardedAdController? _yeniDenetleyici() =>
    getIt.isRegistered<RewardedAdController>() ? getIt<RewardedAdController>() : null;

/// GÜNLÜK ÖDÜL MERKEZİ: mağazada isteğe bağlı ödüllü reklam.
/// Kalan hak (2/2) görünür; hak yoksa soluk ve açıklamalı.
class V21AdRewardPill extends StatefulWidget {
  final double scale;
  final bool storeCard;
  final VoidCallback? onRewardGranted;
  const V21AdRewardPill({super.key, this.scale = 1, this.storeCard = false, this.onRewardGranted});

  @override
  State<V21AdRewardPill> createState() => _V21AdRewardPillState();
}

class _V21AdRewardPillState extends State<V21AdRewardPill> {
  RewardedAdController? _ads;

  @override
  void initState() {
    super.initState();
    _ads = _yeniDenetleyici();
    _ads?.refreshStatus();
  }

  @override
  void dispose() {
    _ads?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ads = _ads;
    if (ads == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: ads,
      builder: (context, _) {
        final e = ads.status?.of(AdPlacement.dailyReward);
        if (e == null || e.featureOff) return const SizedBox.shrink();
        final k = widget.scale;
        final acik = e.eligible && !ads.busy;
        final pill = Semantics(
          button: true,
          label: 'Reklam izle, ödül {r}. Bugün kalan {n}'.trArgs({'r': e.reward.label, 'n': e.remainingToday}) +
              (acik ? '' : '. ${e.reasonText}'),
          excludeSemantics: true,
          child: GestureDetector(
            key: const Key('reklam-odul-hapi'),
            behavior: HitTestBehavior.opaque,
            onTap: () => acik ? _onayVeIzle(context, ads, e) : _bilgi(context, e),
            child: Opacity(
              opacity: acik ? 1 : 0.55,
              child: Container(
                padding: EdgeInsets.fromLTRB(6 * k, 4 * k, 10 * k, 4 * k),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20 * k),
                  border: Border.all(color: V21Colors.ink, width: 2.5 * k),
                  gradient: const LinearGradient(colors: [Color(0xFF3B7BE0), Color(0xFF2A4FB0)]),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 5 * k, vertical: 1 * k),
                      decoration: BoxDecoration(color: V21Colors.ink, borderRadius: BorderRadius.circular(8 * k)),
                      child: Text('REKLAM'.tr, style: V21Type.label(9 * k, weight: FontWeight.w900, color: Colors.white)),
                    ),
                    SizedBox(width: 6 * k),
                    Icon(Icons.play_circle_fill_rounded, size: 18 * k, color: Colors.white),
                    SizedBox(width: 4 * k),
                    if (e.reward.isCoins) ...[V21CoinIcon(size: 16 * k), SizedBox(width: 3 * k)],
                    if (e.reward.isStylePoints) ...[
                      Icon(Icons.auto_awesome_rounded, size: 15 * k, color: const Color(0xFFFFD84A)),
                      SizedBox(width: 3 * k),
                    ],
                    Text('+${e.reward.amount}', style: V21Type.title(15 * k)),
                    SizedBox(width: 6 * k),
                    Text(
                      '${e.remainingToday}/${e.placementLimit}',
                      style: V21Type.label(11 * k, weight: FontWeight.w800, color: const Color(0xFFCFE2FF)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        if (!widget.storeCard) return pill;
        return Padding(
          padding: EdgeInsets.only(bottom: 14 * k),
          child: V21GamePanel(
            scale: k,
            radius: 16,
            padding: EdgeInsets.all(12 * k),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('GÜNLÜK ÖDÜL'.tr, style: V21Type.title(19 * k)),
                SizedBox(height: 8 * k),
                Align(alignment: Alignment.centerLeft, child: pill),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _bilgi(BuildContext context, AdEligibility e) => V21GameDialog.show<void>(
    context,
    subtitle: 'GÜNLÜK ÖDÜL'.tr,
    title: 'REKLAM HAKKI'.tr,
    message: e.reasonText.isEmpty ? 'Şu an reklam açılamıyor.'.tr : e.reasonText,
    actions: [V21DialogAction('TAMAM'.tr, tone: V21ButtonTone.blue)],
  );

  Future<void> _onayVeIzle(BuildContext context, RewardedAdController ads, AdEligibility e) async {
    final izle = await V21GameDialog.show<bool>(
      context,
      subtitle: 'GÜNLÜK ÖDÜL · REKLAM'.tr,
      title: '{r} KAZAN'.trArgs({'r': V21Format.upper(e.reward.label)}),
      message: 'Kısa bir reklam izle, sonunda {r} hesabına geçsin.\nTamamen isteğe bağlı; izlemezsen hiçbir şey kaybetmezsin.\nBugün kalan hak: {n}/{l}'.trArgs({'r': e.reward.label, 'n': e.remainingToday, 'l': e.placementLimit}),
      actions: [
        V21DialogAction('REKLAMI İZLE'.tr, tone: V21ButtonTone.green, result: true),
        V21DialogAction('VAZGEÇ'.tr, tone: V21ButtonTone.purple, result: false),
      ],
    );
    if (izle == true && context.mounted) {
      final result = await runRewardedAd(context, ads, AdPlacement.dailyReward);
      if (mounted && result == AdLifecycleState.rewardGranted) widget.onRewardGranted?.call();
    }
  }
}

/// 093: zorunlu reklam. Doğal aradan önce [prepareForcedAd], ekrandan
/// çıkarken [showForcedAdIfDue]. Kayıt yoksa (testler, web) hiçbir şey yapmaz.
void prepareForcedAd() {
  if (getIt.isRegistered<ForcedAds>()) unawaited(getIt<ForcedAds>().prepare());
}

Future<void> showForcedAdIfDue() async {
  if (getIt.isRegistered<ForcedAds>()) await getIt<ForcedAds>().showIfDue();
}

/// MAÇ SONU TEKLİFİ (isteğe bağlı): biten dereceli maç için BİR kez,
/// oyuncu altın ya da elmas seçer. Sunucu açmadıysa, hak yoksa ya da
/// alındıysa hiçbir şey çizilmez; "Yeni maç" düğmesini örtmez.
class V21PostMatchAdOffer extends StatelessWidget {
  final String matchId;
  final double scale;
  const V21PostMatchAdOffer({super.key, required this.matchId, this.scale = 1});

  @override
  Widget build(BuildContext context) => _AdOffer(
    placements: const [AdPlacement.postMatchCoins, AdPlacement.postMatchGems],
    targetId: matchId,
    title: 'REKLAM İZLE, ÖDÜLÜNÜ SEÇ'.tr,
    scale: scale,
  );
}

/// ENERJİ TEKLİFİ: enerji 0 iken reklamla +1 enerji
class V21EnergyAdOffer extends StatelessWidget {
  final VoidCallback onRewarded;
  const V21EnergyAdOffer({super.key, required this.onRewarded});

  @override
  Widget build(BuildContext context) => _AdOffer(
    placements: const [AdPlacement.energyRefill],
    title: 'REKLAM İZLE, ENERJİ KAZAN'.tr,
    onRewarded: onRewarded,
  );
}

/// Sandık reklamı teklifi: verilecek sandık ve izletme işlevi
typedef V21ChestAd = ({String chestType, bool busy, VoidCallback watch});

/// GÜNLÜK SANDIK (127): sayaç bitmeden bir sandık daha almak için reklam.
/// [builder]'a teklif verilir; sunucu açmadıysa, hak bittiyse ya da
/// platformda reklam yoksa null gelir.
class V21DailyChestAd extends StatefulWidget {
  final VoidCallback onRewarded;
  final Widget Function(BuildContext context, V21ChestAd? offer) builder;
  const V21DailyChestAd({super.key, required this.onRewarded, required this.builder});

  @override
  State<V21DailyChestAd> createState() => _V21DailyChestAdState();
}

class _V21DailyChestAdState extends State<V21DailyChestAd> {
  final _ads = _yeniDenetleyici();

  @override
  void initState() {
    super.initState();
    _ads?.refreshStatus();
  }

  @override
  void dispose() {
    _ads?.dispose();
    super.dispose();
  }

  Future<void> _watch(RewardedAdController ads) async {
    final result = await runRewardedAd(context, ads, AdPlacement.dailyChest);
    if (mounted && result == AdLifecycleState.rewardGranted) widget.onRewarded();
  }

  @override
  Widget build(BuildContext context) {
    final ads = _ads;
    if (ads == null) return widget.builder(context, null);
    return ListenableBuilder(
      listenable: ads,
      builder: (context, _) {
        final e = ads.status?.of(AdPlacement.dailyChest);
        return widget.builder(
          context,
          e != null && e.eligible
              ? (chestType: e.reward.chestType, busy: ads.busy, watch: () => unawaited(_watch(ads)))
              : null,
        );
      },
    );
  }
}

class _AdOffer extends StatefulWidget {
  final List<AdPlacement> placements;
  final String? targetId;
  final String title;
  final double scale;
  final VoidCallback? onRewarded;
  const _AdOffer({required this.placements, required this.title, this.targetId, this.scale = 1, this.onRewarded});

  @override
  State<_AdOffer> createState() => _AdOfferState();
}

class _AdOfferState extends State<_AdOffer> {
  RewardedAdController? _ads;
  bool _alindi = false;

  @override
  void initState() {
    super.initState();
    _ads = _yeniDenetleyici();
    _ads?.refreshStatus();
  }

  @override
  void dispose() {
    _ads?.dispose();
    super.dispose();
  }

  /// Hedefsiz durum sorgusunda "match_not_eligible" beklenir; hedef oturum
  /// açılırken denetlenir
  bool _uygun(AdEligibility? e) =>
      e != null &&
      !e.featureOff &&
      e.remainingToday > 0 &&
      (e.eligible || (widget.targetId != null && e.reason == 'match_not_eligible'));

  Future<void> _izle(RewardedAdController ads, AdPlacement p) async {
    final son = await runRewardedAd(context, ads, p, targetId: widget.targetId);
    if (son != AdLifecycleState.rewardGranted && son != AdLifecycleState.awaitingVerification) return;
    widget.onRewarded?.call();
    if (!mounted) return;
    // Maç başına tek ödül; hedefsiz teklifte sunucu yeniden karar verir
    if (widget.targetId != null) setState(() => _alindi = true);
  }

  @override
  Widget build(BuildContext context) {
    final ads = _ads;
    if (ads == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: ads,
      builder: (context, _) {
        final acik = [
          for (final p in widget.placements)
            if (_uygun(ads.status?.of(p))) (p, ads.status!.of(p)!),
        ];
        if (acik.isEmpty || _alindi) return const SizedBox.shrink();
        final k = widget.scale;
        return Padding(
          padding: EdgeInsets.only(top: 12 * k),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                textAlign: TextAlign.center,
                style: V21Type.label(13 * k, weight: FontWeight.w900, color: V21Colors.goldTop),
              ),
              SizedBox(height: 6 * k),
              Row(
                children: [
                  for (final (i, (p, e)) in acik.indexed) ...[
                    if (i > 0) SizedBox(width: 8 * k),
                    Expanded(
                      child: V21GameButton(
                        key: Key('reklam-${p.code}'),
                        label: '+${V21Format.upper(e.reward.label)}',
                        tone: V21ButtonTone.purple,
                        size: V21ButtonSize.small,
                        leading: e.reward.isCoins
                            ? V21CoinIcon(size: 18 * k)
                            : e.reward.isGems
                            ? V21GemIcon(size: 18 * k)
                            : Icon(Icons.play_circle_fill_rounded, size: 18 * k, color: Colors.white),
                        scale: k,
                        semanticsLabel: 'Reklam izle, ödül {r}. Bugün kalan {n}'.trArgs({
                          'r': e.reward.label,
                          'n': e.remainingToday,
                        }),
                        status: ads.busy ? V21ButtonStatus.loading : V21ButtonStatus.normal,
                        onPressed: () => _izle(ads, p),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Reklamı izlet ve sonucu göster. Sunucu "verildi" demeden ödül
/// gösterilmez; beklenirken "Ödülün doğrulanıyor…" yazar.
Future<AdLifecycleState> runRewardedAd(
  BuildContext context,
  RewardedAdController ads,
  AdPlacement placement, {
  String? targetId,
}) async {
  final islem = ads.watch(placement, targetId: targetId);
  // Doğrulama beklenirken kapatılamayan küçük durum kutusu
  final kutu = showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Reklam',
    barrierColor: const Color(0x99120933),
    pageBuilder: (_, _, _) => _AdProgress(ads: ads),
  );
  final son = await islem;
  if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  await kutu;
  if (!context.mounted) return son;
  final odul = son == AdLifecycleState.rewardGranted;
  await V21GameDialog.show<void>(
    context,
    subtitle: odul ? 'ÖDÜL'.tr : 'REKLAM'.tr,
    title: odul ? 'TEBRİKLER!'.tr : (son == AdLifecycleState.awaitingVerification ? 'DOĞRULANIYOR'.tr : 'ÖDÜL YOK'.tr),
    message: ads.message ?? '',
    actions: [V21DialogAction('TAMAM'.tr, tone: V21ButtonTone.green)],
  );
  ads.reset();
  return son;
}

class _AdProgress extends StatelessWidget {
  final RewardedAdController ads;
  const _AdProgress({required this.ads});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ads,
    builder: (context, _) {
      final metin = switch (ads.state) {
        AdLifecycleState.eligibilityChecking => 'Hazırlanıyor…'.tr,
        AdLifecycleState.loading || AdLifecycleState.ready => 'Reklam yükleniyor…'.tr,
        AdLifecycleState.showing => 'Reklam oynatılıyor…'.tr,
        AdLifecycleState.awaitingVerification => ads.message ?? 'Ödülün doğrulanıyor…'.tr,
        _ => '',
      };
      return Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            key: const Key('reklam-durum'),
            margin: const EdgeInsets.all(32),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
            decoration: BoxDecoration(
              color: const Color(0xFF2E1675),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: V21Colors.ink, width: 3),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 3, color: V21Colors.goldTop),
                ),
                const SizedBox(width: 14),
                Flexible(child: Text(metin, style: V21Type.label(15, weight: FontWeight.w800))),
              ],
            ),
          ),
        ),
      );
    },
  );
}
