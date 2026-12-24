import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/result.dart';
import '../../../features/tournament/tactic_tournament.dart';
import 'v21_home_strip.dart';

/// 105: haftalık taktik turnuvası şeridi (Sıralama; günlük soru dizisi
/// bitince ana sayfa). Kapalıyken ya da sunucu eskiyse hiç yer kaplamaz.
class V21TournamentStrip extends StatefulWidget {
  final double scale;
  final double? sidePadding;

  /// Görünürken altında boşluk bırakır
  final bool gapBelow;

  /// Yalnız testler
  @visibleForTesting
  final TournamentApi? debugApi;
  const V21TournamentStrip({super.key, required this.scale, this.sidePadding, this.gapBelow = false, this.debugApi});

  @override
  State<V21TournamentStrip> createState() => _V21TournamentStripState();
}

class _V21TournamentStripState extends State<V21TournamentStrip> with WidgetsBindingObserver {
  TournamentState _s = const TournamentState();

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

  /// Hafta, uygulama arka plandayken değişebilir.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load() async {
    final api = widget.debugApi ?? (getIt.isRegistered<ApiClient>() ? TournamentApi(getIt<ApiClient>()) : null);
    if (api == null) return;
    final s = (await Result.guard(api.state)).dataOrNull;
    if (mounted && s != null) setState(() => _s = s);
  }

  Future<void> _open() async {
    await context.push(AppRoutes.tournament);
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (!s.open) return const SizedBox.shrink();
    final k = widget.scale;
    return Padding(
      padding: EdgeInsets.only(bottom: widget.gapBelow ? 12 * k : 0),
      child: V21HomeStrip(
        scale: k,
        sidePadding: widget.sidePadding,
        icon: Icons.leaderboard_rounded,
        title: 'TAKTİK TURNUVASI · {n}/{t}'.trArgs({'n': s.answered, 't': s.total}),
        line: s.finished
            ? 'Tamamladın. Sonuçlara {k} var'.trArgs({'k': s.timeLeft})
            : 'On soru, tek hak. Kalan: {k}'.trArgs({'k': s.timeLeft}),
        buttonKey: const Key('turnuva-ac'),
        buttonLabel: s.finished ? null : 'KATIL'.tr,
        semanticsLabel: 'Taktik turnuvasını aç'.tr,
        onPressed: _open,
      ),
    );
  }
}
