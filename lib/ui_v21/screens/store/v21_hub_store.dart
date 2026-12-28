import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart' show DailyStatus;

import '../../../core/l10n/app_language.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/period_ticker.dart';
import '../../../features/chests/domain/chest_texts.dart';
import '../../../features/daily/domain/daily_texts.dart';
import '../../../features/daily/presentation/daily_chest_state.dart';
import '../../../shared/widgets/error_snackbar.dart';
import '../../ui_v21.dart';
import '../events/v21_event_card.dart';
import '../monetization/v21_ad_widgets.dart';

/// 106: yeni düzenin mağaza parçaları (`arena_hub_v1`).
///
/// Mağaza tek uzun sayfadır; üstteki düğmeler bölüme kaydırır. Fiyat, ödül
/// ve satın alma kuralları değişmez: her bölüm eski mağazadaki servisini
/// kullanır.

/// Tek bölüm: [id] üstteki kısayolun anahtarıdır
class V21StoreSection {
  final String id;
  final String label;
  final IconData icon;
  final List<Widget> children;
  const V21StoreSection({required this.id, required this.label, required this.icon, required this.children});
}

/// Bölüm kısayolları + kaydırılan sayfa
class V21StoreSections extends StatefulWidget {
  final List<V21StoreSection> sections;
  final double scale;
  final Future<void> Function() onRefresh;
  const V21StoreSections({super.key, required this.sections, required this.scale, required this.onRefresh});

  @override
  State<V21StoreSections> createState() => _V21StoreSectionsState();
}

class _V21StoreSectionsState extends State<V21StoreSections> {
  final _keys = <String, GlobalKey>{};
  final _chips = <String, GlobalKey>{};
  final _scroll = ScrollController();
  final _viewport = GlobalKey();
  late String _current = widget.sections.first.id;

