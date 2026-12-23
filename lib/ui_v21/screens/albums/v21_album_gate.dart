import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/result.dart';
import '../../../features/albums/album_api.dart';

/// 101: albüm durumunu yükler. Anahtar kapalıyken, sunucu eskiyken ya da
/// bağlantı yokken hiç yer kaplamaz.
class V21AlbumGate extends StatefulWidget {
  final Widget Function(BuildContext context, AlbumState state, AlbumApi api, ValueChanged<AlbumState> onChanged, Future<void> Function() reload)
  builder;

  /// Yalnız testler
  @visibleForTesting
  final AlbumApi? debugApi;
  const V21AlbumGate({super.key, required this.builder, this.debugApi});

  @override
  State<V21AlbumGate> createState() => _V21AlbumGateState();
}

class _V21AlbumGateState extends State<V21AlbumGate> {
  late final AlbumApi? _api =
      widget.debugApi ?? (getIt.isRegistered<ApiClient>() ? AlbumApi(getIt<ApiClient>()) : null);
  AlbumState _s = const AlbumState();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_api == null) return;
    final s = (await Result.guard(() => _api.state())).dataOrNull;
    if (mounted && s != null) setState(() => _s = s);
  }

  @override
  Widget build(BuildContext context) => _s.open
      ? widget.builder(context, _s, _api!, (s) => setState(() => _s = s), _load)
      : const SizedBox.shrink();
}
