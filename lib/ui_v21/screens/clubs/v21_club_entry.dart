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
import '../events/v21_event_card.dart';

/// 104: Arkadaşlar ekranındaki kulüp düğmesi. Anahtar kapalıyken, sunucu
/// eskiyken ya da bağlantı yokken hiç yer kaplamaz.
class V21ClubEntry extends StatefulWidget {
  final double scale;

  /// Yalnız testler
  @visibleForTesting
  final ClubApi? debugApi;

  /// 106: yeni düzende düğme yerine bu kutunun solunda afiş çizilir.
  /// Kulüpler kapalıysa satırı bu kutu tek başına doldurur.
  final Widget? beside;
  const V21ClubEntry({super.key, required this.scale, this.debugApi, this.beside});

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

  Future<void> _open() async {
    await context.push(AppRoutes.club);
    await _load();
  }

  Widget _tile(double k, Widget beside) {
    final club = _s.club;
    return Row(
      children: [
        Expanded(
          child: V21EventCard(
            key: const Key('kulup-giris'),
            title: club == null ? 'KULÜP KUR'.tr : V21Format.upper(club.name),
            tag: _s.rewards > 0
                ? 'ÖDÜLÜN HAZIR'.tr
                : club == null && _s.invites.isNotEmpty
                ? 'DAVETİN VAR ({n})'.trArgs({'n': _s.invites.length})
                : 'KULÜP'.tr,
            line: 'Haftalık hedefi birlikte tamamlayın.'.tr,
            icon: Icons.shield_rounded,
            top: const Color(0xFF6FE4FF),
            bottom: const Color(0xFF1F55D8),
            scale: k,
            onTap: _open,
          ),
        ),
        SizedBox(width: 8 * k),
        Expanded(child: beside),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final beside = widget.beside;
    if (!_s.open) return beside ?? const SizedBox.shrink();
    final k = widget.scale;
    if (beside != null) return _tile(k, beside);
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
        onPressed: _open,
      ),
    );
  }
}
