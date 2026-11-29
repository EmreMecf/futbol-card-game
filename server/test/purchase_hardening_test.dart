import 'dart:convert';

import 'package:futbol_card_server/config/env.dart';
import 'package:futbol_card_server/monetization/purchase_events.dart';
import 'package:futbol_card_server/monetization/purchase_routes.dart';
import 'package:futbol_card_server/monetization/purchase_verifier.dart';
import 'package:futbol_card_server/monetization/purchase_worker.dart';
import 'package:test/test.dart';

/// 066 — bildirim türleri, kısmi iade, onay yeniden deneme, mutabakat ve
/// test sağlayıcısının üretimde kapalı oluşu.

const _oyuncu = '11111111-2222-3333-4444-555555555555';

class FakeSql {
  final calls = <(String, Map<String, dynamic>?)>[];
  final answers = <String, Object?>{};

  Future<Object?> call(String sql, {Map<String, dynamic>? params}) async {
    calls.add((sql, params));
    for (final e in answers.entries) {
      if (sql.contains(e.key)) return e.value;
    }
    return <String, dynamic>{'status': 'granted'};
  }

  Iterable<(String, Map<String, dynamic>?)> of(String fn) => calls.where((c) => c.$1.contains(fn));
}

String _jws(Map<String, dynamic> p) => 'a.${base64Url.encode(utf8.encode(jsonEncode(p))).replaceAll('=', '')}.c';

/// Sahte Google: ürün cevabı ve onay durum kodu
class FakeGoogle {
  Map<String, dynamic> product = {
    'purchaseState': 0,
    'orderId': 'GPA.1',
    'obfuscatedExternalAccountId': _oyuncu,
    'quantity': 1,
  };
  int ackStatus = 200;
  List<Map<String, dynamic>> voided = [];
  final urls = <String>[];

  GooglePlayPurchaseVerifier get v => GooglePlayPurchaseVerifier(
        packageName: 'com.futbolcard.futbol_card',
        clientEmail: 'x@y',
        privateKeyPem: '',
        tokenProvider: () async => 't',
        http: (method, url, headers, body) async {
          urls.add('$method $url');
          if (url.path.endsWith(':acknowledge')) return (ackStatus, '');
          if (url.path.endsWith('voidedpurchases')) return (200, jsonEncode({'voidedPurchases': voided}));
          return (200, jsonEncode(product));
        },
      );
}

AppStorePurchaseVerifier _apple(Map<String, dynamic> Function() tx) => AppStorePurchaseVerifier(
      bundleId: 'com.futbolcard.futbolCard',
      keyId: 'k',
      issuerId: 'i',
      privateKeyPem: '',
      jwtProvider: () => 'jwt',
      http: (method, url, headers, body) async => (200, jsonEncode({'signedTransactionInfo': _jws(tx())})),
    );

Map<String, dynamic> _tx([Map<String, dynamic> ek = const {}]) => {
      'bundleId': 'com.futbolcard.futbolCard',
      'productId': 'gems_starter_100',
      'transactionId': '2000001',
      'appAccountToken': _oyuncu,
      'type': 'Consumable',
      ...ek,
    };

