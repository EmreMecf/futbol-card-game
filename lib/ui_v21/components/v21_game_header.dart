import 'package:material_ui/material_ui.dart';

import '../foundation/v21_colors.dart';
import '../foundation/v21_metrics.dart';
import '../foundation/v21_typography.dart';
import 'v21_framed.dart';
import 'v21_match_widgets.dart';
import '../../core/auth/session_manager.dart';
import '../../core/di/injection.dart';
import '../../features/items/cosmetics/equipped_cosmetics.dart';
import '../../features/items/cosmetics/avatar_art.dart';
import 'v21_progress_bar.dart';
import 'v21_tap.dart';
import '../../core/l10n/app_language.dart';

/// V2.1 ORTAK ÜST BAŞLIK (referans 0..390 × 14..58).
///
///   [seviye dairesi]  kullanıcı adı              [kaynak hapları]
///                     ▀▀▀▀▀▀ ilerleme
///
/// [level] null ise dairede sayı yerine kişi simgesi; [levelProgress]
/// null ise çubuk çizilmez. Değerler hep sunucudan gelir.
class V21GameHeader extends StatelessWidget {
  final String username;
  final int? level;
  final double? levelProgress;

  /// "Sezon kademesi" gibi: ekran okuyucu için seviyenin anlamı
  final String levelMeaning;

  /// Sağdaki kaynak hapları (altın vb.)
  final List<Widget> trailing;
  final VoidCallback? onProfileTap;
  final double scale;

  /// Oyuncu kimliği verilirse seviye dairesinin çevresine GİYDİĞİ profil
  /// çerçevesi çizilir (çerçeve yoksa daire aynen kalır)
  final String? userId;

  const V21GameHeader({
    super.key,
    required this.username,
    this.level,
    this.levelProgress,
    this.levelMeaning = 'Seviye',
    this.trailing = const [],
    this.onProfileTap,
    this.scale = 1,
    this.userId,
  });

  Widget _profilePortrait(double k) {
    final fallback = V21LevelBadge(level: level, scale: k);
    final id = userId;
    final source = EquippedCosmetics.current;
    if (id == null || source == null ||
        !getIt.isRegistered<SessionManager>() || getIt<SessionManager>().userId != id) {
      return fallback;
    }
    return ListenableBuilder(
      listenable: source,
      builder: (context, _) => avatarAsset(source.avatar) == null ? fallback : V21PlayerAvatar(
        seed: 'oyuncu-$id',
        name: username,
        semanticsLabel: username,
        size: V21Metrics.levelBadge * k,
        level: level,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final profil = Semantics(
      button: onProfileTap != null,
      label: ['Profil: {username}'.trArgs({'username': username}), if (level != null) '${levelMeaning.tr} $level'].join(', '),
      excludeSemantics: true,
      child: V21Tap(
        onTap: onProfileTap,
        behavior: HitTestBehavior.opaque,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            V21Framed(
              userId: userId,
              size: V21Metrics.levelBadge * k,
              child: _profilePortrait(k),
            ),
            SizedBox(width: 10 * k),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    username,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: V21Type.title(
                      18 * k,
                      weight: FontWeight.w800,
                      letterSpacing: 0.2,
                      shadows: V21Type.inkShadow(k * 0.7),
                    ),
                  ),
                  if (levelProgress != null) ...[
                    SizedBox(height: 3 * k),
                    SizedBox(
                      width: 110 * k,
                      child: V21ProgressBar(value: levelProgress!, height: 9 * k),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return SizedBox(
      height: V21Metrics.headerHeight * k,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: V21Metrics.headerSidePadding * k,
        ).copyWith(top: 12 * k, bottom: 2 * k, right: 5 * k),
        child: Row(
          children: [
            Expanded(
              child: Align(alignment: Alignment.centerLeft, child: profil),
            ),
            for (final w in trailing) ...[SizedBox(width: 8 * k), w],
          ],
        ),
      ),
    );
  }
}

/// Mavi seviye dairesi (referans çap 44, 3 px lacivert halka)
class V21LevelBadge extends StatelessWidget {
  final int? level;
  final double scale;
  const V21LevelBadge({super.key, required this.level, this.scale = 1});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final d = V21Metrics.levelBadge * k;
    return Container(
      width: d,
      height: d,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: V21Colors.ink, width: 3 * k),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF6FB3FF), V21Colors.levelBlue, Color(0xFF3C7FEA)],
        ),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 6 * k, offset: Offset(0, 2 * k)),
        ],
      ),
      alignment: Alignment.center,
      child: level == null
          ? Icon(Icons.person_rounded, color: Colors.white, size: d * 0.6)
          : Padding(
              padding: EdgeInsets.all(4 * k),
              child: FittedBox(
                child: Text('$level', style: V21Type.title(24 * k, shadows: V21Type.inkShadow(k * 0.8))),
              ),
            ),
    );
  }
}
