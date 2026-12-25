import 'package:material_ui/material_ui.dart';

import '../../core/di/injection.dart';
import '../../core/l10n/app_language.dart';
import '../../ui_v21/ui_v21.dart';
import 'reminder_service.dart';

/// Sandık açılmaya başlayınca sorulur: oyuncunun haber istediği an budur.
Future<void> offerReminders(BuildContext context) async {
  if (!getIt.isRegistered<ReminderService>()) return;
  final service = getIt<ReminderService>();
  if (!service.shouldOffer) return;
  await service.markOffered();
  if (!context.mounted) return;
  final yes = await V21GameDialog.show<bool>(
    context,
    title: 'HABER VERELİM Mİ?'.tr,
    message: 'Sandığın hazır olunca telefonuna bildirim gelsin. Günde en fazla iki bildirim gelir; Ayarlar\'dan kapatabilirsin.'.tr,
    actions: [
      V21DialogAction('EVET, HABER VER'.tr, tone: V21ButtonTone.green, result: true),
      V21DialogAction('ŞİMDİ DEĞİL'.tr, tone: V21ButtonTone.purple, result: false),
    ],
  );
  if (yes == true) await service.setEnabled(true);
}

/// Ayarlar'daki düğme: telefon izin vermezse nereden açılacağı söylenir
Future<void> toggleReminders(BuildContext context, bool on) async {
  if (await getIt<ReminderService>().setEnabled(on) || !context.mounted) return;
  await V21GameDialog.show<void>(
    context,
    title: 'BİLDİRİM İZNİ KAPALI'.tr,
    message: 'Telefonunun Ayarlar bölümünde Futbol Card için bildirimlere izin ver, sonra bu düğmeyi yeniden aç.'.tr,
    actions: [V21DialogAction('TAMAM'.tr, tone: V21ButtonTone.green)],
  );
}
