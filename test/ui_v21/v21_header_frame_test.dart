// ANA EKRAN BAŞLIĞI: giyilen profil çerçevesi seviye dairesinin çevresinde
// görünür; çerçeve yoksa daire aynen kalır.
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/storage/token_storage.dart';
import 'package:futbol_card/features/items/cosmetics/equipped_cosmetics.dart';
import 'package:futbol_card/features/items/domain/items_repository.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

class _Depo extends TokenStorage {
  Map<String, dynamic>? _k;
  @override
  Future<String?> readAccessToken() async => 'a';
  @override
  Future<String?> readRefreshToken() async => 'r';
  @override
  Future<void> saveTokens({required String accessToken, required String refreshToken}) async {}
  @override
  Future<void> saveUser(Map<String, dynamic> user) async => _k = user;
  @override
  Future<Map<String, dynamic>?> readUser() async => _k;
  @override
  Future<void> clear() async => _k = null;
}

class _Esyalar implements ItemsRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  late EquippedCosmetics giyilen;

  setUp(() async {
    await getIt.reset();
    final oturum = SessionManager(_Depo());
    await oturum.save(
      tokens: const AuthTokens(accessToken: 'a', refreshToken: 'r'),
      user: const UserModel(id: 'u1', username: 'Oyuncu'),
    );
    giyilen = EquippedCosmetics(_Esyalar());
    getIt
      ..registerSingleton<SessionManager>(oturum)
      ..registerSingleton<EquippedCosmetics>(giyilen);
  });

  tearDown(() => getIt.reset());

  Future<void> baslik(WidgetTester t) => t.pumpWidget(
    const MaterialApp(
      home: Scaffold(
        body: V21GameHeader(username: 'Oyuncu', userId: 'u1', level: 3),
      ),
    ),
  );

  testWidgets('giyilen lig çerçevesi (paletli) seviye dairesinin çevresinde', (t) async {
    giyilen.apply(const {'frame': 'frame_league_usta'});
    await baslik(t);
    expect(find.byKey(const Key('cerceve-frame_league_usta')), findsOneWidget);
    expect(find.byType(V21LevelBadge), findsOneWidget);
  });

  testWidgets('çizimli çerçeve görselle çizilir; çıkarınca anında kaybolur', (t) async {
    giyilen.apply(const {'frame': 'frame_neon'});
    await baslik(t);
    expect(find.byKey(const Key('cerceve-frame_neon')), findsOneWidget);
    giyilen.apply(const {});
    await t.pump();
    expect(find.byKey(const Key('cerceve-frame_neon')), findsNothing);
    expect(find.byType(V21LevelBadge), findsOneWidget);
  });

  testWidgets('seçilen avatar başlıkta anında değişir ve çerçeve korunur', (t) async {
    giyilen.apply(const {'frame': 'frame_neon'});
    await baslik(t);
    expect(find.byType(V21LevelBadge), findsOneWidget);
    giyilen.apply(const {'frame': 'frame_neon', 'avatar': 'avatar_09'});
    await t.pump();
    expect(find.byKey(const Key('avatar-portrait-avatar_09')), findsOneWidget);
    expect(find.byKey(const Key('cerceve-frame_neon')), findsOneWidget);
    expect(find.byType(V21LevelBadge), findsNothing);
    giyilen.apply(const {'avatar': 'avatar_01'});
    await t.pump();
    expect(find.byKey(const Key('avatar-portrait-avatar_01')), findsOneWidget);
    expect(find.byKey(const Key('avatar-portrait-avatar_09')), findsNothing);
  });

  testWidgets('kimlik verilmezse (eski kullanım) başlık aynen kalır', (t) async {
    giyilen.apply(const {'frame': 'frame_neon'});
    await t.pumpWidget(
      const MaterialApp(home: Scaffold(body: V21GameHeader(username: 'Oyuncu', level: 3))),
    );
    expect(find.byKey(const Key('cerceve-frame_neon')), findsNothing);
  });
}
