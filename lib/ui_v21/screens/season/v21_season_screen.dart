import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/audio/game_audio.dart';
import '../../../core/di/injection.dart';
import '../../../core/router/app_routes.dart';
import '../../../features/hub/arena_hub.dart';
import '../../../features/season/presentation/viewmodel/season_view_model.dart';
import '../../components/v21_cosmetics.dart';
import '../../ui_v21.dart';
import '../events/v21_event_card.dart';
import '../home/v21_home_nav.dart';
import '../monetization/v21_purchase_widgets.dart';
import 'v21_season_art.dart';
import '../../../features/emotes/emote_assets.dart';
import '../../../features/items/cosmetics/item_art.dart';
import '../../components/v21_emotes.dart';
import '../../../core/l10n/app_language.dart';

/// V2.1 SEZON YOLU (referans `assets/v21/screens/season.png`).
///
///   SEZON YOLU                       ( ⏱ 22g 14s )   ← sezon bitişine kalan
///   ┌ ★7  KADEME 7 / 50  ▀▀▀░░  660 XP sonra… [TÜMÜNÜ AL (3)] ┐
///   ÜCRETSİZ (6)━(7)━(8)━(9)   iki sıralı ödül yolu: ✓ · AL · kilit
///   PREMIUM  (6)━(7)━(8)━(9)   (dokun: ödül ayrıntısı)
///              [ ♛ PREMIUM'U AÇ ]   yalnız sunucu satıyorsa
///   GÖREVLER [GÜNLÜK|HAFTALIK|SEZON] seçili dönemin satırları
///
/// VERİ: `SeasonViewModel` (mevcut) → `/api/season`, `/api/season/missions`,
/// ödül alma `/api/season/claim` ve `/claim-all` (idempotency anahtarlı).
/// Görev XP'si sunucuda otomatik verilir; satırlardaki "✓ ALINDI" ve
/// "+200 XP" düğme değil, durum rozetidir. Sezon XP'si maçta güç vermez (K1).
class V21SeasonScreen extends StatelessWidget {
  const V21SeasonScreen({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider<SeasonViewModel>(
    create: (_) => getIt<SeasonViewModel>()..load(),
    child: Theme(
      data: V21Theme.data(context),
      child: V21ScreenLayout(
        background: V21Background.page,
        body: (context, sc) => _Body(scale: sc.s),
        bottomNavigation: (context, sc) => V21HomeNav(currentRoute: AppRoutes.season, scale: sc.s),
      ),
    ),
  );
}

/// "22g 14s" (referans biçimi); bir günden azsa "5s 12dk"
String v21SeasonRemaining(Duration d) {
  if (d.isNegative) return 'Bitti'.tr;
  if (d.inDays > 0) return '{inDays}g {p}s'.trArgs({'inDays': d.inDays, 'p': d.inHours % 24});
  if (d.inHours > 0) return '{inHours}s {p}dk'.trArgs({'inHours': d.inHours, 'p': d.inMinutes % 60});
  return '{m}dk'.trArgs({'m': d.inMinutes});
}

class _Body extends StatelessWidget {
  final double scale;
  const _Body({required this.scale});

  @override
  Widget build(BuildContext context) =>
      // Uzun ekranda ödül yolu büyür: altta boşluk kalmaz
      LayoutBuilder(
        builder: (context, box) {
          final yer = box.maxHeight.isFinite ? box.maxHeight / scale : 0.0;
          return _icerik(context, (yer - 690).clamp(0, _RewardRoad.maxBoost).toDouble());
        },
      );

  Widget _icerik(BuildContext context, double boost) {
    final k = scale;
    final vm = context.watch<SeasonViewModel>();
    final s = vm.overview;
    final remaining = s?.endsAt != null && s?.serverTime != null ? s!.endsAt!.difference(s.serverTime!) : null;

    final title = Padding(
      padding: EdgeInsets.fromLTRB(12 * k, 6 * k, 11 * k, 0),
      child: V21PageTitle(
        title: 'SEZON YOLU'.tr,
        scale: k * 0.84,
        trailing: remaining == null ? null : _RemainingPill(remaining: remaining, scale: k),
      ),
    );

    final List<Widget> content;
    if (s == null) {
      content = [
        if (vm.isLoading)
          const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator(color: V21Colors.goldTop)),
          )
        else
          V21EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'BAĞLANTI SORUNU'.tr,
            message: vm.errorMessage ?? 'Sezon bilgisi yüklenemedi.'.tr,
            actionLabel: 'TEKRAR DENE'.tr,
            onAction: vm.load,
            scale: k,
          ),
      ];
    } else if (!s.enabled) {
      content = [
        V21EmptyState(
          icon: Icons.star_rounded,
          title: 'SEZON YAKINDA'.tr,
          message: 'Sezon yolu henüz açık değil. Açıldığında maç oynayarak XP toplayıp ödül kazanacaksın.'.tr,
          scale: k,
        ),
      ];
    } else {
      final missions = vm.missions;
      Widget kenar(Widget w) => Padding(
        padding: EdgeInsets.symmetric(horizontal: 11 * k),
        child: w,
      );
      content = [
        kenar(_TierCard(s: s, vm: vm, scale: k)),
        if (vm.lastInfo != null || vm.actionError != null) ...[
          SizedBox(height: 8 * k),
          kenar(
            Text(
              vm.actionError ?? vm.lastInfo!,
              textAlign: TextAlign.center,
              style: V21Type.label(
                13 * k,
                weight: FontWeight.w800,
                color: vm.actionError != null ? V21Colors.danger : V21Colors.successText,
              ),
            ),
          ),
        ],
        SizedBox(height: 8 * k),
        _RewardRoad(s: s, vm: vm, scale: k, boost: boost),
        SizedBox(height: 6 * k),
        // Premium yol satışı (sunucu satmıyorsa görünmez).
        // Sahipse satış yerine "PREMIUM AÇIK" şeridi: farkı oyuncu görür.
        if (s.premium)
          kenar(_PremiumActive(s: s, vm: vm, scale: k))
        else
          kenar(V21SeasonPremiumOffer(scale: k, onPremium: () => _premiumAlindi(context, vm))),
        if (missions != null && missions.enabled && missions.missions.isNotEmpty) ...[
          kenar(_Missions(missions: missions, scale: k)),
        ],
        if (ArenaHub.enabled.value) ...[
          kenar(_BigRewards(s: s, scale: k)),
          kenar(_SeasonLinks(scale: k)),
        ],
        SizedBox(height: 8 * k),
        kenar(
          Text(
            // dart format off
            'Kademe başına {p} XP. Sezon bitince ulaşıp almadığın ödüller otomatik verilir.'.trArgs({'p': V21Format.thousands(s.xpPerTier)}),
            // dart format on
            textAlign: TextAlign.center,
            style: V21Type.label(11 * k, weight: FontWeight.w600, color: V21Colors.textDim, height: 1.4),
          ),
        ),
      ];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title,
        SizedBox(height: 4 * k),
        Expanded(
          child: RefreshIndicator(
            color: V21Colors.goldTop,
            backgroundColor: V21Colors.panel,
            onRefresh: vm.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: 24 * k),
              children: content,
            ),
          ),
        ),
      ],
    );
  }
}

