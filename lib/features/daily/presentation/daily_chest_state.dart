import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/di/injection.dart';
import '../../../core/utils/period_ticker.dart';
import '../../chests/domain/chest_texts.dart';
import '../data/daily_service.dart';

/// Ücretsiz günlük sandığın ortak durumu (ana sayfa şeridi, mağaza kutusu, web).
///
/// Gün değişince ve uygulama öne gelince sunucudan yenilenir; yoksa ekranı
/// açık bırakan oyuncu ertesi gün de "alındı" görürdü.
mixin DailyChestState<T extends StatefulWidget> on State<T>, PeriodTicker<T> {
  DailyStatus? dailyStatus;
  bool claiming = false;
  DateTime? _refreshAt;

  DailyLoopService? get _service => getIt.isRegistered<DailyLoopService>() ? getIt<DailyLoopService>() : null;

  @override
  Duration? get periodLeft => _refreshAt?.difference(clock.now());

  /// Yeni sandığa kalan süre; bilinmiyorsa null
  Duration? get nextChestIn {
    final left = dailyStatus?.nextResetAt?.difference(clock.now());
    return left == null || left <= Duration.zero ? null : left;
  }

  @override
  Future<void> refreshPeriod() async {
    final service = _service;
    if (service == null) return;
    final status = await service.status();
    if (!mounted) return;
    // Cevap gelmediyse ya da telefonun saati ilerideyse dakikada bir denenir
    final retry = clock.now().add(const Duration(minutes: 1));
    final reset = (status ?? dailyStatus)?.nextResetAt;
    setState(() {
      // Okunmuş durum, sonraki hatada ekranda kalır
      dailyStatus = status ?? dailyStatus;
      _refreshAt = status != null && reset == null
          ? null
          : status == null || reset!.isBefore(retry)
          ? retry
          : reset;
    });
  }

  /// Sandığı alır; alınan sandığın türü, alınamadıysa null
  Future<String?> claimDailyChest() async {
    final service = _service;
    if (service == null || claiming) return null;
    setState(() => claiming = true);
    String? type;
    try {
      type = (await service.claim())['chest_type']?.toString() ?? 'bronze';
      chestInventoryChanged.value++;
    } catch (_) {
      // Çağıran "alınamadı" der
    }
    if (mounted) setState(() => claiming = false);
    await refreshPeriod();
    return type;
  }
}
