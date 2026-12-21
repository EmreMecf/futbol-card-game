import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/features/energy/match_energy.dart';
import 'package:futbol_card/features/monetization/monetization_api.dart';
import 'package:futbol_card/features/monetization/monetization_models.dart';
import 'package:futbol_card/features/monetization/rewarded_ad_controller.dart';
import 'package:futbol_card/features/monetization/rewarded_ad_provider.dart';
import 'package:futbol_card/ui_v21/screens/match/v21_match_energy.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> durum({
  int energy = 7,
  int drinks = 1,
  int today = 0,
  bool enabled = true,
  Duration next = const Duration(minutes: 12),
}) {
  final now = DateTime.now().toUtc();
  return {
    'enabled': enabled,
    'energy': energy,
    'max': 10,
    'refill_minutes': 30,
    'loss_cost': 1,
    'next_at': energy >= 10 ? null : now.add(next).toIso8601String(),
    'drinks': drinks,
    'drink_max': 10,
    'drink_energy': 3,
    'drink_gems': 20,
    'drinks_today': today,
    'daily_limit': 2,
    'server_time': now.toIso8601String(),
  };
}

class _Api implements MatchEnergyApi {
  Map<String, dynamic> cevap;
  AppException? hata;
  final anahtarlar = <String>[];
  int? fiyat;
  _Api(this.cevap);

  @override
  ApiClient get api => throw UnimplementedError();
  @override
  Future<Map<String, dynamic>> status() async => cevap;
  @override
  Future<Map<String, dynamic>> buyDrink(int expectedGems, {required String key}) async {
    anahtarlar.add(key);
    fiyat = expectedGems;
    if (hata != null) throw hata!;
    return cevap = {...cevap, 'drinks': (cevap['drinks'] as int) + 1, 'gems_after': 30, 'paid_gems_after': 0};
  }

  @override
  Future<Map<String, dynamic>> drink({required String key}) async {
    anahtarlar.add(key);
    if (hata != null) throw hata!;
    cevap = durum(energy: (cevap['energy'] as int) + 3, drinks: (cevap['drinks'] as int) - 1, today: 1);
    return {'match_energy': cevap['energy']};
  }
}

class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _AdApi extends MonetizationApi {
  _AdApi() : super(_NoApi());
  @override
  Future<AdStatus> status() async => AdStatus.fromJson({
    'placements': {
      'energy_refill': {
        'placement': 'energy_refill',
        'eligible': true,
        'reward': {'type': 'match_energy', 'amount': 1},
        'remaining_today': 3,
      },
    },
  });
}

void main() {
  late _Api api;
  late MatchEnergyController c;

  Future<void> kur(Map<String, dynamic> d) async {
    api = _Api(d);
    c = MatchEnergyController(api);
    getIt.registerSingleton<MatchEnergyController>(c);
    await c.refresh();
  }

  tearDown(() async {
    if (getIt.isRegistered<MatchEnergyController>()) {
      c.dispose();
      await getIt.unregister<MatchEnergyController>();
    }
  });

  test('sunucu kapattıysa hiçbir şey gösterilmez', () async {
    await kur(durum(enabled: false));
    expect(c.value, isNull);
  });

  test('içecek kullanınca enerji ve çanta güncellenir', () async {
    await kur(durum(energy: 0));
    expect(c.value!.isEmpty, isTrue);
    expect(await c.drink(), isTrue);
    expect(c.value!.energy, 3);
    expect(c.value!.drinks, 0);
    expect(c.value!.canDrink, isFalse);
  });

  test('dolu enerjide ve günlük sınırda içecek kullanılamaz', () async {
    await kur(durum(energy: 10));
    expect(c.value!.canDrink, isFalse);
    expect(c.untilNext, isNull);
    api.cevap = durum(energy: 4, today: 2);
    await c.refresh();
    expect(c.value!.canDrink, isFalse);
  });

  test('ağ hatasında satın alma AYNI anahtarla yeniden denenir (çift ödeme yok)', () async {
    await kur(durum());
    api.hata = AppException.network();
    expect(await c.buyDrink(), isFalse);
    api.hata = null;
    expect(await c.buyDrink(), isTrue);
    expect(api.fiyat, 20);
    expect(api.anahtarlar.toSet(), hasLength(1));
    // Yeni satın alma yeni anahtar alır
    await c.buyDrink();
    expect(api.anahtarlar.toSet(), hasLength(2));
  });

  test('elmas yetmezse açık mesaj', () async {
    await kur(durum());
    api.hata = const AppException(message: 'x', technicalDetail: 'not_enough_gems');
    expect(await c.buyDrink(), isFalse);
    expect(c.error, 'Yeterli elmas yok.');
    expect(c.value!.drinks, 1);
  });

  testWidgets('enerji bitince reklam teklifi görünür; enerji varken görünmez', (t) async {
    getIt.registerFactory<RewardedAdController>(() => RewardedAdController(_AdApi(), const NoAdProvider()));
    addTearDown(() => getIt.unregister<RewardedAdController>());
    await kur(durum(energy: 0));
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: V21MatchEnergyPill())));
    await t.tap(find.byKey(const Key('mac-enerjisi')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('reklam-energy_refill')), findsOneWidget);
    expect(find.text('+1 ENERJİ'), findsOneWidget);
    expect(t.takeException(), isNull);
    api.cevap = durum(energy: 1);
    await c.refresh();
    await t.pump();
    expect(find.byKey(const Key('reklam-energy_refill')), findsNothing);
    await t.pumpWidget(const SizedBox());
    c.dispose();
    await getIt.unregister<MatchEnergyController>();
  });

  for (final w in [320.0, 390.0]) {
    testWidgets('hap, pencere, mağaza kartı ve maç sonu satırı ${w.toInt()} px ekrana sığar', (t) async {
      t.view.physicalSize = Size(w, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await kur(durum(energy: 0, drinks: 2));
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                V21MatchEnergyPill(scale: w / 390),
                V21EnergyStoreCard(scale: w / 390),
                V21MatchEnergyLossLine(scale: w / 390),
              ],
            ),
          ),
        ),
      );
      await t.pump();
      expect(find.text('0/10'), findsNWidgets(3));
      expect(find.byKey(const Key('magaza-enerji')), findsOneWidget);
      expect(find.text('-1 ENERJİ'), findsOneWidget);

      await t.tap(find.byKey(const Key('mac-enerjisi')));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('ENERJİ'), findsOneWidget);
      expect(find.textContaining('Sonraki enerji: 11:'), findsOneWidget);
      await t.tap(find.byKey(const Key('enerji-kullan')).last);
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('3/10'), findsNWidgets(4));
      expect(find.text('Maç enerjin 3 oldu.'), findsWidgets);
      expect(t.takeException(), isNull);
      await t.tap(find.text('KAPAT'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.pumpWidget(const SizedBox());
      c.dispose();
      await getIt.unregister<MatchEnergyController>();
    });
  }
}
