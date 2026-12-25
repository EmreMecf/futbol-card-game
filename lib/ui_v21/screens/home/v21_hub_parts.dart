import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/period_ticker.dart';
import '../../../core/utils/result.dart';
import '../../../features/cup/weekend_cup.dart';
import '../../../features/events/daily_match.dart';
import '../../../features/events/match_series.dart';
import '../../../features/hub/arena_hub.dart';
import '../../../features/social/social_api.dart';
import '../../ui_v21.dart';
import '../events/v21_event_card.dart';
import '../events/v21_match_series_screen.dart' show V21SeriesCard;
import '../events/v21_mode_sheet.dart';
import '../season/v21_season_screen.dart' show V21MissionRow;

/// 106: yeni düzenin ana sayfa parçaları (`arena_hub_v1`).

/// Oynanabilir etkinlikler ve onları yenileyen işlev
/// [loading]: ilk cevabı beklenen var. [failed]: hiç okunamayan var; kapalı
/// etkinlik bu ikisinden de farklıdır ve yer kaplamaz.
typedef HubEvents = ({
  DailyMatchState daily,
  MatchSeriesState series,
  CupState cup,
  bool loading,
  bool failed,
  Future<void> Function() reload,
  Future<void> Function() retry,
});

/// Oynanabilir etkinliklerin durumunu okur; ana sayfaya her dönüşte yeniler.
class V21HubEvents extends StatefulWidget {
  final Widget Function(BuildContext context, HubEvents events) builder;
  const V21HubEvents({super.key, required this.builder});

  @override
  State<V21HubEvents> createState() => _V21HubEventsState();
}

class _V21HubEventsState extends State<V21HubEvents> with PeriodTicker {
  DailyMatchState _daily = const DailyMatchState();
  CupState _cup = const CupState();
  MatchSeriesState _series = const MatchSeriesState();

  /// İlk cevabı beklenen, hiç okunamayan ve en az bir kez okunan etkinlikler
  late final Set<String> _waiting = getIt.isRegistered<ApiClient>() ? {'daily', 'cup', 'series'} : {};
  final Set<String> _failed = {};
  final Set<String> _known = {};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  Duration? get periodLeft => [_daily.periodLeft, _series.periodLeft, _cup.periodLeft].nonNulls.fold<Duration?>(null, (a, b) => a == null || b < a ? b : a);

  @override
  Future<void> refreshPeriod() => _load();

  /// Her etkinlik kendi cevabı gelince çizilir: biri gecikirse ötekiler beklemez.
  Future<void> _load() async {
    unawaited(_loadRequests());
    if (!getIt.isRegistered<ApiClient>()) return;
    final api = getIt<ApiClient>();
    Future<void> one<T>(String name, Future<T> Function() read, void Function(T) save) async {
      final r = await Result.guard(read);
      if (!mounted) return;
      setState(() {
        _waiting.remove(name);
        final v = r.dataOrNull;
        // Bir kez okunan durum, sonraki hatada ekranda kalır
        if (v == null) {
          if (!_known.contains(name)) _failed.add(name);
          return;
        }
        _known.add(name);
        _failed.remove(name);
        save(v);
      });
    }

    await Future.wait([
      one('daily', DailyMatchApi(api).state, (v) => _daily = v),
      one('cup', CupApi(api).state, (v) => _cup = v),
      one('series', MatchSeriesApi(api).state, (v) => _series = v),
    ]);
  }

  /// Hata satırından yeniden deneme: beklerken satır yerine iskelet görünür
  Future<void> _retry() {
    setState(() {
      _waiting.addAll(_failed);
      _failed.clear();
    });
    return _load();
  }

  /// SOSYAL sekmesinin rozeti
  Future<void> _loadRequests() async {
    if (!getIt.isRegistered<SocialApi>()) return;
    final l = (await Result.guard(getIt<SocialApi>().friends)).dataOrNull;
    if (l != null) ArenaHub.socialBadge.value = l.incoming.length;
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, (
    daily: _daily,
    series: _series,
    cup: _cup,
    loading: _waiting.isNotEmpty,
    failed: _failed.isNotEmpty,
    reload: _load,
    retry: _retry,
  ));
}

/// Bugün oynanabilecek etkinlikler: bir tane geniş, iki tane yan yana,
/// üç tane yana kaydırılır (üçüncünün ucu görünür).
/// Hiçbiri açık değilse yer kaplamaz; okunurken iskelet, okunamazsa yeniden
/// deneme satırı görünür.
class V21HubEventRow extends StatelessWidget {
  final HubEvents events;
  final double scale;

