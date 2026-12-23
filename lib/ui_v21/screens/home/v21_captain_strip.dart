import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/result.dart';
import '../../../features/captain/captain_question.dart';
import '../../ui_v21.dart';

/// 098: ana sayfada günün taktik sorusu. Anahtar kapalıysa, oyuncu henüz maç
/// oynamadıysa, dizi bittiyse ya da sunucu eskiyse hiç yer kaplamaz.
class V21CaptainStrip extends StatefulWidget {
  final double scale;
  final double? sidePadding;

  /// Yalnız testler
  @visibleForTesting
  final CaptainApi? debugApi;
  const V21CaptainStrip({super.key, required this.scale, this.sidePadding, this.debugApi});

  @override
  State<V21CaptainStrip> createState() => _V21CaptainStripState();
}

class _V21CaptainStripState extends State<V21CaptainStrip> with WidgetsBindingObserver {
  CaptainState _s = const CaptainState();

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
    if (mounted && s != null) setState(() => _s = s);
  }

  Future<void> _openQuestion() async {
    await context.push(AppRoutes.captainQuestion);
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (!s.open) return const SizedBox.shrink();
    final k = widget.scale;
    final side = widget.sidePadding ?? V21Metrics.primaryButtonSide * k;
    final title = 'KAPTANIN HAMLESİ · {n}/{t}'.trArgs({'n': s.played, 't': s.length});
    final line = !s.answered
        ? 'Günün taktik sorusu hazır'.tr
        : s.finished
        ? 'Dizi bitti: {n}/{t} soruyu ilk denemede bildin.'.trArgs({'n': s.firstCorrect, 't': s.length})
        : s.solved
        ? 'Bugün çözdün. Yarın yeni soru var.'.tr
        : 'Bugün yanıtladın. Tekrar deneyebilirsin.'.tr;
    return Padding(
      padding: EdgeInsets.fromLTRB(side, 6 * k, side, 0),
      child: V21GamePanel(
        style: V21PanelStyle.slot,
        scale: k,
        padding: EdgeInsets.symmetric(horizontal: 10 * k, vertical: 6 * k),
        child: Row(
          children: [
            Icon(Icons.psychology_alt_rounded, size: 22 * k, color: V21Colors.goldTop),
            SizedBox(width: 8 * k),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: V21Type.label(12 * k)),
                  Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: V21Type.label(10 * k, color: V21Colors.textMuted)),
                ],
              ),
            ),
            if (!s.solved) ...[
              SizedBox(width: 8 * k),
              SizedBox(
                width: 72 * k,
                child: V21GameButton(
                  key: const Key('kaptan-ac'),
                  label: 'ÇÖZ'.tr,
                  tone: V21ButtonTone.blue,
                  size: V21ButtonSize.small,
                  scale: k,
                  semanticsLabel: 'Kaptanın Hamlesi sorusunu aç'.tr,
                  onPressed: _openQuestion,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
