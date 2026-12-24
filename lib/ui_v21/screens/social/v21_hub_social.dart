import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/auth/session_manager.dart';
import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/router/app_routes.dart';
import '../../../features/leaderboard/domain/repositories/leaderboard_repository.dart';
import '../../ui_v21.dart';
import '../clubs/v21_club_entry.dart';
import '../events/v21_event_card.dart';
import '../inner/v21_leaderboard_screen.dart';

/// 106: yeni düzende SOSYAL sayfasının üstündeki afişler
class V21SocialTiles extends StatelessWidget {
  final double scale;
  const V21SocialTiles({super.key, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: V21EventCard(
                key: const Key('sosyal-arkadas-maci'),
                title: 'ARKADAŞ MAÇI'.tr,
                tag: 'KODLA OYNA'.tr,
                line: 'Oda kur, kodu gönder, birlikte oynayın.'.tr,
                icon: Icons.sports_soccer_rounded,
                top: const Color(0xFFFF8A9B),
                bottom: const Color(0xFFC21F55),
                scale: k,
                onTap: () => context.push(AppRoutes.friends),
              ),
            ),
            SizedBox(width: 8 * k),
            Expanded(
              child: V21EventCard(
                key: const Key('davet-et'),
                title: 'DAVET ET'.tr,
                tag: 'ÜCRETSİZ ELMAS'.tr,
                line: 'Arkadaşın katılsın, ikiniz de kazanın.'.tr,
                icon: Icons.card_giftcard_rounded,
                top: const Color(0xFF8BE97B),
                bottom: const Color(0xFF1C8E45),
                scale: k,
                onTap: () => context.push(AppRoutes.referral),
              ),
            ),
          ],
        ),
        SizedBox(height: 8 * k),
        V21ClubEntry(
          scale: k,
          beside: V21EventCard(
            key: const Key('sosyal-siralama'),
            title: 'SIRALAMA'.tr,
            tag: 'EN İYİLER'.tr,
            line: 'Yerini gör, liderleri incele.'.tr,
            icon: Icons.leaderboard_rounded,
            top: V21Colors.goldTop,
            bottom: const Color(0xFFD06A00),
            scale: k,
            onTap: () => context.push(AppRoutes.leaderboard),
          ),
        ),
      ],
    );
  }
}

/// Arkadaş listesinin altında sıralamanın ilk beşi: profillerine bakılıp
/// arkadaş eklenebilir. Sıralama okunamazsa yer kaplamaz.
class V21TopPlayers extends StatefulWidget {
  final double scale;
  final int count;
  const V21TopPlayers({super.key, required this.scale, this.count = 5});

  @override
  State<V21TopPlayers> createState() => _V21TopPlayersState();
}

class _V21TopPlayersState extends State<V21TopPlayers> {
  List<LeaderboardEntry> _top = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!getIt.isRegistered<LeaderboardRepository>()) return;
    final l = (await getIt<LeaderboardRepository>().fetchLeaderboard(limit: widget.count)).dataOrNull;
    if (mounted && l != null) setState(() => _top = l.entries.take(widget.count).toList());
  }

  @override
  Widget build(BuildContext context) {
    if (_top.isEmpty) return const SizedBox.shrink();
    final k = widget.scale;
    final me = getIt.isRegistered<SessionManager>() ? getIt<SessionManager>().user?.id : null;
    return Column(
      key: const Key('sosyal-en-iyiler'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: 8 * k),
        V21SectionTitle('EN İYİ OYUNCULAR'.tr, trailing: 'Dokun, profiline bak'.tr, scale: k),
        for (final e in _top) ...[
          V21Tap(
            key: Key('en-iyi-${e.userId}'),
            onTap: () => context.push(AppRoutes.playerFor(e.userId)),
            child: V21RankRow(
              position: e.rankPosition,
              name: e.userId == me ? '{username} (sen)'.trArgs({'username': e.username}) : e.username,
              league: e.rankLabel,
              points: e.mmr,
              me: e.userId == me,
              seed: 'oyuncu-${e.userId}',
              scale: k,
            ),
          ),
          SizedBox(height: 8 * k),
        ],
      ],
    );
  }
}