/// Satın alma bitti: sezonu yenile, premium açıldıysa kutlama penceresi
Future<void> _premiumAlindi(BuildContext context, SeasonViewModel vm) async {
  await vm.load();
  final s = vm.overview;
  if (s == null || !s.premium || !context.mounted) return;
  final n = _premiumClaimable(s, vm);
  GameAudio.sfx(Sfx.seasonClaim);
  final secim = await V21GameDialog.show<String>(
    context,
    subtitle: 'SEZON YOLU'.tr,
    title: 'PREMIUM AÇILDI!'.tr,
    icon: const V21CrownIcon(size: 72),
    // dart format off
    message: n > 0
        ? 'Premium yol artık senin. Ulaştığın kademelerdeki {n} premium ödül hemen alınabilir; yeni kademelerde iki ödül birden kazanırsın.'.trArgs({'n': n})
        : 'Premium yol artık senin. Bundan sonra her kademede ücretsiz ödülün yanında premium ödülü de kazanırsın.'.tr,
    // dart format on
    actions: [
      if (n > 0) V21DialogAction('ÖDÜLLERİ AL'.tr, tone: V21ButtonTone.green, result: 'al'),
      V21DialogAction('HARİKA'.tr, tone: V21ButtonTone.blue),
    ],
  );
  if (secim == 'al') await vm.claimAll();
}

/// Ulaşılmış ve alınmamış premium ödül sayısı
int _premiumClaimable(SeasonOverview s, SeasonViewModel vm) =>
    s.tiers.where((t) => vm.canClaim(t, 'premium')).length;

/// Premium sahibine satış düğmesi yerine durum şeridi
class _PremiumActive extends StatelessWidget {
  final SeasonOverview s;
  final SeasonViewModel vm;
  final double scale;
  const _PremiumActive({required this.s, required this.vm, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final n = _premiumClaimable(s, vm);
    return Container(
      key: const Key('premium-acik'),
      margin: EdgeInsets.only(top: 3 * k, bottom: 4 * k),
      padding: EdgeInsets.fromLTRB(10 * k, 8 * k, 10 * k, 8 * k),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16 * k),
        border: Border.all(color: const Color(0xFF7A3E00), width: 2.5 * k),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFE15A), Color(0xFFF5A300)],
        ),
        boxShadow: [BoxShadow(color: const Color(0x66000000), offset: Offset(0, 3 * k))],
      ),
      child: Row(
        children: [
          V21CrownIcon(size: 34 * k),
          SizedBox(width: 10 * k),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('PREMIUM AÇIK'.tr, style: V21Type.title(19 * k, shadows: V21Type.inkShadow(k))),
                SizedBox(height: 2 * k),
                Text(
                  n > 0
                      ? '{n} premium ödül alınabilir'.trArgs({'n': n})
                      : 'Her kademede iki ödül kazanıyorsun'.tr,
                  style: V21Type.label(12 * k, weight: FontWeight.w900, color: const Color(0xFF4A2400)),
                ),
              ],
            ),
          ),
          if (n > 0)
            _GreenButton(
              label: 'AL'.tr,
              width: 64 * k,
              height: 30 * k,
              fontSize: 17 * k,
              scale: k,
              busy: vm.busyAction == 'all',
              onTap: vm.busyAction != null ? null : vm.claimAll,
            ),
        ],
      ),
    );
  }
}