  /// Kısayola dokununca giden kaydırma sürerken seçim değişmez
  bool _jumping = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_track);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Ekranın üstündeki bölüm seçili görünür
  void _track() {
    if (_jumping) return;
    final view = _viewport.currentContext?.findRenderObject() as RenderBox?;
    if (view == null) return;
    var active = widget.sections.first.id;
    for (final s in widget.sections) {
      final box = _keys[s.id]?.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.localToGlobal(Offset.zero, ancestor: view).dy <= 60 * widget.scale) active = s.id;
    }
    // Sayfanın sonunda kalan kısa bölüm hiç üste gelemez
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 1) active = widget.sections.last.id;
    _select(active);
  }

  void _select(String id) {
    if (id == _current) return;
    setState(() => _current = id);
    final chip = _chips[id]?.currentContext;
    if (chip != null) unawaited(Scrollable.ensureVisible(chip, alignment: 0.5, duration: const Duration(milliseconds: 180)));
  }

  Future<void> _go(String id) async {
    final target = _keys[id]?.currentContext;
    if (target == null) return;
    _jumping = true;
    _select(id);
    await Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    _jumping = false;
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.scale;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 44 * k,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: 12 * k),
            child: Row(
              children: [
                for (final (i, s) in widget.sections.indexed) ...[
                  if (i > 0) SizedBox(width: 6 * k),
                  KeyedSubtree(
                    key: _chips.putIfAbsent(s.id, GlobalKey.new),
                    child: _Chip(
                      key: Key('bolum-${s.id}'),
                      label: s.label,
                      icon: s.icon,
                      selected: s.id == _current,
                      scale: k,
                      onTap: () => _go(s.id),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        SizedBox(height: 8 * k),
        Expanded(
          child: RefreshIndicator(
            color: V21Colors.goldTop,
            backgroundColor: V21Colors.panel,
            onRefresh: widget.onRefresh,
            child: SingleChildScrollView(
              key: _viewport,
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(12 * k, 0, 12 * k, 24 * k),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final s in widget.sections)
                    Padding(
                      key: _keys.putIfAbsent(s.id, GlobalKey.new),
                      padding: EdgeInsets.only(bottom: 16 * k),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Ribbon(s.label, icon: s.icon, scale: k),
                          SizedBox(height: 10 * k),
                          ...s.children,
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final double scale;
  final VoidCallback onTap;
  const _Chip({super.key, required this.label, required this.icon, required this.selected, required this.scale, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: V21Tap(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 40 * k,
          padding: EdgeInsets.symmetric(horizontal: 12 * k),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12 * k),
            border: Border.all(color: V21Colors.ink, width: 2.5 * k),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: selected
                  ? const [V21Colors.goldTop, V21Colors.goldBottom]
                  : const [V21Colors.panelHigh, V21Colors.panel],
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18 * k, color: Colors.white),
              SizedBox(width: 5 * k),
              Text(label, style: V21Type.title(16 * k, shadows: V21Type.inkShadow(k * 0.6))),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bölüm başlığı: sayfa boyunca ortalı renkli şerit
class _Ribbon extends StatelessWidget {
  final String text;
  final IconData icon;
  final double scale;
  const _Ribbon(this.text, {required this.icon, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return Semantics(
      header: true,
      label: text,
      excludeSemantics: true,
      child: Container(
        height: 38 * k,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10 * k),
          border: Border.all(color: V21Colors.ink, width: 2 * k),
          gradient: const LinearGradient(colors: [Color(0xFF2B4FC4), Color(0xFF7B4BE8), Color(0xFF2B4FC4)]),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20 * k, color: V21Colors.goldTop),
            SizedBox(width: 6 * k),
            Text(text, style: V21Type.title(21 * k, shadows: V21Type.inkShadow(k))),
          ],
        ),
      ),
    );
  }
}

/// GÜNLÜK bölümünün üç kutusu: ücretsiz günlük sandık, sandıklar, kart takası.
/// Günlük döngü kapalıysa ilk kutu çizilmez.
class V21StoreDailyRow extends StatefulWidget {
  final double scale;
  const V21StoreDailyRow({super.key, required this.scale});

  @override
  State<V21StoreDailyRow> createState() => _V21StoreDailyRowState();
}

class _V21StoreDailyRowState extends State<V21StoreDailyRow> with PeriodTicker, DailyChestState {
  @override
  void initState() {
    super.initState();
    unawaited(refreshPeriod());
  }

  Future<void> _claim() async {
    if (claiming) return;
    final type = await claimDailyChest();
    if (!mounted) return;
    AppSnackBar.showInfo(
      context,
      type == null
          ? 'Sandık alınamadı. Tekrar dene.'.tr
          : '{tur} sandığın Sandıklar bölümüne eklendi.'.trArgs({'tur': DailyPanelTexts.sandikAdi(type)}),
    );
  }

  /// [offer]: sayaç bitmeden reklamla açma; yoksa kutu "ALINDI" der
  Widget _dailyTile(DailyStatus d, {V21ChestAd? offer}) {
    // Seri günü alınan sandık gümüştür, reklamınki değil: kutu verileceği gösterir
    final type = offer?.chestType ?? d.chestType;
    final k = widget.scale;
    final reset = d.nextResetAt;
    return _Tile(
      key: const Key('magaza-gunluk-sandik'),
      title: '{sandik} SANDIK'.trArgs({'sandik': V21Format.upper(DailyPanelTexts.sandikAdi(type))}),
      line: 'Seri {streak}'.trArgs({'streak': d.streak}),
      countdown: d.claimedToday && reset != null
          ? V21Countdown(
              until: reset,
              onDone: () => unawaited(refreshPeriod()),
              style: V21Type.title(16 * k, color: V21Colors.goldTop),
            )
          : null,
      art: V21ChestArt.tier(type, width: 78 * k),
      button: !d.claimedToday
          ? 'ÜCRETSİZ'.tr
          : offer != null
          ? 'REKLAMLA AÇ'.tr
          : 'ALINDI'.tr,
      highlight: !d.claimedToday,
      status: claiming || (offer?.busy ?? false)
          ? V21ButtonStatus.loading
          : d.claimedToday && offer == null
          ? V21ButtonStatus.disabled
          : V21ButtonStatus.normal,
      scale: k,
      onPressed: d.claimedToday ? offer?.watch : _claim,
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.scale;
    final d = dailyStatus;
    final tiles = [
      if (d != null && d.enabled)
        // Alınınca kutu yeniden kurulur: reklam hakkı o anda sorulur
        d.claimedToday
            ? V21DailyChestAd(
                onRewarded: () => chestInventoryChanged.value++,
                builder: (_, offer) => _dailyTile(d, offer: offer),
              )
            : _dailyTile(d),
      _Tile(
        key: const Key('magaza-sandiklar'),
        title: 'SANDIKLAR'.tr,
        line: 'Aç ya da hızlandır'.tr,
        art: V21ChestArt(width: 78 * k, glowing: true),
        button: 'GİT'.tr,
        tone: V21ButtonTone.blue,
        scale: k,
        onPressed: () => context.push(AppRoutes.chests),
      ),
      _Tile(
        key: const Key('magaza-takas'),
        title: 'KART TAKASI'.tr,
        line: 'Fazla kartını değerlendir'.tr,
        art: V21CardStackIcon(size: 74 * k),
        button: 'GİT'.tr,
        tone: V21ButtonTone.blue,
        scale: k,
        onPressed: () => context.push(AppRoutes.sbc),
      ),
    ];
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, t) in tiles.indexed) ...[if (i > 0) SizedBox(width: 8 * k), Expanded(child: t)],
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final String title;
  final String line;

  /// Verilirse [line] yerine "Yeni sandık" ve sayaç yazar
  final Widget? countdown;
  final Widget art;
  final String button;
  final bool highlight;
  final V21ButtonTone tone;
  final V21ButtonStatus status;
  final double scale;
  final VoidCallback? onPressed;
  const _Tile({
    super.key,
    required this.title,
    required this.line,
    this.countdown,
    required this.art,
    required this.button,
    this.highlight = false,
    this.tone = V21ButtonTone.green,
    this.status = V21ButtonStatus.normal,
    required this.scale,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final label = Text(
      countdown == null ? line : 'Yeni sandık'.tr,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: V21Type.label(11 * k, weight: FontWeight.w700, color: V21Colors.textMuted),
    );
    return Container(
      padding: EdgeInsets.fromLTRB(6 * k, 8 * k, 6 * k, 8 * k),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16 * k),
        border: Border.all(color: highlight ? const Color(0xFFFFC832) : V21Colors.ink, width: 3 * k),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF4A2BA8), Color(0xFF2A1470)],
        ),
      ),
      child: Column(
        children: [
          SizedBox(height: 78 * k, child: Center(child: FittedBox(child: art))),
          SizedBox(height: 4 * k),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(title, maxLines: 1, style: V21Type.title(17 * k, shadows: V21Type.inkShadow(k * 0.7))),
          ),
          Expanded(
            child: Center(
              child: countdown == null
                  ? label
                  : Column(mainAxisSize: MainAxisSize.min, children: [label, ?countdown]),
            ),
          ),
          SizedBox(height: 6 * k),
          V21GameButton(label: button, tone: tone, size: V21ButtonSize.small, scale: k, status: status, onPressed: onPressed),
        ],
      ),
    );
  }
}

/// Mağazanın sonunda: ücretsiz elmas yolu ve sahip olunanlar
class V21StoreMore extends StatelessWidget {
  final double scale;
  const V21StoreMore({super.key, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return Row(
      children: [
        Expanded(
          child: V21EventCard(
            key: const Key('magaza-davet'),
            title: 'DAVET ET'.tr,
            tag: 'ÜCRETSİZ ELMAS'.tr,
            line: 'Arkadaşın katılsın, ikiniz de kazanın.'.tr,
            icon: Icons.card_giftcard_rounded,
            top: const Color(0xFF8BE97B),
            bottom: const Color(0xFF1C8E45),
            scale: k,
            onTap: () => context.push(AppRoutes.referral),
          ),
        ),
        SizedBox(width: 8 * k),
        Expanded(
          child: V21EventCard(
            key: const Key('magaza-envanter'),
            title: 'ENVANTER'.tr,
            tag: 'EŞYALARIM'.tr,
            line: 'Aldığın görünümleri burada giy.'.tr,
            icon: Icons.backpack_rounded,
            top: const Color(0xFFFFB36B),
            bottom: const Color(0xFFB4521A),
            scale: k,
            onTap: () => context.push(AppRoutes.inventory),
          ),
        ),
      ],
    );
  }
}
