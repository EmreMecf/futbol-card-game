import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/l10n/app_language.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/core/router/app_routes.dart';
import 'package:futbol_card/features/albums/album_api.dart';
import 'package:futbol_card/features/social/social_api.dart';
import 'package:futbol_card/ui_v21/screens/albums/v21_album_screen.dart';
import 'package:futbol_card/ui_v21/screens/albums/v21_showcase.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'v21_test_support.dart';

Map<String, dynamic> _kart(String id, String mevki, String sinif, {bool? alindi}) => {
  'card_id': id, 'slug': 'kart-$id', 'full_name': 'Oyuncu $id', 'position': mevki, 'tier': sinif, 'power': 55, 'collected': ?alindi,
};

/// Sunucunun gerçek cevabının biçimi (101_albums.sql)
Map<String, dynamic> _durum({List<int> alinan = const [6, 3, 0], List<String> vitrin = const []}) => {
  'open': true,
  'sets': [
    for (final (i, m) in ['GK', 'MID', 'FWD'].indexed)
      {
        'position': m, 'done': alinan[i], 'total': 6,
        'cards': [for (var n = 0; n < 6; n++) _kart('$m$n', m, n < 4 ? 'bronze' : 'silver', alindi: n < alinan[i])],
      },
  ],
  'sources': {
    'bronze': {'chests': ['bronze', 'silver', 'gold'], 'packs': ['Standart Paket', 'Premium Paket', 'Kadro Paketi'], 'sbc': true},
    'silver': {'chests': <String>[], 'packs': ['Standart Paket'], 'sbc': false},
  },
  'showcase': [for (final v in vitrin) _kart(v, 'GK', 'bronze')],
};

class _Api implements AlbumApi {
  Map<String, dynamic> durum = _durum();
  AppException? hata;
  List<String>? kayit;
  bool? view;

  @override
  Future<AlbumState> state({bool view = false}) async {
    this.view = view;
    return hata != null ? throw hata! : AlbumState.fromJson(durum);
  }

  @override
  Future<List<ShownCard>> owned() async => hata != null
      ? throw hata!
      : [for (var i = 0; i < 5; i++) ShownCard.fromJson(_kart('e$i', 'MID', 'silver'))];

  @override
  Future<AlbumState> saveShowcase(List<String> cardIds) async {
    if (hata != null) throw hata!;
    kayit = cardIds;
    return AlbumState.fromJson(durum = _durum(vitrin: cardIds));
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// `/api/game/inventory` cevabının gerçek biçimi (game_routes.dart)
class _Client implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation i) => i.memberName == #get && i.positionalArguments.first == '/game/inventory'
      ? Future<Map<String, dynamic>>.value({
          'cards': [_kart('a', 'GK', 'bronze'), _kart('a', 'GK', 'bronze'), _kart('b', 'MID', 'silver')],
        })
      : super.noSuchMethod(i);
}

