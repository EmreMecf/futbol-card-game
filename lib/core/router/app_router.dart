import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_models/shared_models.dart';

import '../../features/auth/presentation/view/login_view.dart';
import '../../features/auth/presentation/view/register_view.dart';
import '../../features/auth/presentation/view/splash_view.dart';
import '../../features/friends/friend_room_view.dart';
import '../../features/hub/arena_hub.dart';
import '../../ui_v21/screens/arena/v21_arena_screen.dart';
import '../../ui_v21/screens/arena/v21_matchmaking_screen.dart';
import '../../ui_v21/screens/collection/v21_collection_screen.dart';
import '../../ui_v21/screens/home/v21_home_screen.dart';
import '../../ui_v21/screens/inner/v21_inner_screens.dart';
import '../../ui_v21/screens/season/v21_season_screen.dart';
import '../../ui_v21/screens/social/v21_referral_screen.dart';
import '../../ui_v21/screens/social/v21_social_screens.dart';
import '../../ui_v21/screens/store/v21_store_screen.dart';
import '../../ui_v21/screens/deck/v21_deck_screen.dart';
import '../../ui_v21/layouts/v21_tab_swipe.dart';
import '../../ui_v21/ui_v21.dart';
import '../auth/session_manager.dart';
import '../../ui_v21/screens/inner/v21_delete_account_screen.dart';
import '../../ui_v21/screens/inner/v21_emote_screen.dart';
import 'app_routes.dart';
import '../../features/onboarding/academy_progress.dart';
import '../../ui_v21/screens/captain/v21_captain_screen.dart';
import '../../ui_v21/screens/albums/v21_album_screen.dart';
import '../../ui_v21/screens/inner/v21_card_skin_screen.dart';
import '../../ui_v21/screens/clubs/v21_club_screen.dart';
import '../../ui_v21/screens/cup/v21_cup_screen.dart';
import '../../ui_v21/screens/tournament/v21_tournament_screen.dart';
import '../../ui_v21/screens/events/v21_daily_match_screen.dart';
import '../../ui_v21/screens/events/v21_match_series_screen.dart';
import '../../ui_v21/screens/home/v21_home_nav.dart';
import '../../ui_v21/screens/tournament/v21_tournament_result_screen.dart';
import '../../ui_v21/screens/tutorial/v21_academy_screen.dart';
import '../../core/l10n/app_language.dart';

/// Uygulamanin yonlendirme (navigasyon) yapisi.
///
/// Oturum durumu [SessionManager]'dan okunur. Jeton gecersiz oldugunda
/// (ornek: refresh token da suresi dolmus) SessionManager kendini
/// temizler, dinleyicileri uyarir ve kullanici otomatik olarak giris
/// ekranina yonlendirilir.
class AppRouter {
  final SessionManager _session;

  AppRouter(this._session);

