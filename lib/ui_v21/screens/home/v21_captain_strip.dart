import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/result.dart';
import '../../../features/captain/captain_question.dart';
import 'v21_home_strip.dart';

/// 098: ana sayfada günün taktik sorusu. Anahtar kapalıysa, oyuncu henüz maç
/// oynamadıysa, dizi bittiyse ya da sunucu eskiyse hiç yer kaplamaz.
class V21CaptainStrip extends StatefulWidget {
  final double scale;
  final double? sidePadding;

  /// Yalnız testler
  @visibleForTesting
  final CaptainApi? debugApi;

  /// 105: günlük soru yokken (dizi bitti, kapalı) aynı yerde gösterilir;
  /// ana sayfada iki şerit birden durmaz.
  final Widget? whenClosed;
  const V21CaptainStrip({super.key, required this.scale, this.sidePadding, this.debugApi, this.whenClosed});

  @override
  State<V21CaptainStrip> createState() => _V21CaptainStripState();
}

class _V21CaptainStripState extends State<V21CaptainStrip> with WidgetsBindingObserver {
  CaptainState _s = const CaptainState();
  bool _loaded = false;

  CaptainApi? get _api =>
      widget.debugApi ?? (getIt.isRegistered<ApiClient>() ? CaptainApi(getIt<ApiClient>()) : null);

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

  /// Uygulama ertesi gün arka plandan dönebilir: günü sunucuya yeniden sor.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load() async {
    final api = _api;
    if (api == null) return;
    final s = (await Result.guard(api.state)).dataOrNull;
    if (mounted && s != null) {
      setState(() {
        _s = s;
        _loaded = true;
      });
    }
  }

  Future<void> _openQuestion() async {
    await context.push(AppRoutes.captainQuestion);
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (!s.open) return _loaded ? widget.whenClosed ?? const SizedBox.shrink() : const SizedBox.shrink();
    final k = widget.scale;
    final title = 'KAPTANIN HAMLESİ · {n}/{t}'.trArgs({'n': s.played, 't': s.length});
    final line = !s.answered
        ? 'Günün taktik sorusu hazır'.tr
        : s.finished
        ? 'Dizi bitti: {n}/{t} soruyu ilk denemede bildin.'.trArgs({'n': s.firstCorrect, 't': s.length})
        : s.solved
        ? 'Bugün çözdün. Yarın yeni soru var.'.tr
        : 'Bugün yanıtladın. Tekrar deneyebilirsin.'.tr;
    return V21HomeStrip(
      scale: k,
      sidePadding: widget.sidePadding,
      icon: Icons.psychology_alt_rounded,
      title: title,
      line: line,
      buttonKey: const Key('kaptan-ac'),
      buttonLabel: s.solved ? null : 'ÇÖZ'.tr,
      semanticsLabel: 'Kaptanın Hamlesi sorusunu aç'.tr,
      onPressed: _openQuestion,
    );
  }
}
