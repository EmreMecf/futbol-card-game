import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/result.dart';
import '../../../features/events/daily_match.dart';
import '../../../features/events/match_series.dart';
import '../../ui_v21.dart';

/// Sonuç ekranında sıradaki hedef: bugünkü Günün Maçı, yoksa serinin kalanı,
/// yoksa yarının kuralı. Bilgi gelmezse yer kaplamaz.
class V21NextGoal extends StatefulWidget {
  final double scale;
  final void Function(String route) onOpen;
  const V21NextGoal({super.key, required this.scale, required this.onOpen});

  @override
  State<V21NextGoal> createState() => _V21NextGoalState();
}

class _V21NextGoalState extends State<V21NextGoal> {
  DailyMatchState? _daily;
  MatchSeriesState? _series;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!getIt.isRegistered<ApiClient>()) return;
    final api = getIt<ApiClient>();
    final (d, s) = await (Result.guard(DailyMatchApi(api).state), Result.guard(MatchSeriesApi(api).state)).wait;
    if (!mounted) return;
    setState(() {
      _daily = d.dataOrNull;
      _series = s.dataOrNull;
    });
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.scale;
    final d = _daily, s = _series;
    final (String, String, String?)? goal;
    if (d != null && d.open && !d.wonToday) {
      goal = ('GÜNÜN MAÇI'.tr, '{m}. Enerji istemez, puanın değişmez.'.trArgs({'m': d.mode!.title}), AppRoutes.dailyMatch);
    } else if (s != null && s.open && !s.completed) {
      goal = ('MAÇ SERİSİ'.tr, 'Bu hafta {n}/{m} maç oynadın.'.trArgs({'n': s.played, 'm': s.total}), AppRoutes.matchSeries);
    } else if (d != null && d.open && d.week.length == 7 && d.week[d.weekday % 7] != null) {
      goal = ('YARIN'.tr, 'Yeni Günün Maçı: {m}'.trArgs({'m': d.week[d.weekday % 7]!.title}), null);
    } else {
      goal = null;
    }
    if (goal == null) return const SizedBox.shrink();
    final (title, line, route) = goal;
    final panel = V21GamePanel(
      scale: k,
      padding: EdgeInsets.symmetric(horizontal: 12 * k, vertical: 10 * k),
      child: Row(
        children: [
          Icon(Icons.flag_rounded, size: 30 * k, color: V21Colors.goldTop),
          SizedBox(width: 10 * k),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SIRADAKİ HEDEF · {t}'.trArgs({'t': title}), style: V21Type.label(12 * k, weight: FontWeight.w900, color: V21Colors.goldTop)),
                Text(line, style: V21Type.label(13 * k, weight: FontWeight.w800)),
              ],
            ),
          ),
          if (route != null) Icon(Icons.chevron_right_rounded, size: 28 * k, color: Colors.white),
        ],
      ),
    );
    return Padding(
      padding: EdgeInsets.only(top: 12 * k),
      child: route == null
          ? KeyedSubtree(key: const Key('siradaki-hedef'), child: panel)
          : Semantics(button: true, child: V21Tap(key: const Key('siradaki-hedef'), onTap: () => widget.onOpen(route), child: panel)),
    );
  }
}