  late final GoRouter router = GoRouter(
    initialLocation: AppRoutes.splash,
    // Oturum degisince yonlendirme yeniden hesaplansin
    refreshListenable: _session,
    redirect: _handleRedirect,
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashView(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginView(),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => const RegisterView(),
      ),
      GoRoute(
        path: AppRoutes.academy,
        builder: (context, state) => V21AcademyScreen(replay: state.uri.queryParameters['replay'] == '1'),
      ),
      GoRoute(
        path: AppRoutes.captainQuestion,
        builder: (context, state) => const V21CaptainScreen(),
      ),
      GoRoute(
        path: AppRoutes.weekendCup,
        builder: (context, state) => const V21CupScreen(),
      ),
      GoRoute(
        path: AppRoutes.dailyMatch,
        builder: (context, state) => const V21DailyMatchScreen(),
      ),
      GoRoute(
        path: AppRoutes.matchSeries,
        builder: (context, state) => const V21MatchSeriesScreen(),
      ),
      GoRoute(
        path: AppRoutes.albums,
        builder: (context, state) => const V21AlbumScreen(),
      ),
      GoRoute(
        path: AppRoutes.tournament,
        builder: (context, state) => const V21TournamentScreen(),
      ),
      GoRoute(
        path: AppRoutes.tournamentResult,
        builder: (context, state) => const V21TournamentResultScreen(),
      ),
      GoRoute(
        path: AppRoutes.club,
        builder: (context, state) => const V21ClubScreen(),
      ),
      GoRoute(
        path: AppRoutes.cardSkins,
        builder: (context, state) => const V21CardSkinScreen(),
      ),
      GoRoute(
        path: AppRoutes.home,
        pageBuilder: (context, state) => _sekme(state, AppRoutes.home, const V21HomeScreen()),
      ),
      GoRoute(
        path: AppRoutes.collection,
        pageBuilder: (context, state) => _sekme(state, AppRoutes.collection, const V21CollectionScreen()),
      ),
      GoRoute(
        path: AppRoutes.deck,
        pageBuilder: (context, state) => _sekme(state, AppRoutes.deck, const V21DeckScreen()),
      ),
      GoRoute(
        path: AppRoutes.friends,
        builder: (context, state) => const FriendRoomView(),
      ),
      GoRoute(
        path: '${AppRoutes.friendInvite}/:code',
        builder: (context, state) => FriendRoomView(inviteCode: state.pathParameters['code']),
      ),
      GoRoute(
        path: AppRoutes.matchmaking,
        builder: (context, state) => V21MatchmakingScreen(autoTutorial: state.uri.queryParameters['academy'] == '1'),
      ),
      GoRoute(
        path: '${AppRoutes.match}/:matchId',
        // Anahtar: rövanşta bir maçtan ötekine geçilir; adres kalıbı aynı olduğu için
        // anahtarsız ekran eski maçta kalırdı
        builder: (context, state) => V21ArenaScreen(
          key: ValueKey(state.pathParameters['matchId']),
          matchId: state.pathParameters['matchId']!,
        ),
      ),
      GoRoute(
        path: AppRoutes.profile,
        builder: (context, state) => const V21ProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.leaderboard,
        builder: (context, state) => const V21LeaderboardScreen(),
      ),
      GoRoute(
        path: AppRoutes.leagueTiers,
        builder: (context, state) => const V21LeagueScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => const V21SettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.store,
        pageBuilder: (context, state) => _sekme(state, AppRoutes.store, const V21StoreScreen()),
      ),
      // Ekonomi V2 (FAZ 1): sandıklar ve olasılıklar
      GoRoute(
        path: AppRoutes.chests,
        builder: (context, state) => const V21ChestsScreen(),
      ),
      GoRoute(
        path: AppRoutes.chestOdds,
        builder: (context, state) => V21ChestOddsScreen(version: int.tryParse(state.uri.queryParameters['version'] ?? '')),
      ),
      GoRoute(
        path: AppRoutes.progress,
        builder: (context, state) => const V21ProgressScreen(),
      ),
      // 056: arkadaşlar ve açık oyuncu profili
      GoRoute(
        path: AppRoutes.social,
        // 106: yeni düzende alt menü sekmesidir; eskide profilden açılan sayfa
        pageBuilder: (context, state) => ArenaHub.enabled.value
            ? _sekme(state, AppRoutes.social, const V21FriendsScreen())
            : MaterialPage(key: state.pageKey, child: const V21FriendsScreen()),
      ),
      GoRoute(
        path: AppRoutes.referral,
        builder: (context, state) => const V21ReferralScreen(),
      ),
      GoRoute(
        path: '${AppRoutes.player}/:id',
        builder: (context, state) => V21PlayerProfileScreen(playerId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.inventory,
        builder: (context, state) => const V21InventoryScreen(),
      ),
      GoRoute(
        path: AppRoutes.deleteAccount,
        builder: (context, state) => const V21DeleteAccountScreen(),
      ),
      GoRoute(
        path: AppRoutes.emotes,
        builder: (context, state) => const V21EmoteScreen(),
      ),
      GoRoute(
        path: AppRoutes.season,
        pageBuilder: (context, state) => _sekme(state, AppRoutes.season, const V21SeasonScreen()),
      ),
      GoRoute(
        path: AppRoutes.sbc,
        builder: (context, state) => const V21SbcScreen(),
        routes: [
          GoRoute(
            path: ':challengeId',
            // Gorev nesnesi listeden `extra` ile geciriliyor: ayri bir
            // istek atmadan sartlari ve odulu biliyoruz.
            builder: (context, state) {
              final gorev = state.extra;
              if (gorev is! SbcChallenge) {
                // Dogrudan bu adrese gelinmisse (derin baglanti) listeye don
                return const V21SbcScreen();
              }
              return V21SbcBuilderScreen(challenge: gorev);
            },
          ),
        ],
      ),
    ],
    // Bilinmeyen adres (eski bağlantı, elle yazılmış yol): referans
    // dilinde boş durum + oyuncuyu çıkmazda bırakmayan ana sayfa düğmesi.
    errorBuilder: (context, state) => Scaffold(
      backgroundColor: V21Colors.inkDeep,
      body: SafeArea(
        child: Center(
          child: V21EmptyState(
            icon: Icons.explore_off_rounded,
            title: 'SAYFA BULUNAMADI'.tr,
            message: 'Bu adreste bir ekran yok. Bağlantı eskimiş ya da yanlış yazılmış olabilir.'.tr,
            actionLabel: 'ANA SAYFAYA DÖN'.tr,
            onAction: () => context.go(AppRoutes.home),
          ),
        ),
      ),
    ),
  );

  /// Alt menu sekmeleri, menudeki sirayla (kaydirarak gecis bu sirayi izler)
  static List<String> get tabs => [for (final i in V21HomeNav.items) i.route];

  static Page<void> _sekme(GoRouterState state, String route, Widget child) =>
      V21TabPages.page(state: state, tabs: tabs, route: route, child: child);

  /// Oturum durumuna gore yonlendirme karari
  Future<String?> _handleRedirect(BuildContext context, GoRouterState state) async {
    final konum = state.matchedLocation;

    // Acilis ekrani kendi yonlendirmesini yapar
    if (konum == AppRoutes.splash) return null;

    // Cihazdaki oturum henuz okunmadiysa karar verme
    if (!_session.isReady) return null;

    final girisYapildi = _session.isSignedIn;
    final girisEkranindaMi =
        konum == AppRoutes.login || konum == AppRoutes.register;

    // Giris yapilmamis ve korunan bir ekrana gidiliyorsa -> giris
    if (!girisYapildi && !girisEkranindaMi) return AppRoutes.loginFor(state.uri.path);

    // Giris yapilmis ama giris/kayit ekranina gidiliyorsa -> ana sayfa
    if (girisYapildi && girisEkranindaMi) {
      final target = AppRoutes.afterAuth(state.uri);
      if (target != AppRoutes.home) return target; // davet bağlantısını koru
      return await AcademyProgress.pending(_session.userId) ? AppRoutes.academy : target;
    }
    if (girisYapildi && konum == AppRoutes.home && await AcademyProgress.pending(_session.userId)) {
      return AppRoutes.academy;
    }

    return null;
  }
}
