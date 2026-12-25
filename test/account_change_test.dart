import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/account_caches.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/storage/token_storage.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/features/hub/arena_hub.dart';
import 'package:futbol_card/features/items/cosmetics/equipped_cosmetics.dart';
import 'package:futbol_card/features/items/domain/items_repository.dart';
import 'package:shared_models/shared_models.dart';

/// Hesap değişince önceki oyuncunun avatarı ve rozetleri kalmaz.

class _Items implements ItemsRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Depo implements TokenStorage {
  @override
  dynamic noSuchMethod(Invocation invocation) async {}
}

UserModel _user(String id) =>
    UserModel.fromJson({'id': id, 'username': id, 'email': '$id@test.local', 'created_at': '2026-01-01T00:00:00Z'});
const _jeton = AuthTokens(accessToken: 'a', refreshToken: 'r');

void main() {
  setUpAll(() => dotenv.loadFromString(envString: 'ENABLE_LOGGING=false'));
  tearDown(getIt.reset);

  test('oturum sunucuda reddedilince (çıkış düğmesi olmadan) avatar ve rozetler boşalır', () async {
    final kozmetik = EquippedCosmetics(_Items());
    getIt.registerSingleton<EquippedCosmetics>(kozmetik);
    final oturum = SessionManager(_Depo());
    clearCachesOnAccountChange(oturum);

    await oturum.save(tokens: _jeton, user: _user('ayse'));
    kozmetik.apply(const {'avatar': 'aslan'});
    ArenaHub.seasonBadge.value = 3;
    ArenaHub.socialBadge.value = 2;

    // Aynı hesabın bakiyesi değişince görseller yerinde kalır
    await oturum.updateUser(_user('ayse').copyWith(coins: 5));
    expect(kozmetik.avatar, 'aslan');
    expect(ArenaHub.seasonBadge.value, 3);

    await oturum.clear();
    expect(kozmetik.avatar, isNull);
    expect((ArenaHub.seasonBadge.value, ArenaHub.socialBadge.value), (0, 0));

    // Çıkış olmadan doğrudan hesap değişimi
    await oturum.save(tokens: _jeton, user: _user('ayse'));
    kozmetik.apply(const {'avatar': 'aslan'});
    await oturum.save(tokens: _jeton, user: _user('burak'));
    expect(kozmetik.avatar, isNull);
  });
}
