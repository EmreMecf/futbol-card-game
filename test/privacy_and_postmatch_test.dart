import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/features/monetization/monetization_api.dart';
import 'package:futbol_card/features/monetization/monetization_models.dart';
import 'package:futbol_card/features/monetization/rewarded_ad_controller.dart';
import 'package:futbol_card/features/monetization/rewarded_ad_provider.dart';
import 'package:futbol_card/ui_v21/screens/monetization/v21_ad_widgets.dart';
import 'package:futbol_card/ui_v21/screens/monetization/v21_privacy_section.dart';
import 'package:material_ui/material_ui.dart';

/// Görev 1: ayarlardaki gizlilik bölümü ve maç sonu isteğe bağlı teklif.

class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Api extends MonetizationApi {
  _Api() : super(_NoApi());
  bool personalized = false;
  bool analytics = false;
  bool fail = false;
  final saved = <(String, bool, String)>[];
  Map<String, dynamic> postMatch = {
    'placement': 'post_match_coins',
    'eligible': false,
    'reason': 'match_not_eligible',
    'reward': {'type': 'coins', 'amount': 50},
    'remaining_today': 1,
  };

  @override
  Future<Map<String, dynamic>> privacy() async {
    if (fail) throw Exception('ağ');
    return {'personalized_ads': personalized, 'analytics': analytics};
  }

  @override
  Future<Map<String, dynamic>> setPrivacy(String purpose, bool granted, String policyVersion) async {
    saved.add((purpose, granted, policyVersion));
    if (purpose == 'analytics') {
      analytics = granted;
    } else {
      personalized = granted;
    }
    return {'personalized_ads': personalized, 'analytics': analytics};
  }

  @override
  Future<AdStatus> status() async => AdStatus.fromJson({
    'placements': {
      'post_match_coins': postMatch,
      'post_match_gems': {...postMatch, 'placement': 'post_match_gems', 'reward': {'type': 'gems', 'amount': 2}},
    },
  });
}

class _Provider extends NoAdProvider {
  _Provider({this.ump = false});
  final bool ump;
  @override
  Future<bool> privacyOptionsRequired() async => ump;
}

Widget _app(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  late _Api api;

  setUp(() async {
    await getIt.reset();
    api = _Api();
    getIt.registerSingleton<MonetizationApi>(api);
    getIt.registerFactory<RewardedAdController>(() => RewardedAdController(api, const NoAdProvider()));
  });
  tearDown(() => getIt.reset());

  testWidgets('gizlilik: varsayılan kapalı; açınca sürümlü rıza sunucuya gider', (tester) async {
    await tester.pumpWidget(_app(V21PrivacySection(provider: _Provider())));
    await tester.pumpAndSettle();
    expect(find.text('Kişiselleştirilmiş reklam'), findsOneWidget);
    expect(find.byKey(const Key('ump-gizlilik')), findsNothing);
    await tester.tap(find.bySemanticsLabel('Kişiselleştirilmiş reklam').last);
    await tester.pumpAndSettle();
    expect(api.saved, [('personalized_ads', true, kPrivacyTextVersion)]);
  });

  testWidgets('gizlilik: analitik rızası ayrı; varsayılan kapalı ve geri alınabilir', (tester) async {
    await tester.pumpWidget(_app(V21PrivacySection(provider: _Provider())));
    await tester.pumpAndSettle();
    final anahtar = find.byKey(const Key('analitik-rizasi'));
    await tester.ensureVisible(anahtar);
    await tester.tap(anahtar);
    await tester.pumpAndSettle();
    await tester.tap(anahtar);
    await tester.pumpAndSettle();
    expect(api.saved, [('analytics', true, kPrivacyTextVersion), ('analytics', false, kPrivacyTextVersion)]);
    expect(api.personalized, isFalse, reason: 'reklam rızası etkilenmez');
  });

  testWidgets('gizlilik: UMP gerekiyorsa seçenek düğmesi görünür', (tester) async {
    await tester.pumpWidget(_app(V21PrivacySection(provider: _Provider(ump: true))));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ump-gizlilik')), findsOneWidget);
  });

  testWidgets('gizlilik: sunucu yoksa bölüm çizilmez', (tester) async {
    api.fail = true;
    await tester.pumpWidget(_app(V21PrivacySection(provider: _Provider())));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gizlilik-bolumu')), findsNothing);
  });

  testWidgets('maç sonu: hak varsa isteğe bağlı düğme; reklam kendiliğinden açılmaz', (tester) async {
    await tester.pumpWidget(_app(const V21PostMatchAdOffer(matchId: 'm1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reklam-post_match_coins')), findsOneWidget);
    expect(find.text('+50 ALTIN'), findsOneWidget);
    expect(find.byKey(const Key('reklam-post_match_gems')), findsOneWidget);
    expect(find.text('+2 ELMAS'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('reklam-durum')), findsNothing);
  });

  testWidgets('maç sonu: özellik kapalı ya da hak yoksa hiçbir şey yok', (tester) async {
    for (final durum in [
      {...api.postMatch, 'reason': 'feature_disabled'},
      {...api.postMatch, 'remaining_today': 0, 'reason': 'daily_limit'},
    ]) {
      api.postMatch = durum;
      await tester.pumpWidget(_app(V21PostMatchAdOffer(key: UniqueKey(), matchId: 'm1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reklam-post_match_coins')), findsNothing);
      expect(find.byKey(const Key('reklam-post_match_gems')), findsNothing);
    }
  });
}
