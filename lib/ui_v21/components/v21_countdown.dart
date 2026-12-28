import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';

import '../utilities/v21_format.dart';

/// Saniyede bir ilerleyen geri sayım (1:23:45). Yalnız kendi yazısını yeniden
/// çizer; süre bitince [onDone] bir kez çağrılır.
class V21Countdown extends StatefulWidget {
  final DateTime until;
  final VoidCallback? onDone;
  final TextStyle? style;
  const V21Countdown({super.key, required this.until, this.onDone, this.style});

  @override
  State<V21Countdown> createState() => _V21CountdownState();
}

class _V21CountdownState extends State<V21Countdown> {
  late final Timer _timer;
  late bool _done = _left <= Duration.zero;

  Duration get _left => widget.until.difference(clock.now());

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void didUpdateWidget(V21Countdown old) {
    super.didUpdateWidget(old);
    if (old.until != widget.until) _done = _left <= Duration.zero;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  void _tick() {
    if (_done) return;
    setState(() => _done = _left <= Duration.zero);
    if (_done) widget.onDone?.call();
  }

  @override
  Widget build(BuildContext context) => Text(V21Format.countdown(_left), maxLines: 1, style: widget.style);
}
