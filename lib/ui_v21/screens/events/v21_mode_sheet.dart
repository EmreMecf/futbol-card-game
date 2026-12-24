import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_language.dart';
import '../../../core/router/app_routes.dart';
import '../../../features/cup/weekend_cup.dart';
import '../../../features/events/daily_match.dart';
import '../../../features/events/match_series.dart';
import '../../ui_v21.dart';
import 'v21_event_card.dart';
import 'v21_match_series_screen.dart' show V21SeriesCard;

/// OYUN MODLARI: oynanabilecek her şey tek listede. Yalnız açık olan
/// etkinlikler görünür; seçince ilgili sayfaya gider.
Future<void> showModeSheet(BuildContext context, {
  required DailyMatchState daily,
  required CupState cup,
  required MatchSeriesState series,
}) async {
  final route = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => Theme(
      data: V21Theme.data(context),
      child: _Sheet(daily: daily, cup: cup, series: series),
    ),
  );
  if (route != null && context.mounted) await context.push(route);
}

/// Bronz Kupası'nın afiş satırı (ana sayfa ve mod listesi)
String cupLine(CupState s) => s.matchId != null
    ? 'Yarım kalan maçın var'.tr
    : s.completed
    ? 'Bu hafta sonunu tamamladın'.tr
    : s.live
    ? 'Üç bölümü geç, rozeti kazan.'.tr
    : 'Sıradaki etkinliğe {k} var'.trArgs({'k': s.timeLeft});

String dailyLine(DailyMatchState s) => s.matchId != null ? 'Yarım kalan maçın var'.tr : s.mode!.rule;

class _Sheet extends StatelessWidget {
  final DailyMatchState daily;
  final CupState cup;
  final MatchSeriesState series;
  const _Sheet({required this.daily, required this.cup, required this.series});

  @override
  Widget build(BuildContext context) {
    final k = V21Scale.of(context).s;
    void go(String r) => Navigator.of(context).pop(r);
    final gap = SizedBox(height: 10 * k);
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22 * k)),
        border: Border.all(color: V21Colors.navLine, width: 2.5 * k),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [V21Colors.panelHigh, V21Colors.floor],
        ),
      ),
      child: SafeArea(
        top: false,
        child: ListView(
          key: const Key('mod-listesi'),
          shrinkWrap: true,
          padding: EdgeInsets.fromLTRB(14 * k, 14 * k, 14 * k, 18 * k),
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('OYUN MODLARI'.tr, style: V21Type.title(28 * k, shadows: V21Type.inkShadow(k))),
                  ),
                ),
                V21IconPill(
                  key: const Key('mod-kapat'),
                  icon: Icons.close_rounded,
                  semanticsLabel: 'Kapat'.tr,
                  scale: k,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            gap,
            V21EventCard(
              key: const Key('mod-dereceli'),
              title: 'DERECELİ MAÇ'.tr,
              tag: 'KENDİ KADRONLA'.tr,
              line: 'Kendi kadronla oyna. Kupa, sandık ve altın kazan.'.tr,
              icon: Icons.emoji_events_rounded,
              top: V21Colors.goldTop,
              bottom: const Color(0xFFD06A00),
              scale: k,
              onTap: () => go(AppRoutes.matchmaking),
            ),
            if (daily.open) ...[
              gap,
              V21EventCard(
                key: const Key('mod-gunun-maci'),
                title: daily.mode!.title,
                tag: '${'GÜNÜN MAÇI'.tr} · ${daily.timeLeft}',
                line: dailyLine(daily),
                icon: daily.mode!.icon,
                top: daily.mode!.top,
                bottom: daily.mode!.bottom,
                cards: daily.topCards,
                done: daily.wonToday,
                scale: k,
                onTap: () => go(AppRoutes.dailyMatch),
              ),
            ],
            if (series.open) ...[
              gap,
              V21SeriesCard(key: const Key('mod-seri'), state: series, scale: k, onTap: () => go(AppRoutes.matchSeries)),
            ],
            if (cup.open) ...[
              gap,
              V21EventCard(
                key: const Key('mod-kupa'),
                title: 'BRONZ KUPASI'.tr,
                tag: '${'HAFTA SONU'.tr} · ${cup.stageWon}/${cup.stages}',
                line: cupLine(cup),
                icon: Icons.workspace_premium_rounded,
                top: const Color(0xFFE6A276),
                bottom: const Color(0xFF7A3E1E),
                cards: cup.live ? cup.cards.take(3).toList() : const [],
                done: cup.completed,
                scale: k,
                onTap: () => go(AppRoutes.weekendCup),
              ),
            ],
            gap,
            V21EventCard(
              key: const Key('mod-arkadas'),
              title: 'ARKADAŞ MAÇI'.tr,
              tag: 'ÖZEL ODA'.tr,
              line: 'Kod paylaş, birlikte oynayın. Puan ve ödül yok.'.tr,
              icon: Icons.group_rounded,
              top: const Color(0xFF6FE4FF),
              bottom: const Color(0xFF1F55D8),
              scale: k,
              onTap: () => go(AppRoutes.friends),
            ),
          ],
        ),
      ),
    );
  }
}