  /// Geniş ekranın yan sütununda alt alta (fareyle yana kaydırmak gerekmez)
  final bool stacked;
  const V21HubEventRow({super.key, required this.events, required this.scale, this.stacked = false});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final (:daily, :series, :cup, :loading, :failed, :reload, :retry) = events;
    Future<void> open(String route) async {
      await context.push(route);
      await reload();
    }

    final cupVisible = cup.open && (cup.live || cup.matchId != null);
    final three = !stacked && daily.open && series.open && cupVisible;
    // Dar afişte satır iki sıraya iner: 66'da yazı dörtte bir küçülüyordu
    final double height = stacked ? 78 : (three ? 84 : 66);
    final cards = [
      if (daily.open)
        V21EventCard(
          key: const Key('etkinlik-gunun-maci'),
          title: daily.mode!.title,
          tag: daily.wonToday
              // Adı yazar ki öteki etkinliğin galibiyeti sanılmasın; dar afişte tik yeter
              ? (three ? 'GÜNÜN MAÇI'.tr : '${'GÜNÜN MAÇI'.tr} · ${'KAZANILDI'.tr}')
              // Üç dar afişte uzun etiket sığmaz; ödül etkinlik sayfasında yazar
              : daily.rewardCoins > 0 && !three
              ? '{t} · {n} ALTIN'.trArgs({'t': 'GÜNÜN MAÇI'.tr, 'n': daily.rewardCoins})
              : 'GÜNÜN MAÇI'.tr,
          line: dailyLine(daily),
          icon: daily.mode!.icon,
          top: daily.mode!.top,
          bottom: daily.mode!.bottom,
          cards: daily.topCards,
          done: daily.wonToday,
          scale: k,
          height: height,
          onTap: () => open(AppRoutes.dailyMatch),
        ),
      if (series.open)
        V21SeriesCard(key: const Key('etkinlik-seri'), state: series, scale: k, height: height, onTap: () => open(AppRoutes.matchSeries)),
      if (cupVisible)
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
          height: height,
          onTap: () => open(AppRoutes.weekendCup),
        ),
    ];
    final retryRow = failed ? _EventsFailed(scale: k, onRetry: retry) : null;
    if (cards.isEmpty) {
      if (retryRow != null) return Padding(padding: EdgeInsets.symmetric(vertical: 8 * k), child: retryRow);
      return loading ? _EventsSkeleton(scale: k, height: height) : const SizedBox.shrink();
    }
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final c in [...cards, ?retryRow]) ...[c, SizedBox(height: 10 * k)],
        ],
      );
    }
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 8 * k),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (cards.length < 3)
            Row(
              children: [
                for (final (i, c) in cards.indexed) ...[if (i > 0) SizedBox(width: 8 * k), Expanded(child: c)],
              ],
            )
          else
            V21EventStrip(scale: k, children: cards),
          if (retryRow != null) ...[SizedBox(height: 6 * k), retryRow],
        ],
      ),
    );
  }
}

/// Üç ve daha fazla afiş: yana kaydırılır. Görünmeyen afişin olduğu kenarda
/// ok durur; dokununca ya da klavyeyle o yana kayar.
class V21EventStrip extends StatefulWidget {
  final double scale;
  final List<Widget> children;
  const V21EventStrip({super.key, required this.scale, required this.children});

  @override
  State<V21EventStrip> createState() => _V21EventStripState();
}