class _RemainingPill extends StatelessWidget {
  final Duration remaining;
  final double scale;
  const _RemainingPill({required this.remaining, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final text = v21SeasonRemaining(remaining);
    return Semantics(
      label: 'Sezonun bitmesine {text}'.trArgs({'text': text}),
      excludeSemantics: true,
      child: Container(
        height: 28 * k,
        padding: EdgeInsets.symmetric(horizontal: 20 * k),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFF7A8C), Color(0xFFE5294B)],
          ),
          borderRadius: BorderRadius.circular(32 * k),
          border: Border.all(color: V21Colors.ink, width: 2 * k),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.timer_rounded, size: 15 * k, color: Colors.white),
            SizedBox(width: 5 * k),
            Text(text, style: V21Type.title(17 * k)),
          ],
        ),
      ),
    );
  }
}

/// Kademe kartı: ışınlı büyük yıldız, "KADEME 7 / 50", XP çubuğu, TÜMÜNÜ AL
class _TierCard extends StatelessWidget {
  final SeasonOverview s;
  final SeasonViewModel vm;
  final double scale;
  const _TierCard({required this.s, required this.vm, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final n = s.claimableCount;
    return V21GamePanel(
      scale: k,
      radius: 18,
      padding: EdgeInsets.fromLTRB(8 * k, 4 * k, 14 * k, 5 * k),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 100 * k,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                V21SeasonRays(size: 112 * k),
                V21SeasonStar(size: 96 * k),
                // Premium sahibi: yıldızın üstünde taç
                if (s.premium)
                  Positioned(top: -14 * k, child: V21CrownIcon(key: const Key('premium-tac'), size: 38 * k)),
                Padding(
                  padding: EdgeInsets.only(top: 8 * k),
                  child: Text('${s.tier}', style: V21Type.title(42 * k, shadows: V21Type.inkShadow(k * 1.6))),
                ),
              ],
            ),
          ),
          SizedBox(width: 20 * k),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'KADEME {tier} / {maxTier}'.trArgs({'tier': s.tier, 'maxTier': s.maxTier}),
                    style: V21Type.title(22 * k, height: 1.15, shadows: V21Type.inkShadow(k)),
                  ),
                ),
                SizedBox(height: 2 * k),
                // Kademe atlayınca çubuk baştan dolar (geri sarmaz)
                V21ProgressBar(
                  key: ValueKey('xp-${s.tier}'),
                  animateFromZero: true,
                  value: s.tierProgress,
                  height: 16 * k,
                  trackColor: const Color(0xFF1A0E45),
                  fillColors: const [Color(0xFF8FE8FF), Color(0xFF2E9BF5)],
                  semanticsLabel: 'Kademe ilerlemesi'.tr,
                ),
                SizedBox(height: 4 * k),
                Text(
                  V21Format.upper(
                    s.isMaxed
                        ? 'Son kademeye ulaştın.'.tr
                        : '{p} XP sonra kademe {p2}'.trArgs({'p': V21Format.thousands(s.xpToNext), 'p2': s.tier + 1}),
                  ),
                  style: V21Type.label(11 * k, weight: FontWeight.w800, color: Colors.white),
                ),
                if (n > 0) ...[
                  SizedBox(height: 4 * k),
                  _GreenButton(
                    label: 'TÜMÜNÜ AL ({n})'.trArgs({'n': n}),
                    height: 31 * k,
                    fontSize: 18 * k,
                    scale: k,
                    busy: vm.busyAction == 'all',
                    onTap: vm.busyAction != null ? null : vm.claimAll,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// İKİ SIRALI ÖDÜL YOLU: üstte ÜCRETSİZ, altta PREMIUM. İki sıra birlikte
/// kayar; soldaki şerit etiketleri sabit durur. Açılışta bulunulan
/// kademeden bir önceki sütun en solda görünür (referans: 6 · 7 · 8 · 9).
class _RewardRoad extends StatefulWidget {
  final SeasonOverview s;
  final SeasonViewModel vm;
  final double scale;

  /// Uzun ekranda eklenen yükseklik (tasarım birimi)
  final double boost;
  const _RewardRoad({required this.s, required this.vm, required this.scale, this.boost = 0});

  /// Tasarım ölçüleri (390 genişlik)
  static const column = 81.0;
  static const freeHeight = 94.0;
  static const gap = 4.0;
  static const premiumHeight = 103.0;
  static const ribbonSpace = 70.0;
  static const maxBoost = 48.0;
  static const freeBox = 55.0;

  /// Premium ödül kutusu daha büyük: yol göze çarpar
  static const premiumBox = 60.0;

  @override
  State<_RewardRoad> createState() => _RewardRoadState();
}

class _RewardRoadState extends State<_RewardRoad> {
  ScrollController? _scroll;

  double get _sutun => _RewardRoad.column + widget.boost * 0.15;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scroll ??= ScrollController(initialScrollOffset: (widget.s.tier - 2).clamp(0, 999) * _sutun * widget.scale);
  }

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.scale;
    final s = widget.s;
    final tiers = s.tiers;
    final ek = widget.boost;
    final ucretsizYukseklik = _RewardRoad.freeHeight + ek * 0.4;
    final premiumYukseklik = _RewardRoad.premiumHeight + ek * 0.6;
    final premiumTop = ucretsizYukseklik + _RewardRoad.gap;
    return SizedBox(
      height: (premiumTop + premiumYukseklik) * k,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Premium sırasının zemini: altın kenar, çapraz ışık, nefes alan hâle
          Positioned(
            left: -4 * k,
            right: 6 * k,
            top: premiumTop * k,
            height: premiumYukseklik * k,
            child: V21PremiumPanel(scale: k),
          ),
          Positioned.fill(
            left: _RewardRoad.ribbonSpace * k,
            child: ListView.builder(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.hardEdge,
              itemExtent: _sutun * k,
              itemCount: tiers.length,
              itemBuilder: (context, i) {
                final t = tiers[i];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: ucretsizYukseklik * k,
                      child: _TierNode(
                        box: _RewardRoad.freeBox + ek * 0.25,
                        column: _sutun,
                        tier: t,
                        premium: false,
                        s: s,
                        vm: widget.vm,
                        scale: k,
                        first: i == 0,
                        last: i == tiers.length - 1,
                      ),
                    ),
                    SizedBox(height: _RewardRoad.gap * k),
                    SizedBox(
                      height: premiumYukseklik * k,
                      child: Padding(
                        padding: EdgeInsets.only(top: 4 * k),
                        child: _TierNode(
                          box: _RewardRoad.premiumBox + ek * 0.35,
                          column: _sutun,
                          tier: t,
                          premium: true,
                          s: s,
                          vm: widget.vm,
                          scale: k,
                          first: i == 0,
                          last: i == tiers.length - 1,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          // Premium alınmamışsa premium sıra soluk: satın alınınca parlar
          if (!s.premium)
            Positioned(
              left: -4 * k,
              right: 6 * k,
              top: premiumTop * k,
              height: premiumYukseklik * k,
              child: IgnorePointer(
                child: DecoratedBox(
                  key: const Key('premium-kilit-perdesi'),
                  decoration: BoxDecoration(
                    color: const Color(0x800A0426),
                    borderRadius: BorderRadius.horizontal(right: Radius.circular(20 * k)),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 8 * k,
            top: 0,
            child: _Ribbon(
              label: 'ÜCRETSİZ'.tr,
              icon: V21GiftIcon(size: 32 * k),
              colors: const [Color(0xFF5B3FD0), Color(0xFF2E1A86)],
              border: const Color(0xFF14083A),
              scale: k,
            ),
          ),
          Positioned(
            left: 8 * k,
            top: (premiumTop + 1 + ek * 0.2) * k,
            child: _Ribbon(
              label: 'PREMIUM',
              icon: V21CrownIcon(size: 36 * k),
              colors: const [Color(0xFFFFD84A), Color(0xFFF09000)],
              border: const Color(0xFF7A3E00),
              scale: k,
            ),
          ),
        ],
      ),
    );
  }
}

class _Ribbon extends StatelessWidget {
  final String label;
  final Widget icon;
  final List<Color> colors;
  final Color border;
  final double scale;
  const _Ribbon({
    required this.label,
    required this.icon,
    required this.colors,
    required this.border,
    required this.scale,
  });

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return IgnorePointer(
      child: SizedBox(
        width: 60 * k,
        height: 72 * k,
        child: CustomPaint(
          painter: V21RibbonPainter(colors: colors, border: border),
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              Positioned(top: 6 * k, child: icon),
              Positioned(
                left: 3 * k,
                right: 3 * k,
                top: 39 * k,
                height: 21 * k,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, style: V21Type.title(14 * k, shadows: V21Type.inkShadow(k))),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bir kademenin tek yoldaki sütunu: ödül kutusu, kademe numarası ve durum
/// (✓ alındı · AL · kilit)
class _TierNode extends StatelessWidget {
  final SeasonTier tier;
  final bool premium;
  final SeasonOverview s;
  final SeasonViewModel vm;
  final double scale;
  final bool first;
  final bool last;
  final double box;
  final double column;
  const _TierNode({
    required this.box,
    required this.column,
    required this.tier,
    required this.premium,
    required this.s,
    required this.vm,
    required this.scale,
    required this.first,
    required this.last,
  });

  String get _track => premium ? 'premium' : 'free';

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final t = tier;
    final reward = premium ? t.premium : t.free;
    final reached = s.isReached(t.tier);
    final claimed = premium ? t.premiumClaimed : t.freeClaimed;
    final claimable = vm.canClaim(t, _track);
    final owned = !premium || s.premium;
    final lit = reached && owned;
    final state = claimed
        ? 'alındı'.tr
        : claimable
        ? 'alınabilir'.tr
        : (!owned ? 'kilitli'.tr : (reached ? '' : 'ulaşılmadı'.tr));
    final args = {'tier': t.tier, 'label': rewardLabel(reward), 'p': state.isEmpty ? '' : ', $state'};

    Widget kutu(double glow) => Container(
      width: box * k,
      height: box * k,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13 * k),
        border: Border.all(
          color: lit ? const Color(0xFFFFC832) : (premium ? const Color(0xFFB9861F) : const Color(0xFF14083A)),
          width: 2.5 * k,
        ),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: premium ? const [Color(0xFF55209E), Color(0xFF2C1068)] : const [Color(0xFF46289F), Color(0xFF26126A)],
        ),
        boxShadow: [
          BoxShadow(color: const Color(0x66000000), offset: Offset(0, 2 * k)),
          if (glow > 0)
            BoxShadow(
              color: const Color(0xFFFFD24A).withValues(alpha: 0.85 * glow),
              blurRadius: 14 * k,
            ),
        ],
      ),
      alignment: Alignment.center,
      child: _RewardIcon(reward, size: box * 0.82 * k),
    );

    // Sütunlar arası yol çizgisi (kutunun ortasından)
    Widget hat(bool altin) =>
        Container(height: 7 * k, color: altin ? const Color(0xFFE9A21B) : const Color(0xFF1B0D50));

    return Semantics(
      button: true,
      label: premium ? 'Premium kademe {tier}: {label}{p}'.trArgs(args) : 'Kademe {tier}: {label}{p}'.trArgs(args),
      excludeSemantics: true,
      child: GestureDetector(
        key: Key('kademe-$_track-${t.tier}'),
        onTap: () => _showTier(context),
        behavior: HitTestBehavior.opaque,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Positioned(
              left: 0,
              right: column / 2 * k,
              top: (box / 2 - 3.5) * k,
              child: first ? const SizedBox.shrink() : hat(lit),
            ),
            Positioned(
              left: column / 2 * k,
              right: 0,
              top: (box / 2 - 3.5) * k,
              child: last ? const SizedBox.shrink() : hat(s.isReached(t.tier + 1) && owned),
            ),
            if (claimable)
              Positioned(
                top: (box / 2 - box * 0.77) * k,
                child: IgnorePointer(child: V21SeasonRays(size: box * 1.54 * k)),
              ),
            claimable ? V21Pulse(builder: (context, g) => kutu(0.5 + 0.5 * g)) : kutu(0),
            // Kademe numarası
            Positioned(
              top: (box - 6) * k,
              child: Container(
                constraints: BoxConstraints(minWidth: 24 * k),
                height: 18 * k,
                padding: EdgeInsets.symmetric(horizontal: 5 * k),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: reached ? const Color(0xFF1FBF3E) : const Color(0xFF241258),
                  borderRadius: BorderRadius.circular(18 * k),
                  border: Border.all(color: const Color(0xFF14083A), width: 1.8 * k),
                ),
                child: Text('${t.tier}', style: V21Type.title(14 * k, height: 1)),
              ),
            ),
            Positioned(
              top: (box + 14) * k,
              child: _state(k, claimed: claimed, claimable: claimable),
            ),
          ],
        ),
      ),
    );
  }

  Widget _state(double k, {required bool claimed, required bool claimable}) {
    if (claimable) {
      return _GreenButton(
        key: Key('al-$_track-${tier.tier}'),
        label: 'AL'.tr,
        width: 56 * k,
        height: 23 * k,
        fontSize: 16 * k,
        scale: k,
        busy: vm.isClaiming(tier.tier, _track),
        onTap: vm.busyAction != null ? null : () => vm.claim(tier, _track),
      );
    }

    return Container(
      width: 23 * k,
      height: 23 * k,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: claimed ? const Color(0xFF16B03A) : const Color(0xFF241258),
        border: Border.all(color: const Color(0xFF14083A), width: 1.8 * k),
      ),
      child: Icon(
        claimed ? Icons.check_rounded : Icons.lock_rounded,
        size: (claimed ? 17 : 13) * k,
        color: claimed ? Colors.white : const Color(0xFFFFE9A8),
      ),
    );
  }

  /// Ayrıntı penceresi: iki yolun ödülü ve alınabilenler
  Future<void> _showTier(BuildContext context) async {
    final t = tier;
    final canFree = vm.canClaim(t, 'free');
    final canPremium = vm.canClaim(t, 'premium');
    String line(String track, SeasonReward r, bool claimed, bool can, {bool locked = false}) {
      final st = claimed
          ? 'alındı'.tr
          : (can ? 'alınabilir'.tr : (locked ? 'kilitli'.tr : (s.isReached(t.tier) ? '' : 'ulaşılmadı'.tr)));
      return '$track: ${rewardLabel(r)}${st.isEmpty ? '' : ' ($st)'}';
    }

    final choice = await V21GameDialog.show<String>(
      context,
      subtitle: 'SEZON YOLU'.tr,
      title: 'KADEME {tier}'.trArgs({'tier': t.tier}),
      icon: _RewardIcon(premium ? t.premium : t.free, size: 64),
      message: [
        line('Ücretsiz'.tr, t.free, t.freeClaimed, canFree),
        line('Premium'.tr, t.premium, t.premiumClaimed, canPremium, locked: !s.premium),
      ].join('\n'),
      actions: [
        if (canFree) V21DialogAction('ÜCRETSİZ ÖDÜLÜ AL'.tr, tone: V21ButtonTone.green, result: 'free'),
        if (canPremium) V21DialogAction('PREMIUM ÖDÜLÜ AL'.tr, result: 'premium'),
        V21DialogAction('KAPAT'.tr, tone: V21ButtonTone.blue),
      ],
    );
    if (choice == 'free' || choice == 'premium') await vm.claim(t, choice!);
  }
}

/// Yeşil hap düğme (TÜMÜNÜ AL, AL)
class _GreenButton extends StatelessWidget {
  final String label;
  final double? width;
  final double height;
  final double fontSize;
  final double scale;
  final bool busy;
  final VoidCallback? onTap;
  const _GreenButton({
    super.key,
    required this.label,
    this.width,
    required this.height,
    required this.fontSize,
    required this.scale,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: width,
          height: height,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(height * 0.45),
            border: Border.all(color: const Color(0xFF0B3D12), width: 1.8 * k),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF7CF45A), Color(0xFF12A62C)],
            ),
            boxShadow: [BoxShadow(color: const Color(0xFF0A5A1A), offset: Offset(0, 2.5 * k))],
          ),
          child: busy
              ? SizedBox.square(
                  dimension: height * 0.55,
                  child: const CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6 * k),
                    child: Text(label, style: V21Type.title(fontSize, height: 1, shadows: V21Type.inkShadow(k * 0.8))),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Ödül simgesi: altın, sandık, elmas kümesi, çelenkli çerçeve, diğer
class _RewardIcon extends StatelessWidget {
  final SeasonReward reward;
  final double size;
  const _RewardIcon(this.reward, {required this.size});

  @override
  Widget build(BuildContext context) {
    final icon = _icon();
    final adet = _amountLabel();
    if (adet == null) return icon;
    // Miktar kartın köşesinde: dokunmadan görünsün
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          icon,
          Positioned(
            right: -size * .12,
            top: -size * .08,
            child: Container(
              key: const Key('sezon-odul-miktar'),
              padding: EdgeInsets.symmetric(horizontal: size * .07, vertical: size * .015),
              decoration: BoxDecoration(
                color: V21Colors.ink,
                borderRadius: BorderRadius.circular(size * .14),
                border: Border.all(color: Colors.white.withValues(alpha: .55), width: size * .02),
              ),
              child: Text(adet, style: V21Type.label(size * .22, weight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }

  /// Altın, elmas, stil puanı: miktar; birden çok eşya: "x2"
  String? _amountLabel() {
    if (reward.isCoins || reward.isPaidGems || reward.isStylePoints) {
      return reward.amount > 0 ? V21Format.thousands(reward.amount) : null;
    }
    if (reward.isItem && reward.qty > 1) return 'x${reward.qty}';
    return null;
  }

  Widget _icon() {
    final bonus = reward.bonusAvatar;
    if (bonus != null) {
      final asset = v21ItemAsset(category: 'profile_avatar', slug: bonus);
      if (asset != null) {
        return Stack(
          alignment: Alignment.center,
          children: [
            Image.asset(asset, width: size, height: size, fit: BoxFit.contain,
              errorBuilder: (_, _, _) => Icon(Icons.account_circle, size: size)),
            Positioned(
              right: 0,
              bottom: 0,
              child: SizedBox(
                width: size * .42,
                height: size * .42,
                child: FittedBox(child: _baseIcon()),
              ),
            ),
          ],
        );
      }
    }
    if (reward.bonusStylePoints > 0) {
      return SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            _baseIcon(),
            Positioned(
              right: 0,
              bottom: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF38247B),
                  borderRadius: BorderRadius.circular(size * .15),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_awesome_rounded, size: size * .28, color: const Color(0xFFFFD84A)),
                    Text('+${reward.bonusStylePoints}', style: V21Type.label(size * .23)),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    return _baseIcon();
  }

  Widget _baseIcon() {
    if (reward.isCoins) return V21CoinIcon(size: size * 0.86);
    if (reward.isPaidGems) {
      return Image.asset(
        itemArtAsset('gems')!,
        width: size,
        height: size,
        errorBuilder: (_, _, _) => V21GemCluster(size: size),
      );
    }
    if (reward.isStylePoints) {
      return Icon(Icons.auto_awesome_rounded, size: size * 0.8, color: const Color(0xFFFFD84A));
    }
    if (reward.isItem && reward.slug != null && cosmeticFramePalette(reward.slug) != null) {
      return V21FrameReward(slug: reward.slug!, size: size * 1.12);
    }
    // 070: emoji ödülü kendi önizlemesiyle
    if (reward.isItem && emoteBundled(reward.slug)) return V21EmoteImage(slug: reward.slug!, size: size * 1.1);
    // Teslim edilen eşya ve çerçeve görselleri
    if (reward.isItem) {
      final gorsel = v21ItemAsset(category: reward.category, slug: reward.slug);
      if (gorsel != null) {
        return Image.asset(
          gorsel,
          width: size * 1.1,
          height: size * 1.1,
          errorBuilder: (_, _, _) => V21CardStackIcon(size: size * 0.88),
        );
      }
    }
    if (reward.isChest) return SizedBox.square(dimension: size * 1.08, child: const V21ChestArt());
    return V21CardStackIcon(size: size * 0.88);
  }
}

/// GÖREVLER: GÜNLÜK / HAFTALIK / SEZON sekmeleri ve seçili dönemin satırları
class _Missions extends StatefulWidget {
  final MissionsOverview missions;
  final double scale;
  const _Missions({required this.missions, required this.scale});

  @override
  State<_Missions> createState() => _MissionsState();
}

class _MissionsState extends State<_Missions> {
  String _period = 'daily';

  @override
  Widget build(BuildContext context) {
    final k = widget.scale;
    final liste = widget.missions.period(_period).toList();
    final sekmeler = [('daily', 'GÜNLÜK'.tr), ('weekly', 'HAFTALIK'.tr), ('season', 'SEZON'.tr)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('GÖREVLER'.tr, style: V21Type.title(24 * k, height: 1.2, shadows: V21Type.inkShadow(k))),
        SizedBox(height: 4 * k),
        Container(
          height: 33 * k,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18 * k), color: const Color(0xFF14083A)),
          padding: EdgeInsets.all(1.5 * k),
          child: Row(
            children: [
              for (final (kod, ad) in sekmeler)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: kod == _period,
                    label: ad,
                    excludeSemantics: true,
                    child: GestureDetector(
                      key: Key('gorev-sekme-$kod'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _period = kod),
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(17 * k),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: kod == _period
                                ? const [Color(0xFF7CF45A), Color(0xFF14A82C)]
                                : const [Color(0xFF5D33C4), Color(0xFF3A1E8C)],
                          ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(ad, style: V21Type.title(17 * k, shadows: V21Type.inkShadow(k * 0.8))),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: 8 * k),
        if (liste.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 20 * k),
            child: Text(
              'Bu bölümde görev yok.'.tr,
              textAlign: TextAlign.center,
              style: V21Type.label(13 * k, weight: FontWeight.w700, color: V21Colors.textDim),
            ),
          )
        else
          for (final m in liste) ...[V21MissionRow(mission: m, scale: k), SizedBox(height: 9 * k)],
      ],
    );
  }
}

/// Görev satırı (sezon sayfası ve geniş ekranda ana sayfa)
class V21MissionRow extends StatelessWidget {
  final Mission mission;
  final double scale;
  const V21MissionRow({super.key, required this.mission, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final m = mission;
    final done = m.completed;
    final tag = switch (m.period) {
      'weekly' => 'HAFTALIK'.tr,
      'season' => 'SEZON'.tr,
      _ => 'GÜNLÜK'.tr,
    };
    return Semantics(
      label: '{tag} görev: {title}, {progress} / {target}, {p}'.trArgs({
        'tag': tag,
        'title': m.title,
        'progress': m.progress,
        'target': m.target,
        'p': done ? 'tamamlandı, {xp} XP alındı'.trArgs({'xp': m.xp}) : '{xp} XP ödül'.trArgs({'xp': m.xp}),
      }),
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.fromLTRB(11 * k, 1 * k, 8 * k, 6 * k),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16 * k),
          border: Border.all(color: const Color(0xFF14083A), width: 2.5 * k),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF4C27AE), Color(0xFF2C1576)],
          ),
          boxShadow: [BoxShadow(color: const Color(0x66000000), offset: Offset(0, 2 * k))],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    V21Format.upper(m.title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: V21Type.title(17.5 * k, height: 1.25, shadows: V21Type.inkShadow(k)),
                  ),
                  SizedBox(height: 2 * k),
                  V21ProgressBar(value: m.ratio, height: 13 * k, trackColor: const Color(0xFF1A0C4A)),
                ],
              ),
            ),
            SizedBox(width: 12 * k),
            // Durum rozeti (düğme değil): XP sunucuda otomatik verilir
            Container(
              width: 77 * k,
              height: 35 * k,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12 * k),
                border: Border.all(color: const Color(0xFF4A2400), width: 2 * k),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: done
                      ? const [Color(0xFFA4FF9C), Color(0xFF16B03D)]
                      : const [Color(0xFFFFE45C), Color(0xFFFFA208)],
                ),
                boxShadow: [BoxShadow(color: const Color(0xFF8A4A00), offset: Offset(0, 2 * k))],
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6 * k),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (done) ...[
                        Icon(Icons.check_rounded, size: 17 * k, color: Colors.white),
                        SizedBox(width: 2 * k),
                      ],
                      Text(
                        done ? 'ALINDI'.tr : '+{p} XP'.trArgs({'p': V21Format.thousands(m.xp)}),
                        style: V21Type.title(
                          17 * k,
                          color: done ? Colors.white : const Color(0xFF3A1A00),
                          shadows: done ? V21Type.inkShadow(k * 0.7) : const [],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Yolda bekleyen büyük ödüller: kozmetik, avatar, altın ve efsane sandık.
/// Sıradan altın ödülleri yolda zaten görünür; burada yalnız hedef olanlar.
List<({int tier, bool premium, SeasonReward reward})> v21BigRewards(SeasonOverview s, {int limit = 8}) {
  bool big(SeasonReward r) =>
      r.isCosmetic || r.bonusAvatar != null || (r.isChest && (r.chestType == 'gold' || r.chestType == 'legend'));
  return [
    for (final t in s.tiers)
      if (t.tier > s.tier) ...[
        if (big(t.free)) (tier: t.tier, premium: false, reward: t.free),
        if (big(t.premium)) (tier: t.tier, premium: true, reward: t.premium),
      ],
  ].take(limit).toList();
}

class _BigRewards extends StatelessWidget {
  final SeasonOverview s;
  final double scale;
  const _BigRewards({required this.s, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final list = v21BigRewards(s);
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const Key('buyuk-oduller'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: 6 * k),
        Text('SIRADAKİ BÜYÜK ÖDÜLLER'.tr, style: V21Type.title(24 * k, height: 1.2, shadows: V21Type.inkShadow(k))),
        SizedBox(height: 6 * k),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (final (i, r) in list.indexed) ...[if (i > 0) SizedBox(width: 8 * k), _BigReward(r: r, s: s, scale: k)],
            ],
          ),
        ),
        SizedBox(height: 14 * k),
      ],
    );
  }
}

