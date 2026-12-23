import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/result.dart';
import '../../../features/cup/weekend_cup.dart';
import 'v21_home_strip.dart';

/// 100: ana sayfada hafta sonu etkinliği. Hafta içinde (yarım maç yoksa),
/// anahtar kapalıyken ya da sunucu eskiyse hiç yer kaplamaz.
class V21CupStrip extends StatefulWidget {
  final double scale;
  final double? sidePadding;

  /// Yalnız testler
  @visibleForTesting
  final CupApi? debugApi;
  const V21CupStrip({super.key, required this.scale, this.sidePadding, this.debugApi});

  @override
  State<V21CupStrip> createState() => _V21CupStripState();
}

class _V21CupStripState extends State<V21CupStrip> with WidgetsBindingObserver {
  CupState _s = const CupState();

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

  /// Etkinlik, uygulama arka plandayken başlayabilir ya da bitebilir.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load() async {
    final api = widget.debugApi ?? (getIt.isRegistered<ApiClient>() ? CupApi(getIt<ApiClient>()) : null);
    if (api == null) return;
    final s = (await Result.guard(api.state)).dataOrNull;
    if (mounted && s != null) setState(() => _s = s);
  }

  Future<void> _open() async {
    await context.push(AppRoutes.weekendCup);
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (!s.open || (!s.live && s.matchId == null)) return const SizedBox.shrink();
    return V21HomeStrip(
      scale: widget.scale,
      sidePadding: widget.sidePadding,
      icon: Icons.emoji_events_rounded,
      title: 'BRONZ KUPASI · {n}/{t}'.trArgs({'n': s.stageWon, 't': s.stages}),
      line: s.matchId != null
          ? 'Yarım kalan maçın var'.tr
          : s.completed
          ? 'Bu hafta sonunu tamamladın'.tr
          : 'Hazır kartlarla oyna. Kalan: {k}'.trArgs({'k': s.timeLeft}),
      buttonKey: const Key('kupa-ac'),
      buttonLabel: s.completed ? null : 'OYNA'.tr,
      semanticsLabel: 'Bronz Kupası etkinliğini aç'.tr,
      onPressed: _open,
    );
  }
}
