import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/features/account/account_deletion.dart';
import 'package:futbol_card/ui_v21/screens/inner/v21_delete_account_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ui_v21/v21_test_support.dart';

/// 072 — hesap silme ekranı: onaysız ve şifresiz istek gitmez, engeller
/// görünür, hata silinmiş gibi davranmaz, küçük ekranda taşmaz.

class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Api extends AccountApi {
  _Api({this.activeMatch = false, this.paidGems = 0}) : super(_NoApi());
  final bool activeMatch;
  final int paidGems;
  final istekler = <Map<String, dynamic>>[];
  AppException? hata;

  @override
  Future<Map<String, dynamic>> info() async => {
    'active_match': activeMatch,
    'is_admin': false,
    'providers': <String>[],
    'paid_gems': paidGems,
    'purchases': 0,
  };

  @override
  Future<Map<String, dynamic>> delete(Map<String, dynamic> proof) async {
    final h = hata;
    if (h != null) throw h;
    istekler.add(proof);
    return {'deleted': true};
  }
}

void main() {
  setUpAll(() async {
    dotenv.loadFromString(envString: 'ENABLE_LOGGING=false');
    await loadV21Fonts();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => getIt.reset());

  test('onaysız ve boş şifreyle istek gitmez; hata silindi saymaz', () async {
    final api = _Api();
    final c = AccountDeletionController(api);
    await c.load();
    expect(await c.deleteWithPassword('x'), isFalse, reason: 'onay yok');
    c.setConfirmed(true);
    expect(await c.deleteWithPassword(''), isFalse);
    expect(c.error, 'Şifreni yaz.');
    api.hata = const AppException(type: AppErrorType.server, message: 'x', technicalDetail: 'reauth_failed');
    expect(await c.deleteWithPassword('yanlis'), isFalse);
    expect(c.deleted, isFalse);
    expect(c.error, startsWith('Kimlik doğrulanamadı'));
    expect(api.istekler, isEmpty);
    api.hata = null;
    expect(await c.deleteWithPassword('dogru'), isTrue);
    expect(api.istekler.single, {'password': 'dogru'});
    expect(await c.deleteWithPassword('dogru'), isFalse, reason: 'ikinci kez gönderilmez');
  });

  Future<void> kur(WidgetTester t, _Api api, Size size) async {
    getIt.registerSingleton<AccountApi>(api);
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: V21DeleteAccountScreen()));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  for (final size in [const Size(320, 568), const Size(390, 844), const Size(1024, 768)]) {
    testWidgets('açık uyarı, son onay penceresi, taşma yok ${size.width.round()}', (t) async {
      final api = _Api(paidGems: 40);
      await kur(t, api, size);
      expect(t.takeException(), isNull);
      expect(find.byKey(const Key('ucretli-uyari')), findsOneWidget);
      await t.ensureVisible(find.byKey(const Key('silme-onayi')));
      await t.tap(find.byKey(const Key('silme-onayi')));
      await t.enterText(find.byKey(const Key('silme-sifre')), 'dogru');
      await t.pump();
      await t.ensureVisible(find.byKey(const Key('hesabi-sil')));
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.byKey(const Key('hesabi-sil')));
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('HESAP SİLİNSİN Mİ?'), findsOneWidget);
      await t.tap(find.text('VAZGEÇ'));
      await t.pump(const Duration(milliseconds: 600));
      expect(api.istekler, isEmpty, reason: 'vazgeçince silinmez');
      await t.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('süren maçta silme formu yerine engel', (t) async {
    await kur(t, _Api(activeMatch: true), const Size(390, 844));
    expect(find.byKey(const Key('silme-engeli')), findsOneWidget);
    expect(find.byKey(const Key('hesabi-sil')), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