class _BigReward extends StatelessWidget {
  final ({int tier, bool premium, SeasonReward reward}) r;
  final SeasonOverview s;
  final double scale;
  const _BigReward({required this.r, required this.s, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final yol = r.premium ? 'PREMIUM'.tr : 'ÜCRETSİZ'.tr;
    final kademe = 'KADEME {n}'.trArgs({'n': r.tier});
    final xp = '{n} XP kaldı'.trArgs({'n': V21Format.thousands(r.tier * s.xpPerTier - s.xp)});
    final ad = rewardLabel(r.reward);
    return Semantics(
      label: '$kademe, $yol: $ad. $xp',
      excludeSemantics: true,
      child: Container(
        width: 124 * k,
        padding: EdgeInsets.fromLTRB(8 * k, 8 * k, 8 * k, 10 * k),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16 * k),
          border: Border.all(color: r.premium ? const Color(0xFFFFC832) : V21Colors.ink, width: 3 * k),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF4A2BA8), Color(0xFF2A1470)],
          ),
        ),
        child: Column(
          children: [
            V21Tag(
              text: yol,
              background: r.premium ? const Color(0xFFFFD84A) : V21Colors.success,
              foreground: r.premium ? const Color(0xFF5A2A00) : Colors.white,
              scale: k,
              fontSize: 10,
            ),
            SizedBox(height: 8 * k),
            SizedBox(height: 66 * k, child: Center(child: _RewardIcon(r.reward, size: 58 * k))),
            SizedBox(height: 6 * k),
            SizedBox(
              height: 32 * k,
              child: Center(
                child: Text(
                  ad,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: V21Type.label(12 * k, weight: FontWeight.w800, height: 1.2),
                ),
              ),
            ),
            SizedBox(height: 4 * k),
            FittedBox(fit: BoxFit.scaleDown, child: Text(kademe, style: V21Type.title(18 * k, color: V21Colors.goldTop))),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(xp, style: V21Type.label(11 * k, weight: FontWeight.w700, color: V21Colors.textMuted)),
            ),
          ],
        ),
      ),
    );
  }
}

