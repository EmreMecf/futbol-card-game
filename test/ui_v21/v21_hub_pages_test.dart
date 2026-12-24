import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/core/router/app_routes.dart';
import 'package:futbol_card/core/storage/favorites_store.dart';
import 'package:futbol_card/core/theme/app_theme.dart';
import 'package:futbol_card/core/utils/result.dart';
import 'package:futbol_card/features/emotes/emote_api.dart';
import 'package:futbol_card/features/hub/arena_hub.dart';
import 'package:futbol_card/features/items/domain/items_repository.dart';
import 'package:futbol_card/features/items/presentation/viewmodel/items_view_model.dart';
import 'package:futbol_card/features/leaderboard/domain/repositories/leaderboard_repository.dart';
import 'package:futbol_card/features/profile/presentation/viewmodel/profile_view_model.dart';
import 'package:futbol_card/features/season/presentation/viewmodel/season_view_model.dart';
import 'package:futbol_card/features/social/social_api.dart';
import 'package:futbol_card/features/leaderboard/presentation/viewmodel/leaderboard_view_model.dart';
import 'package:futbol_card/ui_v21/screens/home/v21_tournament_strip.dart';
import 'package:futbol_card/ui_v21/screens/inner/v21_inventory_screen.dart';
import 'package:futbol_card/ui_v21/screens/inner/v21_leaderboard_screen.dart';
import 'package:futbol_card/ui_v21/screens/inner/v21_profile_screen.dart';
import 'package:futbol_card/ui_v21/screens/season/v21_season_screen.dart';
import 'package:futbol_card/ui_v21/screens/social/v21_social_screens.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../goldens/sahte_item.dart';
import '../goldens/sahte_sezon.dart';
import '../goldens/sahte_veri.dart';
import 'v21_social_test.dart' show FakeSocialApi;
import 'v21_test_support.dart';

/// 106: yeni düzende sezon, sosyal ve profil sayfaları (`arena_hub_v1`)

class _Api implements ApiClient {
  bool kulup = true;
  @override
  dynamic noSuchMethod(Invocation i) => switch (i.positionalArguments.firstOrNull) {
    '/clubs' => Future<Map<String, dynamic>>.value({
      'open': kulup, 'server_time': '2027-01-04T10:00:00Z', 'club': null, 'invites': <Object>[], 'rewards': <Object>[],
      'rules': {'max_members': 20, 'matches_per_member': 5, 'min_mine': 3, 'coins': 200},
    }),
    _ => Future<Map<String, dynamic>>.error(AppException.network()),
  };
}

class _BosLig extends GoldenLeaderboardRepo {
  @override
  Future<Result<Leaderboard>> fetchLeaderboard({int limit = 50, int offset = 0}) async => Failure(AppException.network());
}

