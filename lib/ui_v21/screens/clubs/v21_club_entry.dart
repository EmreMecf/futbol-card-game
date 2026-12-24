import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/result.dart';
import '../../../features/clubs/club_api.dart';
import '../../ui_v21.dart';

/// 104: Arkadaşlar ekranındaki kulüp düğmesi. Anahtar kapalıyken, sunucu
/// eskiyken ya da bağlantı yokken hiç yer kaplamaz.
class V21ClubEntry extends StatefulWidget {
  final double scale;

  /// Yalnız testler
  @visibleForTesting
  final ClubApi? debugApi;
  const V21ClubEntry({super.key, required this.scale, this.debugApi});

  @override
  State<V21ClubEntry> createState() => _V21ClubEntryState();
}

class _V21ClubEntryState extends State<V21ClubEntry> {
  late final ClubApi? _api = widget.debugApi ?? (getIt.isRegistered<ApiClient>() ? ClubApi(getIt<ApiClient>()) : null);
  ClubState _s = const ClubState();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_api == null) return;
    final s = (await Result.guard(_api.state)).dataOrNull;
    if (mounted && s != null) setState(() => _s = s);
  }

  @override
  Widget build(BuildContext context) {
    if (!_s.open) return const SizedBox.shrink();
    final k = widget.scale;
    final dikkat = _s.rewards > 0 || (_s.club == null && _s.invites.isNotEmpty);
    return Padding(
      padding: EdgeInsets.only(top: 8 * k),
      child: V21GameButton(
        key: const Key('kulup-giris'),
        label: _s.rewards > 0
            ? 'KULÜP ÖDÜLÜN HAZIR'.tr
            : _s.club != null
            ? 'KULÜBÜM: {ad}'.trArgs({'ad': V21Format.upper(_s.club!.name)})
            : _s.invites.isNotEmpty
            ? 'KULÜP DAVETİN VAR ({n})'.trArgs({'n': _s.invites.length})
            : 'KULÜP KUR'.tr,
        tone: dikkat ? V21ButtonTone.gold : V21ButtonTone.blue,
        size: V21ButtonSize.small,
        scale: k,
        onPressed: () async {
          await context.push(AppRoutes.club);
          await _load();
        },
      ),
    );
  }
}
