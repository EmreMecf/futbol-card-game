import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/features/monetization/purchase/store_client.dart';

void main() {
  test('test store offers only known products and charges nothing', () async {
    final store = SimulatedStoreClient();
    final prices = await store.prices({'gems_starter_100', 'unknown'});
    expect(prices.keys, ['gems_starter_100']);
    expect(prices['gems_starter_100']!.rawPrice, 0);
    expect(prices['gems_starter_100']!.price, contains('TEST'));
    expect(await store.buy('unknown', consumable: true, accountId: 'test'), isFalse);
  });

  test('simulated purchase emits unique test token and is cleared on completion', () async {
    final store = SimulatedStoreClient();
    final first = store.updates.first;
    expect(await store.buy('gems_starter_100', consumable: true, accountId: 'test'), isTrue);
    final p = (await first).single;
    expect(p.status, StorePurchaseStatus.purchased);
    expect(p.purchaseToken, matches(r'^test:gems_starter_100:[a-f0-9]{32}$'));
    expect(await store.unfinished({'gems_starter_100'}), hasLength(1));
    await store.complete(p, consume: true);
    expect(await store.unfinished({'gems_starter_100'}), isEmpty);
    final next = store.updates.first;
    await store.buy('gems_starter_100', consumable: true, accountId: 'test');
    expect((await next).single.purchaseToken, isNot(p.purchaseToken));
  });
}
