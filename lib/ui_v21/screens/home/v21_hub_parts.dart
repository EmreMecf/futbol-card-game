import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/result.dart';
import '../../../features/cup/weekend_cup.dart';
import '../../../features/events/daily_match.dart';
import '../../../features/hub/arena_hub.dart';
import '../../../features/social/social_api.dart';
import '../../ui_v21.dart';
import '../events/v21_event_card.dart';
import '../events/v21_mode_sheet.dart';

/// 106: yeni düzenin ana sayfa parçaları (`arena_hub_v1`).

/// Oynanabilir etkinliklerin durumunu okur; ana sayfaya her dönüşte yeniler.
class V21HubEvents extends StatefulWidget {
  final Widget Function(BuildContext context, DailyMatchState daily, CupState cup, Future<void> Function() reload) builder;
  const V21HubEvents({super.key, required this.builder});

  @override
  State<V21HubEvents> createState() => _V21HubEventsState();
}

class _V21HubEventsState extends State<V21HubEvents> with WidgetsBindingObserver {
  DailyMatchState _daily = const DailyMatchState();
  CupState _cup = const CupState();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load() async {
    unawaited(_loadRequests());
    if (!getIt.isRegistered<ApiClient>()) return;
    final api = getIt<ApiClient>();
    final (d, c) = await (Result.guard(DailyMatchApi(api).state), Result.guard(CupApi(api).state)).wait;
    if (!mounted) return;
    setState(() {
      _daily = d.dataOrNull ?? _daily;
      _cup = c.dataOrNull ?? _cup;
    });
  }

  /// SOSYAL sekmesinin rozeti
  Future<void> _loadRequests() async {
    if (!getIt.isRegistered<SocialApi>()) return;
    final l = (await Result.guard(getIt<SocialApi>().friends)).dataOrNull;
    if (l != null) ArenaHub.socialBadge.value = l.incoming.length;
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _daily, _cup, _load);
}

/// Bugün oynanabilecek etkinlikler: bir tane geniş, iki tane yan yana.
/// Hiçbiri açık değilse yer kaplamaz.
class V21HubEventRow extends StatelessWidget {
  final DailyMatchState daily;
  final CupState cup;
  final Future<void> Function() reload;
  final double scale;
  const V21HubEventRow({super.key, required this.daily, required this.cup, required this.reload, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    Future<void> open(String route) async {
      await context.push(route);
      await reload();
    }

    final cards = [
      if (daily.open)
        V21EventCard(
          key: const Key('etkinlik-gunun-maci'),
          title: daily.mode!.title,
          tag: daily.wonToday
              ? 'KAZANILDI'.tr
              : daily.rewardCoins > 0
              ? '{t} · {n} ALTIN'.trArgs({'t': 'GÜNÜN MAÇI'.tr, 'n': daily.rewardCoins})
              : 'GÜNÜN MAÇI'.tr,
          line: dailyLine(daily),
          icon: daily.mode!.icon,
          top: daily.mode!.top,
          bottom: daily.mode!.bottom,
          cards: daily.topCards,
          done: daily.wonToday,
          scale: k,
          height: 66,
          onTap: () => open(AppRoutes.dailyMatch),
        ),
      if (cup.open && (cup.live || cup.matchId != null))
        V21EventCard(
          key: const Key('etkinlik-kupa'),
          title: 'BRONZ KUPASI'.tr,
          tag: '${'HAFTA SONU'.tr} · ${cup.stageWon}/${cup.stages}',
          line: cupLine(cup),
          icon: Icons.workspace_premium_rounded,
          top: const Color(0xFFE6A276),
          bottom: const Color(0xFF7A3E1E),
          cards: cup.cards.take(3).toList(),
          done: cup.completed,
          scale: k,
          height: 66,
          onTap: () => open(AppRoutes.weekendCup),
        ),
    ];
    if (cards.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 8 * k),
      child: Row(
        children: [
          for (final (i, c) in cards.indexed) ...[if (i > 0) SizedBox(width: 8 * k), Expanded(child: c)],
        ],
      ),
    );
  }
}

/// [KADRO] [ MAÇA BAŞLA ] [MODLAR]
class V21HubPlayRow extends StatelessWidget {
  final Widget play;
  final DailyMatchState daily;
  final CupState cup;
  final Future<void> Function() reload;
  final double scale;
  const V21HubPlayRow({
    super.key,
    required this.play,
    required this.daily,
    required this.cup,
    required this.reload,
    required this.scale,
  });

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return Row(
      children: [
        V21HubSquareButton(
          key: const Key('kisayol-kadro'),
          label: 'KADRO'.tr,
          icon: Icons.groups_rounded,
          top: const Color(0xFF6FE4FF),
          bottom: const Color(0xFF1F7EEB),
          scale: k,
          size: 62,
          onTap: () => context.go(AppRoutes.deck),
        ),
        SizedBox(width: 8 * k),
        Expanded(child: play),
        SizedBox(width: 8 * k),
        V21HubSquareButton(
          key: const Key('kisayol-modlar'),
          label: 'MODLAR'.tr,
          icon: Icons.sports_esports_rounded,
          top: const Color(0xFFC68BFF),
          bottom: const Color(0xFF6B35C9),
          scale: k,
          size: 62,
          onTap: () async {
            await showModeSheet(context, daily: daily, cup: cup);
            await reload();
          },
        ),
      ],
    );
  }
}

