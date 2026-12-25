import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../core/l10n/app_language.dart';
import 'reminder_plan.dart';

/// Telefonun bildirim sistemi. Testlerde sahtesi verilir.
abstract class ReminderGateway {
  /// Web ve masaüstünde kapalı: ayar satırı da görünmez
  bool get isSupported;
  Future<bool> isAllowed();
  Future<bool> requestPermission();

  /// Kurulu ve görünen bütün hatırlatmaları kaldırır, yerine [reminders] kurar
  Future<void> replaceAll(List<Reminder> reminders);
}

/// Bildirimler telefonda kurulur: sunucu, Firebase ya da cihaz kimliği yoktur.
///
/// Android'de tam zamanlı alarm izni istenmez; bildirim birkaç dakika geç
/// gelebilir. Saatler mutlak an olarak (UTC) verilir.
class LocalReminderGateway implements ReminderGateway {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  @override
  bool get isSupported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  /// İzin burada istenmez; yalnız oyuncu "haber ver" deyince istenir
  Future<void> _init() => _ready ??= _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_bildirim'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ),
  );

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  IOSFlutterLocalNotificationsPlugin? get _ios =>
      _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();

  @override
  Future<bool> isAllowed() async {
    await _init();
    if (defaultTargetPlatform == TargetPlatform.iOS) return (await _ios?.checkPermissions())?.isEnabled ?? false;
    return await _android?.areNotificationsEnabled() ?? false;
  }

  @override
  Future<bool> requestPermission() async {
    await _init();
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return await _ios?.requestPermissions(alert: true, sound: true) ?? false;
    }
    return await _android?.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> replaceAll(List<Reminder> reminders) async {
    await _init();
    await _plugin.cancelAll();
    for (final (i, r) in reminders.indexed) {
      await _plugin.zonedSchedule(
        id: i,
        title: r.title,
        body: r.body,
        scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'hatirlatma',
            'Hatırlatmalar'.tr,
            channelDescription: 'Sandık, enerji ve günlük sandık haberleri'.tr,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
      );
    }
  }
}