void main() {
  late _Api api;
  setUpAll(loadV21Fonts);
  setUp(() => api = _Api());
  tearDown(() => AppLanguageController.instance.value = AppLanguage.tr);

  Future<void> ac(WidgetTester t, {Size boyut = const Size(390, 844), double yazi = 1, bool vitrin = false}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = boyut;
    addTearDown(t.view.reset);
    final r = GoRouter(initialLocation: AppRoutes.albums, routes: [
      GoRoute(
        path: AppRoutes.albums,
        builder: (_, _) => vitrin
            ? Scaffold(body: SingleChildScrollView(child: V21ShowcaseSection(scale: 1, debugApi: api)))
            : V21AlbumScreen(debugApi: api),
      ),
      GoRoute(path: AppRoutes.store, builder: (_, _) => const Text('MAĞAZA EKRANI')),
      GoRoute(path: AppRoutes.home, builder: (_, _) => const Text('ANA SAYFA')),
    ]);
    await t.pumpWidget(MaterialApp.router(
      routerConfig: r,
      builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(yazi), disableAnimations: true), child: w!),
    ));
    await t.pumpAndSettle();
  }

  test('vitrin seçimi: aynı oyuncunun kopyaları tek satır', () async {
    expect([for (final c in await AlbumApi(_Client()).owned()) c.cardId], ['a', 'b']);
  });

  Finder liste() => find.byType(Scrollable).first;

  testWidgets('setler, eksikler ve edinme yolları', (t) async {
    await ac(t);
    expect(api.view, isTrue, reason: 'yalnız albüm ekranı sayılır');
    expect(find.text('6/6'), findsOneWidget);
    expect(find.text('SET TAMAMLANDI'), findsOneWidget);
    final bronz = find.text('Eksik 1 bronz oyuncu: Bronz, Gümüş, Altın sandık · Standart Paket · Premium Paket · Kadro Paketi · Kadro görevleri');
    await t.scrollUntilVisible(bronz, 200, scrollable: liste());
    expect(find.text('Eksik 2 gümüş oyuncu: Standart Paket'), findsWidgets);
    expect(find.bySemanticsLabel('Oyuncu MID3, eksik'), findsOneWidget);
    expect(find.bySemanticsLabel('Oyuncu MID0, eksik'), findsNothing);
    final magaza = find.text('MAĞAZA').first;
    await t.ensureVisible(magaza);
    await t.pumpAndSettle();
    await t.tap(magaza);
    await t.pumpAndSettle();
    expect(find.text('MAĞAZA EKRANI'), findsOneWidget);
  });

  testWidgets('kapalı ve bağlantı hatası; yeniden deneyince açılır', (t) async {
    api.durum = {'open': false};
    await ac(t);
    expect(find.text('ALBÜMLER KAPALI'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    api
      ..hata = AppException.network()
      ..durum = _durum();
    await ac(t);
    expect(find.text('6/6'), findsNothing);
    api.hata = null;
    await t.tap(find.text('TEKRAR DENE'));
    await t.pumpAndSettle();
    expect(find.text('6/6'), findsOneWidget);
  });

  testWidgets('vitrin: en fazla 3 kart, sıra korunur, boş kayıt kaldırır', (t) async {
    await ac(t, vitrin: true);
    expect(find.byType(V21PlayerCard), findsNothing);
    Future<void> dokun(String k) async {
      await t.tap(find.byKey(Key(k)));
      await t.pumpAndSettle();
    }

    await dokun('vitrin-duzenle');
    for (final i in [3, 0, 1]) {
      await dokun('vitrin-e$i');
    }
    await dokun('vitrin-e2');
    expect(find.text('Vitrinde 3 kart var. Önce birini çıkar.'), findsOneWidget);
    await dokun('vitrin-kaydet');
    expect(api.kayit, ['e3', 'e0', 'e1']);
    expect(find.byType(V21PlayerCard), findsNWidgets(3));

    await dokun('vitrin-duzenle');
    for (final i in [3, 0, 1]) {
      await dokun('vitrin-e$i');
    }
    await dokun('vitrin-kaydet');
    expect(api.kayit, isEmpty);
    expect(find.byType(V21PlayerCard), findsNothing);
  });

  testWidgets('vitrin: kayıt hatasında pencere ve seçim kalır', (t) async {
    await ac(t, vitrin: true);
    await t.tap(find.byKey(const Key('vitrin-duzenle')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('vitrin-e2')));
    await t.pumpAndSettle();
    api.hata = AppException.network();
    await t.tap(find.byKey(const Key('vitrin-kaydet')));
    await t.pumpAndSettle();
    expect(find.text('Vitrin kaydedilemedi. Yeniden dene.'), findsOneWidget);
    expect(find.text('VİTRİN 1/3'), findsOneWidget);
    api.hata = null;
    await t.tap(find.byKey(const Key('vitrin-kaydet')));
    await t.pumpAndSettle();
    expect(api.kayit, ['e2']);
  });

  testWidgets('vitrin: kapalıyken yer kaplamaz', (t) async {
    api.durum = {'open': false};
    await ac(t, vitrin: true);
    expect(t.getSize(find.byType(V21ShowcaseSection)).height, 0);
  });

  for (final dil in AppLanguage.values) {
    for (final (boyut, yazi) in [(const Size(320, 568), 1.2), (const Size(430, 932), 1.0), (const Size(1280, 800), 1.2)]) {
      testWidgets('${dil.name} ${boyut.width.toInt()}x${boyut.height.toInt()} yazı $yazi taşmaz', (t) async {
        AppLanguageController.instance.value = dil;
        await ac(t, boyut: boyut, yazi: yazi);
        for (var i = 0; i < 10; i++) {
          await t.drag(liste(), const Offset(0, -300));
          await t.pumpAndSettle();
        }
        await t.pumpWidget(const SizedBox.shrink());
        await ac(t, boyut: boyut, yazi: yazi, vitrin: true);
        await t.tap(find.byKey(const Key('vitrin-duzenle')));
        await t.pumpAndSettle();
        expect(find.byKey(const Key('vitrin-kaydet')).hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }
}