/// Maskotun iki yanındaki kısayollar: her bölüme ana sayfadan tek dokunuş
class V21HubShortcuts extends StatelessWidget {
  final double scale;
  const V21HubShortcuts({super.key, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return LayoutBuilder(
      // Kısa ekranda üçüncü sıra çizilmez: düğmeler parmakla basılamayacak kadar küçülmesin
      builder: (context, box) => _build(context, k, box.maxHeight < 196 * k ? 2 : 3),
    );
  }

  Widget _build(BuildContext context, double k, int visible) {
    Widget column(List<Widget> items, Alignment a) => Align(
      alignment: a,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: a,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, w) in items.take(visible).indexed) ...[if (i > 0) SizedBox(height: 8 * k), w],
          ],
        ),
      ),
    );
    Widget b(String key, String label, IconData icon, Color top, Color bottom, String route, {int badge = 0}) => V21HubSquareButton(
      key: Key(key),
      label: label,
      icon: icon,
      top: top,
      bottom: bottom,
      badge: badge,
      scale: k,
      onTap: () => context.push(route),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(10 * k, 8 * k, 10 * k, 6 * k),
      child: Stack(
        fit: StackFit.expand,
        children: [
          column([
            ValueListenableBuilder(
              valueListenable: ArenaHub.seasonBadge,
              builder: (context, n, _) => V21HubSquareButton(
                key: const Key('kisayol-gorevler'),
                label: 'GÖREVLER'.tr,
                icon: Icons.checklist_rounded,
                top: const Color(0xFF8BE97B),
                bottom: const Color(0xFF1C8E45),
                badge: n,
                scale: k,
                onTap: () => context.go(AppRoutes.season),
              ),
            ),
            b('kisayol-siralama', 'SIRALAMA'.tr, Icons.leaderboard_rounded, V21Colors.goldTop, const Color(0xFFD06A00), AppRoutes.leaderboard),
            b('kisayol-davet', 'DAVET ET'.tr, Icons.card_giftcard_rounded, const Color(0xFFC68BFF), const Color(0xFF6B35C9), AppRoutes.referral),
          ], Alignment.topLeft),
          column([
            b('kisayol-gelisim', 'GELİŞİM'.tr, Icons.trending_up_rounded, const Color(0xFFFF8A9B), const Color(0xFFC21F55), AppRoutes.progress),
            b('kisayol-takas', 'TAKAS'.tr, Icons.swap_horiz_rounded, const Color(0xFF6FE4FF), const Color(0xFF1F55D8), AppRoutes.sbc),
            b('kisayol-envanter', 'ENVANTER'.tr, Icons.backpack_rounded, const Color(0xFFFFB36B), const Color(0xFFB4521A), AppRoutes.inventory),
          ], Alignment.topRight),
        ],
      ),
    );
  }
}

/// Kare oyun düğmesi: simge, altında etiket, sağ üstte kırmızı sayı
class V21HubSquareButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color top;
  final Color bottom;
  final int badge;
  final double scale;
  final double size;
  final VoidCallback onTap;
  const V21HubSquareButton({
    super.key,
    required this.label,
    required this.icon,
    required this.top,
    required this.bottom,
    required this.onTap,
    this.badge = 0,
    this.scale = 1,
    this.size = 54,
  });

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final s = size * k;
    return Semantics(
      button: true,
      label: badge > 0 ? '$label ($badge)' : label,
      excludeSemantics: true,
      child: V21Tap(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: s,
              height: s * 1.08,
              padding: EdgeInsets.symmetric(horizontal: 3 * k, vertical: 3 * k),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14 * k),
                border: Border.all(color: V21Colors.ink, width: 2.5 * k),
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, bottom]),
                boxShadow: [BoxShadow(color: const Color(0x80000000), offset: Offset(0, 3 * k))],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Icon(icon, size: s * 0.52, color: Colors.white, shadows: V21Type.inkShadow(k * 0.6)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, maxLines: 1, style: V21Type.label(10.5 * k, weight: FontWeight.w900, shadows: V21Type.inkShadow(k * 0.5))),
                  ),
                ],
              ),
            ),
            if (badge > 0) Positioned(right: -5 * k, top: -5 * k, child: V21CountBadge(count: badge, scale: k)),
          ],
        ),
      ),
    );
  }
}