void main() {
  group('Test sağlayıcı üretimde çalışamaz', () {
    test('yalnız açıkça local/staging', () {
      expect(Env.testProvidersAllowed('local', 'true'), isTrue);
      expect(Env.testProvidersAllowed('staging', 'true'), isTrue);
      for (final asama in ['production', '', 'prod', 'Staging', 'development']) {
        expect(Env.testProvidersAllowed(asama, 'true'), isFalse, reason: asama);
      }
      expect(Env.testProvidersAllowed('staging', 'false'), isFalse);
    });

    test('üretim aşamasında istenirse sunucu açılmaz', () {
      final ortam = {'JWT_SECRET': 'x' * 40, 'DB_PASSWORD': 'guclu-bir-sifre'};
      expect(Env.productionProblems(ortam), isEmpty);
      for (final ek in [
        {'MONETIZATION_TEST_PROVIDERS': 'true'},
        {'MONETIZATION_TEST_PROVIDERS': 'true', 'DEPLOY_STAGE': 'production'},
      ]) {
        expect(Env.productionProblems({...ortam, ...ek}).single, contains('MONETIZATION_TEST_PROVIDERS'));
      }
      expect(
          Env.productionProblems({...ortam, 'MONETIZATION_TEST_PROVIDERS': 'true', 'DEPLOY_STAGE': 'staging'}), isEmpty);
    });
  });

  group('Google bildirimleri', () {
    test('satın alındı: ödül sunucuda, adet ve onay jetonuyla', () async {
      final sql = FakeSql();
      final g = FakeGoogle()..product['quantity'] = 2;
      final r = await handleGoogleNotification(sql.call, g.v, {
        'packageName': 'com.futbolcard.futbol_card',
        'oneTimeProductNotification': {'notificationType': 1, 'purchaseToken': 'tok', 'sku': 'gems_starter_100'},
      });
      expect(r, 'granted');
      final p = sql.of('purchase_grant_verified').single.$2!;
      expect(p['u'], _oyuncu);
      expect(p['adet'], 2);
      expect(p['ack'], 'tok');
      expect(p['h'], purchaseTokenHash('tok'));
    });

    test('iptal: bekleyen kayıt iptal; yanlış paket ve test bildirimi yok sayılır', () async {
      final sql = FakeSql();
      final g = FakeGoogle();
      expect(
          await handleGoogleNotification(sql.call, g.v, {
            'oneTimeProductNotification': {'notificationType': 2, 'purchaseToken': 'tok', 'sku': 's'},
          }),
          'cancelled');
      expect(sql.of('purchase_cancel_pending'), hasLength(1));
      sql.calls.clear();
      expect(await handleGoogleNotification(sql.call, g.v, {'packageName': 'com.baska'}), 'wrong_package');
      expect(await handleGoogleNotification(sql.call, g.v, {'testNotification': {}}), 'ignored');
      expect(sql.calls, isEmpty);
    });

    test('tam iade', () async {
      final sql = FakeSql();
      await handleGoogleNotification(sql.call, FakeGoogle().v, {
        'voidedPurchaseNotification': {'orderId': 'GPA.1', 'purchaseToken': 'tok', 'refundType': 1},
      });
      expect(sql.of('purchase_refund(').single.$2!['tx'], 'GPA.1');
      expect(sql.of('purchase_partial_refund'), isEmpty);
    });

    test('kısmi iade: yalnız iade edilen adet', () async {
      final sql = FakeSql()..answers['from purchase_transactions'] = {'product': 'gems_starter_100', 'quantity': 3};
      final g = FakeGoogle()..product['refundableQuantity'] = 2;
      await handleGoogleNotification(sql.call, g.v, {
        'voidedPurchaseNotification': {'orderId': 'GPA.1', 'purchaseToken': 'tok', 'refundType': 2},
      });
      expect(sql.of('purchase_partial_refund').single.$2!['u'], 1);
      expect(sql.of('purchase_refund('), isEmpty);
    });

    test('onay 400 dönse bile yalnız mağaza "onaylı" derse başarı', () async {
      final g = FakeGoogle()..ackStatus = 400;
      const claim = PurchaseClaim(platform: 'android', storeProductId: 's', userId: _oyuncu, purchaseToken: 'tok');
      const v = VerifiedPurchase(storeTransactionId: 'x', storeProductId: 's', state: 'purchased', environment: 'x');
      await expectLater(g.v.acknowledge(claim, v), throwsA(isA<PurchaseVerificationException>()));
      g.product['consumptionState'] = 1;
      await g.v.acknowledge(claim, v);
    });
  });

  group('Apple bildirimleri', () {
    test('oransal iade kısmi uygulanır', () async {
      final sql = FakeSql();
      final r = await handleAppleNotification(
          sql.call,
          _apple(() => _tx({'revocationDate': 1, 'revocationType': 'REFUND_PRORATED', 'revocationPercentage': 40000})),
          'REFUND',
          '2000001');
      expect(r, 'partial');
      expect(sql.of('purchase_partial_refund').single.$2!['o'], 40000);
    });

    test('bildirim "iade" dese de Apple demiyorsa dokunulmaz', () async {
      final sql = FakeSql();
      expect(await handleAppleNotification(sql.call, _apple(_tx), 'REFUND', '2000001'), 'not_revoked');
      expect(sql.calls, isEmpty);
    });

    test('iadenin geri alınması: yalnız Apple artık geri alınmış demiyorsa', () async {
      final sql = FakeSql();
      expect(
          await handleAppleNotification(
              sql.call, _apple(() => _tx({'revocationDate': 1})), 'REFUND_REVERSED', '2000001'),
          'still_revoked');
      expect(sql.calls, isEmpty);
      expect(await handleAppleNotification(sql.call, _apple(_tx), 'REFUND_REVERSED', '2000001'), 'reinstated');
      expect(sql.of('purchase_reinstate'), hasLength(1));
    });

    test('ONE_TIME_CHARGE ödülü verir; tüketim isteği yalnız kaydedilir', () async {
      final sql = FakeSql();
      expect(await handleAppleNotification(sql.call, _apple(_tx), 'ONE_TIME_CHARGE', '2000001'), 'granted');
      expect(sql.of('purchase_grant_verified').single.$2!['ack'], isNull);
      expect(await handleAppleNotification(sql.call, _apple(_tx), 'CONSUMPTION_REQUEST', '2000001'), 'logged');
    });

    test('abonelik türü reddedilir', () async {
      const claim = PurchaseClaim(
          platform: 'ios', storeProductId: 'gems_starter_100', userId: _oyuncu, transactionId: '2000001');
      await expectLater(
          _apple(() => _tx({'type': 'Auto-Renewable Subscription'})).verify(claim),
          throwsA(isA<PurchaseVerificationException>().having((e) => e.code, 'code', 'wrong_product')));
    });
  });

  group('İşçi', () {
    Map<String, dynamic> is_(String id) => {
          'job_id': id,
          'purchase_id': 'p-$id',
          'platform': 'android',
          'store_product_id': 's',
          'purchase_token': 'gizli-jeton',
        };

    test('onay başarılıysa işaretlenir', () async {
      final sql = FakeSql()..answers['purchase_jobs_claim'] = [is_('1')];
      final w = PurchaseWorker(sql.call, PurchaseVerifiers([FakeGoogle().v]));
      expect(await w.runAckJobs(), (1, 0));
      expect(sql.of('purchase_mark_acknowledged').single.$2!['id'], 'p-1');
    });

    test('başarısızsa yeniden denenmek üzere bırakılır; hata metninde jeton yok', () async {
      final sql = FakeSql()..answers['purchase_jobs_claim'] = [is_('2')];
      final g = FakeGoogle()..ackStatus = 500;
      final w = PurchaseWorker(sql.call, PurchaseVerifiers([g.v]), log: (_) {});
      expect(await w.runAckJobs(), (0, 1));
      expect(sql.of('purchase_job_failed').single.$2!['e'], 'acknowledge_failed');
      expect(sql.of('purchase_mark_acknowledged'), isEmpty);
    });

    test('doğrulayıcı yoksa iş alınmaz', () async {
      final sql = FakeSql();
      expect(await PurchaseWorker(sql.call, PurchaseVerifiers(const [])).runAckJobs(), (0, 0));
      expect(sql.calls, isEmpty);
    });

    test('mutabakat: kaçan Google iadesi ve Apple iadesi uygulanır', () async {
      final sql = FakeSql()..answers['purchase_reconcile_batch'] = ['2000001'];
      final g = FakeGoogle()
        ..voided = [
          {'orderId': 'GPA.9', 'purchaseToken': 'tok'}
        ];
      final w = PurchaseWorker(
          sql.call, PurchaseVerifiers([g.v, _apple(() => _tx({'revocationDate': 1, 'revocationReason': 1}))]));
      await w.reconcile();
      expect(sql.of('purchase_refund(').map((c) => c.$2!['tx']), ['GPA.9', '2000001']);
      expect(g.urls.any((u) => u.contains('voidedpurchases') && u.contains('includeQuantityBasedPartialRefund=true')),
          isTrue);
    });
  });
}