void main() {
  late SessionManager session;
  late FakeSocialApi sosyal;
  late _Api api;
  String? gidilen;

  setUpAll(() async {
    dotenv.loadFromString(envString: 'ENABLE_LOGGING=false');
    await loadV21Fonts();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await getIt.reset();
    session = await goldenSession();
    sosyal = FakeSocialApi();
    sosyal.statuses
      ..clear()
      ..addAll({'u4': FriendStatus.friends, 'u2': FriendStatus.friends, 'u3': FriendStatus.incoming});
    api = _Api();
    gidilen = null;
    final items = GoldenItemsRepo();
    getIt
      ..registerSingleton<ApiClient>(api)
      ..registerSingleton<SessionManager>(session)
      ..registerSingleton<SocialApi>(sosyal)
      ..registerSingleton<EmoteApi>(EmoteApi(api))
      ..registerSingleton<LeaderboardRepository>(GoldenLeaderboardRepo())
      ..registerSingleton<ItemsRepository>(items)
      ..registerFactory<ItemsViewModel>(() => ItemsViewModel(items))
      ..registerFactory<LeaderboardViewModel>(() => LeaderboardViewModel(getIt<LeaderboardRepository>(), session))
      ..registerFactory<SeasonViewModel>(() => SeasonViewModel(GoldenSeasonRepo()))
      ..registerFactory<ProfileViewModel>(
        () => ProfileViewModel(
          GoldenMatchRepo(),
          GoldenAuthRepo(),
          GoldenLeaderboardRepo(),
          session,
          collectionRepository: GoldenCollectionRepo(),
          favorites: FavoritesStore(),
        ),
      );
    ArenaHub.enabled.value = true;
    ArenaHub.seasonBadge.value = 0;
    ArenaHub.socialBadge.value = 0;
  });
  tearDown(() {
    ArenaHub.enabled.value = false;
    ArenaHub.seasonBadge.value = 0;
    ArenaHub.socialBadge.value = 0;
  });

  Future<void> kur(WidgetTester t, Size boyut, Widget ekran) async {
    t.view.physicalSize = boyut;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => RepaintBoundary(key: const Key('ekran'), child: ekran))],
      errorBuilder: (_, s) {
        gidilen = s.uri.path;
        return const SizedBox();
      },
    );
    await t.pumpWidget(
      ChangeNotifierProvider<SessionManager>.value(
        value: session,
        child: MaterialApp.router(debugShowCheckedModeBanner: false, theme: AppTheme.dark, routerConfig: router),
      ),
    );
    await t.runAsync(() async {
      for (final a in V21Assets.all) {
        await precacheImage(AssetImage(a), t.element(find.byKey(const Key('ekran'))));
      }
    });
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  final ekranlar = {
    'sezon': () => const V21SeasonScreen(),
    'sosyal': () => const V21FriendsScreen(),
    'profil': () => const V21ProfileScreen(),
    'siralama': () => const V21LeaderboardScreen(),
    'envanter': () => const V21InventoryScreen(),
  };

  Finder kaydirici() => find
      .byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical)
      .hitTestable()
      .first;

  for (final MapEntry(key: ad, value: ekran) in ekranlar.entries) {
    for (final boyut in kV21AllSizes) {
      testWidgets('$ad ${v21SizeName(boyut)} taşmaz', (t) async {
        await kur(t, boyut, ekran());
        expect(t.takeException(), isNull);
        final gorsel = v21GoldenSkipReason == null &&
            const [Size(320, 568), Size(390, 844), Size(820, 1180), Size(1024, 768)].contains(boyut);
        if (gorsel) {
          await expectLater(find.byKey(const Key('ekran')), matchesGoldenFile('goldens/v21_hub_${ad}_${v21SizeName(boyut)}.png'));
        }
        // Sayfanın sonuna kadar: aşağıdaki bölümler de çizilsin
        for (var i = 0; i < 6; i++) {
          await t.drag(kaydirici(), const Offset(0, -500));
          await t.pump(const Duration(milliseconds: 100));
          await t.pump(const Duration(milliseconds: 400));
          expect(t.takeException(), isNull);
        }
        if (gorsel) {
          await expectLater(find.byKey(const Key('ekran')), matchesGoldenFile('goldens/v21_hub_${ad}_alt_${v21SizeName(boyut)}.png'));
        }
      });
    }
  }

  const telefon = Size(390, 844);

  Future<void> dokun(WidgetTester t, Finder f) async {
    if (f.evaluate().isEmpty) await t.scrollUntilVisible(f, 200, scrollable: kaydirici());
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  for (final (ad, anahtar, rota) in [
    ('sezon', 'sezon-mac', AppRoutes.matchmaking),
    ('sezon', 'sezon-sandiklar', AppRoutes.chests),
    ('sosyal', 'sosyal-arkadas-maci', AppRoutes.friends),
    ('sosyal', 'davet-et', AppRoutes.referral),
    ('sosyal', 'kulup-giris', AppRoutes.club),
    ('sosyal', 'sosyal-siralama', AppRoutes.leaderboard),
    ('profil', 'profil-lig-karti', AppRoutes.leagueTiers),
    ('profil', 'profil-lig', AppRoutes.leagueTiers),
    ('profil', 'profil-envanter', AppRoutes.inventory),
    ('profil', 'profil-emojiler', AppRoutes.emotes),
    ('profil', 'profil-gelisim', AppRoutes.progress),
    ('profil', 'profil-siralama', AppRoutes.leaderboard),
    ('profil', 'profil-takas', AppRoutes.sbc),
    ('profil', 'profil-davet', AppRoutes.referral),
    ('profil', 'profil-ayarlar', AppRoutes.settings),
    ('envanter', 'git-chest_key', AppRoutes.chests),
    ('envanter', 'git-joker_bronze', AppRoutes.progress),
    ('envanter', 'envanter-sezon', AppRoutes.season),
    ('envanter', 'envanter-magaza', AppRoutes.store),
  ]) {
    testWidgets('$anahtar $rota açar', (t) async {
      await kur(t, telefon, ekranlar[ad]!());
      await dokun(t, find.byKey(Key(anahtar)));
      expect(gidilen, rota);
    });
  }

  testWidgets('gelen istek sekme değiştirmeden kabul edilir, rozet söner', (t) async {
    await kur(t, telefon, const V21FriendsScreen());
    expect(ArenaHub.socialBadge.value, 1);
    expect(find.descendant(of: find.byType(V21BottomNavigation), matching: find.text('1')), findsOneWidget);
    await dokun(t, find.text('KABUL'));
    expect(sosyal.calls, ['accept:u3']);
    expect(ArenaHub.socialBadge.value, 0);
    expect(find.text('KABUL'), findsNothing);
  });

  testWidgets('çevrimiçi arkadaş üstte; en iyi oyuncunun profili açılır', (t) async {
    await kur(t, telefon, const V21FriendsScreen());
    expect(t.getTopLeft(find.text('oyuncu_u2')).dy, lessThan(t.getTopLeft(find.text('oyuncu_u4')).dy));
    final ilk = kGoldenLeaderboard.entries.first.userId;
    await dokun(t, find.byKey(Key('en-iyi-$ilk')));
    expect(gidilen, AppRoutes.playerFor(ilk));
  });

  testWidgets('kulüp ve sıralama kapalıyken boşluk kalmaz', (t) async {
    api.kulup = false;
    await getIt.unregister<LeaderboardRepository>();
    getIt.registerSingleton<LeaderboardRepository>(_BosLig());
    await kur(t, telefon, const V21FriendsScreen());
    expect(find.byKey(const Key('kulup-giris')), findsNothing);
    expect(t.getSize(find.byKey(const Key('sosyal-siralama'))).width, greaterThan(340));
    expect(find.byKey(const Key('sosyal-en-iyiler')), findsNothing);
  });

  testWidgets('sıralama: kalan kupa, arkadaşlar arası sıra, soru şeridi yok', (t) async {
    await kur(t, telefon, const V21LeaderboardScreen());
    expect(find.byType(V21TournamentStrip), findsNothing);
    expect(find.text('İlk 6 için 55 kupa daha topla'), findsOneWidget);
    await dokun(t, find.byKey(const Key('siralama-arkadaslar')));
    expect(find.byKey(const Key('arkadas-siralamasi')), findsOneWidget);
    // Oyuncu 1.825, arkadaşlar 1.450: oyuncu birinci, arkadaşlar eşit ikinci
    expect(
      t.widgetList<V21RankRow>(find.byType(V21RankRow)).map((r) => (r.position, r.me)),
      [(1, true), (2, false), (2, false)],
    );
    if (v21GoldenSkipReason == null) {
      await expectLater(find.byKey(const Key('ekran')), matchesGoldenFile('goldens/v21_hub_siralama_arkadas_390x844.png'));
    }
  });

  testWidgets('sıralama: arkadaşı olmayan arkadaş eklemeye gider', (t) async {
    sosyal.statuses.clear();
    await kur(t, telefon, const V21LeaderboardScreen());
    await dokun(t, find.byKey(const Key('siralama-arkadaslar')));
    await dokun(t, find.text('ARKADAŞ EKLE'));
    expect(gidilen, AppRoutes.social);
  });

  testWidgets('envanter süzgeci ve kullanma', (t) async {
    await kur(t, telefon, const V21InventoryScreen());
    await dokun(t, find.byKey(const Key('envanter-gorunum')));
    expect(find.text('Sandık anahtarı'), findsNothing);
    expect(find.text('GİYİLİ'), findsOneWidget);
    await dokun(t, find.byKey(const Key('envanter-esyalar')));
    expect(find.text('Sandık anahtarı'), findsOneWidget);
    await dokun(t, find.text('KULLAN'));
    expect((getIt<ItemsRepository>() as GoldenItemsRepo).kullanilan, ['energy_drink']);
  });

  test('büyük ödüller: yalnız ulaşılmamış kademeler, sıradan altın yok', () {
    final l = v21BigRewards(goldenSeason());
    expect(l, hasLength(8));
    expect(l.every((r) => r.tier > 7 && !r.reward.isCoins), isTrue);
    expect(v21BigRewards(goldenSeason(xp: 50000)), isEmpty);
  });

  testWidgets('anahtar kapalı: eski sayfalar', (t) async {
    ArenaHub.enabled.value = false;
    await kur(t, telefon, const V21ProfileScreen());
    expect(find.byKey(const Key('profil-lig-karti')), findsNothing);
    expect(find.text('AYARLAR', skipOffstage: false), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await kur(t, telefon, const V21FriendsScreen());
    expect(find.byKey(const Key('sosyal-siralama')), findsNothing);
    await t.pumpWidget(const SizedBox());
    await kur(t, telefon, const V21SeasonScreen());
    expect(find.byKey(const Key('buyuk-oduller'), skipOffstage: false), findsNothing);
  });
}