/// XP'nin kazanıldığı yer ve sezon ödüllerinin durduğu sayfa
class _SeasonLinks extends StatelessWidget {
  final double scale;
  const _SeasonLinks({required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return Row(
      children: [
        Expanded(
          child: V21EventCard(
            key: const Key('sezon-mac'),
            title: 'MAÇ OYNA'.tr,
            tag: 'SEZON XP'.tr,
            line: 'Dereceli maçlar seni sıradaki kademeye taşır.'.tr,
            icon: Icons.sports_soccer_rounded,
            top: V21Colors.goldTop,
            bottom: const Color(0xFFD06A00),
            scale: k,
            onTap: () => context.go(AppRoutes.matchmaking),
          ),
        ),
        SizedBox(width: 8 * k),
        Expanded(
          child: V21EventCard(
            key: const Key('sezon-sandiklar'),
            title: 'SANDIKLAR'.tr,
            tag: 'ÖDÜLLERİN'.tr,
            line: 'Kazandığın sandıkları burada aç.'.tr,
            icon: Icons.inventory_2_rounded,
            top: const Color(0xFFC68BFF),
            bottom: const Color(0xFF6B35C9),
            scale: k,
            onTap: () => context.push(AppRoutes.chests),
          ),
        ),
      ],
    );
  }
}
