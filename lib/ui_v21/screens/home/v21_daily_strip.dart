import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/utils/period_ticker.dart';
import '../../../features/daily/domain/daily_texts.dart';
import '../../../features/daily/presentation/daily_chest_state.dart';
import '../../../shared/widgets/error_snackbar.dart';
import '../../ui_v21.dart';
import '../../../core/l10n/app_language.dart';

/// Şeridin iki satırı (test edilebilsin diye ayrı).
(String, String) v21DailyLines(DailyStatus d, {Duration? next}) {
  final sandik = DailyPanelTexts.sandikAdi(d.chestType);
  final seri = d.streak > 0 ? ' · Seri {streak}'.trArgs({'streak': d.streak}) : '';
  return (
    d.claimedToday && next != null
        ? 'Yeni sandık {t} sonra{seri}'.trArgs({'t': V21Format.shortDuration(next.inSeconds), 'seri': seri})
        : d.claimedToday ? 'Sandık alındı{seri}'.trArgs({'seri': seri}) : '{sandik} sandık hazır{seri}'.trArgs({'sandik': sandik, 'seri': seri}),
    d.firstWinToday ? 'Günün ilk galibiyet bonusu alındı'.tr : 'Günün ilk galibiyeti: {firstWinMultiplier} kat XP'.trArgs({'firstWinMultiplier': d.firstWinMultiplier}),
  );
}

/// 044: V2.1 ANA SAYFA GÜNLÜK ŞERİDİ: ücretsiz günlük sandık ve ilk galibiyet
/// bonusu. Anahtar kapalıysa ya da servis yoksa hiç yer kaplamaz.
class V21DailyStrip extends StatefulWidget {
  final double scale;

  /// Yan boşluk (geniş yerleşimde sütun zaten dar: 0)
  final double? sidePadding;

  /// Yalnız testler: sunucuya gitmeden gösterilecek durum
  @visibleForTesting
  final DailyStatus? debugStatus;

  const V21DailyStrip({super.key, required this.scale, this.sidePadding, this.debugStatus});

  @override
  State<V21DailyStrip> createState() => _V21DailyStripState();
}

class _V21DailyStripState extends State<V21DailyStrip> with PeriodTicker, DailyChestState {
  @override
  void initState() {
    super.initState();
    dailyStatus = widget.debugStatus;
    if (widget.debugStatus == null) unawaited(refreshPeriod());
  }

  Future<void> _al() async {
    if (claiming) return;
    final tur = await claimDailyChest();
    if (!mounted) return;
    AppSnackBar.showInfo(
      context,
      tur == null
          ? 'Sandık alınamadı. Tekrar dene.'.tr
          : '{tur} sandığın Sandıklar bölümüne eklendi.'.trArgs({'tur': DailyPanelTexts.sandikAdi(tur)}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = dailyStatus;
    if (d == null || !d.enabled) return const SizedBox.shrink();
    final k = widget.scale;
    final (ust, alt) = v21DailyLines(d, next: nextChestIn);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        widget.sidePadding ?? V21Metrics.primaryButtonSide * k,
        8 * k,
        widget.sidePadding ?? V21Metrics.primaryButtonSide * k,
        0,
      ),
      child: V21GamePanel(
        style: V21PanelStyle.slot,
        scale: k,
        padding: EdgeInsets.symmetric(horizontal: 10 * k, vertical: 6 * k),
        child: Row(
          children: [
            Icon(Icons.card_giftcard_rounded, size: 22 * k, color: V21Colors.coin),
            SizedBox(width: 8 * k),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(ust, maxLines: 1, overflow: TextOverflow.ellipsis, style: V21Type.label(12 * k)),
                  Text(alt, maxLines: 1, overflow: TextOverflow.ellipsis, style: V21Type.label(10 * k, color: V21Colors.textMuted)),
                ],
              ),
            ),
            if (!d.claimedToday) ...[
              SizedBox(width: 8 * k),
              SizedBox(
                width: 72 * k,
                child: V21GameButton(
                  label: 'AL'.tr,
                  tone: V21ButtonTone.green,
                  size: V21ButtonSize.small,
                  scale: k,
                  semanticsLabel: 'Günlük sandığı al'.tr,
                  status: claiming ? V21ButtonStatus.disabled : V21ButtonStatus.normal,
                  onPressed: _al,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