class _V21EventStripState extends State<V21EventStrip> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _move(double by) {
    final to = (_scroll.offset + by).clamp(0.0, _scroll.position.maxScrollExtent);
    V21Motion.reduced(context)
        ? _scroll.jumpTo(to)
        : unawaited(_scroll.animateTo(to, duration: const Duration(milliseconds: 250), curve: Curves.easeOut));
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.scale;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth * 0.44;
        final step = w + 8 * k;
        final extent = widget.children.length * step - 8 * k - box.maxWidth;
        Widget arrow(bool right) => Positioned(
          right: right ? 0 : null,
          left: right ? null : 0,
          top: 0,
          bottom: 0,
          child: Center(
            child: Semantics(
              button: true,
              label: right ? 'Sonraki etkinlikler'.tr : 'Önceki etkinlikler'.tr,
              child: V21Tap(
                key: Key(right ? 'etkinlik-ileri' : 'etkinlik-geri'),
                behavior: HitTestBehavior.opaque,
                onTap: () => _move(right ? step : -step),
                child: Container(
                  width: 30 * k,
                  height: 48 * k,
                  decoration: BoxDecoration(
                    color: const Color(0xE61B0E3A),
                    borderRadius: BorderRadius.circular(10 * k),
                    border: Border.all(color: V21Colors.goldTop, width: 2 * k),
                  ),
                  child: Icon(right ? Icons.chevron_right_rounded : Icons.chevron_left_rounded, size: 24 * k, color: Colors.white),
                ),
              ),
            ),
          ),
        );
        return Stack(
          children: [
            SingleChildScrollView(
              key: const Key('etkinlik-seridi'),
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (i, c) in widget.children.indexed) ...[if (i > 0) SizedBox(width: 8 * k), SizedBox(width: w, child: c)],
                ],
              ),
            ),
            Positioned.fill(
              child: ListenableBuilder(
                listenable: _scroll,
                builder: (context, _) {
                  final at = _scroll.hasClients ? _scroll.offset : 0.0;
                  return Stack(children: [if (at > 4) arrow(false), if (at < extent - 4) arrow(true)]);
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Etkinliklerin ilk cevabı beklenirken
class _EventsSkeleton extends StatelessWidget {
  final double scale;
  final double height;
  const _EventsSkeleton({required this.scale, required this.height});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Etkinlikler yükleniyor'.tr,
    child: Container(
      key: const Key('etkinlik-yukleniyor'),
      margin: EdgeInsets.symmetric(vertical: 8 * scale),
      height: height * scale,
      decoration: BoxDecoration(
        color: const Color(0x331B0E3A),
        borderRadius: BorderRadius.circular(14 * scale),
        border: Border.all(color: const Color(0x55FFFFFF), width: 1.5 * scale),
      ),
    ),
  );
}

/// Etkinlikler okunamadı: kapalı sanılmasın, yeniden denenebilsin
class _EventsFailed extends StatelessWidget {
  final double scale;
  final VoidCallback onRetry;
  const _EventsFailed({required this.scale, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return Semantics(
      button: true,
      child: V21Tap(
        key: const Key('etkinlik-hata'),
        onTap: onRetry,
        behavior: HitTestBehavior.opaque,
        child: Container(
          constraints: BoxConstraints(minHeight: 44 * k),
          padding: EdgeInsets.symmetric(horizontal: 12 * k, vertical: 6 * k),
          decoration: BoxDecoration(
            color: const Color(0xCC1B0E3A),
            borderRadius: BorderRadius.circular(12 * k),
            border: Border.all(color: V21Colors.navLine, width: 2 * k),
          ),
          child: Row(
            children: [
              Icon(Icons.refresh_rounded, size: 20 * k, color: V21Colors.goldTop),
              SizedBox(width: 8 * k),
              Expanded(
                child: Text(
                  'Bazı etkinlikler yüklenemedi. Yeniden denemek için dokun.'.tr,
                  maxLines: 2,
                  style: V21Type.label(12 * k, weight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Geniş ekranın yan sütunundaki günlük görevler. Görev yoksa yer kaplamaz.
class V21HubMissions extends StatelessWidget {
  final List<Mission> missions;
  final double scale;
  const V21HubMissions({super.key, required this.missions, required this.scale});

  @override
  Widget build(BuildContext context) {
    if (missions.isEmpty) return const SizedBox.shrink();
    final k = scale;
    return Column(
      key: const Key('ana-gorevler'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V21SectionTitle('GÜNLÜK GÖREVLER'.tr, scale: k),
        for (final m in missions.take(3)) ...[
          V21Tap(
            onTap: () => context.go(AppRoutes.season),
            child: V21MissionRow(mission: m, scale: k),
          ),
          SizedBox(height: 8 * k),
        ],
      ],
    );
  }
}

/// [KADRO] [ MAÇA BAŞLA ] [MODLAR]
class V21HubPlayRow extends StatelessWidget {
  final Widget play;
  final HubEvents events;
  final double scale;
  const V21HubPlayRow({
    super.key,
    required this.play,
    required this.events,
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
            await showModeSheet(context, daily: events.daily, cup: events.cup, series: events.series);
            await events.reload();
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
