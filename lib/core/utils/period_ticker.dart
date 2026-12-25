import 'dart:async';

import 'package:flutter/widgets.dart';

/// Dönemli ekranlar (günün maçı, seri, kupa, kulüp): ekran açık kalınca geri
/// sayım ilerler, dönem bitince ve uygulama öne gelince sunucudan yenilenir.
mixin PeriodTicker<T extends StatefulWidget> on State<T> {
  static const _step = Duration(seconds: 15);
  late final Timer _periodTimer;
  late final AppLifecycleListener _lifecycle;
  bool _refreshing = false;

  /// Dönemin sonuna kalan süre; bilinmiyorsa null
  Duration? get periodLeft;

  /// Durumu sunucudan yeniler (dönem bitti ya da uygulama öne geldi)
  Future<void> refreshPeriod();

  @override
  void initState() {
    super.initState();
    _periodTimer = Timer.periodic(_step, (_) => _tick());
    _lifecycle = AppLifecycleListener(onResume: _refresh);
  }

  @override
  void dispose() {
    _periodTimer.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _tick() {
    final left = periodLeft;
    if (!mounted || left == null) return;
    // Bağlantı yoksa bir sonraki adımda yeniden denenir
    left <= Duration.zero ? unawaited(_refresh()) : setState(() {});
  }

  Future<void> _refresh() async {
    if (_refreshing || !mounted) return;
    _refreshing = true;
    try {
      await refreshPeriod();
    } finally {
      _refreshing = false;
    }
  }
}
