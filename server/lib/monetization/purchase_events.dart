import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../utils/row_mappers.dart';
import 'purchase_verifier.dart';

/// Veritabanı çağrısı (`Database.scalar`; testte sahte verilir)
typedef SqlCall = Future<Object?> Function(String sql, {Map<String, dynamic>? params});

final _uuid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

String purchaseTokenHash(String v) => sha256.convert(utf8.encode(v)).toString();

/// Mağazanın onayladığı satın almayı ver. Android'de onay (acknowledge) işi
/// ödülle AYNI veritabanı işleminde kuyruğa girer.
Future<Map<String, dynamic>> grantPurchase(SqlCall sql, PurchaseClaim claim, VerifiedPurchase v) async =>
    RowMappers.asMap(await sql(
      'select purchase_grant_verified(@u::uuid, @p, @urun, @tx, @h, @env, @st, @fiyat, @kur, @adet, @ack)',
      params: {
        'u': claim.userId,
        'p': claim.platform,
        'urun': v.storeProductId,
        'tx': v.storeTransactionId,
        'h': claim.platform == 'ios' ? null : purchaseTokenHash(claim.tokenOrTxForHash),
        'env': v.environment,
        'st': v.state,
        'fiyat': v.priceMicros,
        'kur': v.currency,
        'adet': v.quantity,
        'ack': claim.platform == 'android' && v.state == 'purchased' ? claim.purchaseToken : null,
      },
    ));

/// Google iade kaydı (RTDN ya da Voided Purchases). Adet bazlı kısmi iadede
/// kalan iade edilebilir adet mağazadan sorulur; yalnız fark geri alınır.
Future<void> applyGoogleVoided(SqlCall sql, GooglePlayPurchaseVerifier? google,
    {required String orderId, String? token, required bool partial, required String reason}) async {
  if (!partial) {
    await sql("select purchase_refund('android', @tx, 'refunded', @r)", params: {'tx': orderId, 'r': reason});
    return;
  }
  final ham = await sql(
      "select jsonb_build_object('product', p.google_product_id, 'quantity', t.quantity) "
      "from purchase_transactions t join product_catalog p on p.id = t.product_id "
      "where t.platform = 'android' and t.store_transaction_id = @tx",
      params: {'tx': orderId});
  if (ham == null || google == null || token == null) return;
  final satir = RowMappers.asMap(ham);
  final adet = (satir['quantity'] as num?)?.toInt() ?? 1;
  final kalan = await google.refundableQuantity('${satir['product']}', token);
  if (kalan == null || kalan >= adet) return;
  await sql("select purchase_partial_refund('android', @tx, @u, null, @r)",
      params: {'tx': orderId, 'u': adet - kalan, 'r': reason});
}

/// RTDN mesajı. Paket adı uyuşmuyorsa yok sayılır.
///   oneTimeProductNotification 1 (satın alındı): ödül SUNUCUDA verilir
///     (istemci kapanmış olsa da); 2 (iptal): bekleyen kayıt iptal.
///   voidedPurchaseNotification: tam ya da adet bazlı kısmi iade.
///   testNotification ve abonelik bildirimleri: yok sayılır (abonelik yok).
Future<String> handleGoogleNotification(
    SqlCall sql, GooglePlayPurchaseVerifier? google, Map<String, dynamic> veri) async {
  final paket = veri['packageName'];
  if (google != null && paket != null && paket != google.packageName) return 'wrong_package';

  final iade = veri['voidedPurchaseNotification'];
  if (iade is Map && iade['orderId'] is String) {
    await applyGoogleVoided(sql, google,
        orderId: iade['orderId'] as String,
        token: iade['purchaseToken'] as String?,
        partial: iade['refundType'] == 2,
        reason: 'rtdn voided (type ${iade['refundType']})');
    return 'voided';
  }

  final tek = veri['oneTimeProductNotification'];
  if (tek is Map && tek['purchaseToken'] is String && tek['sku'] is String) {
    final token = tek['purchaseToken'] as String;
    if (tek['notificationType'] == 2) {
      await sql("select purchase_cancel_pending(@h, 'rtdn canceled')", params: {'h': purchaseTokenHash(token)});
      return 'cancelled';
    }
    if (tek['notificationType'] == 1 && google != null) {
      final (v, hesap) = await google.fromNotification(tek['sku'] as String, token);
      if (!_uuid.hasMatch(hesap)) return 'unknown_account';
      final claim = PurchaseClaim(
          platform: 'android', storeProductId: v.storeProductId, userId: hesap.toLowerCase(), purchaseToken: token);
      try {
        await grantPurchase(sql, claim, v);
      } catch (e) {
        // Bilinmeyen ürün / oyuncu: kalıcı, yeniden deneme anlamsız
        if (!'$e'.contains(RegExp('product_not_found|user_not_found|foreign key'))) rethrow;
        return 'rejected';
      }
      return 'granted';
    }
  }
  return 'ignored';
}

/// App Store Server Notifications V2. Karar YALNIZ Apple API cevabıyla.
///   REFUND / REVOKE: tam ya da oransal iade
///   REFUND_REVERSED: Apple artık "geri alınmış" demiyorsa içerik yeniden verilir
///   ONE_TIME_CHARGE: istemci doğrulamasa da ödül verilir
///   CONSUMPTION_REQUEST: yalnız kaydedilir; oyuncu rızası altyapısı
///     olmadığı için Apple'a tüketim bilgisi GÖNDERİLMEZ
Future<String> handleAppleNotification(
    SqlCall sql, AppStorePurchaseVerifier apple, String type, String transactionId) async {
  switch (type) {
    case 'REFUND' || 'REVOKE':
      final iade = await apple.refundInfo(transactionId);
      if (iade == null) return 'not_revoked';
      if (iade.shareMilli != null) {
        await sql("select purchase_partial_refund('ios', @tx, null, @o, 'app store prorated')",
            params: {'tx': transactionId, 'o': iade.shareMilli});
        return 'partial';
      }
      await sql("select purchase_refund('ios', @tx, @k, 'app store notification')",
          params: {'tx': transactionId, 'k': iade.kind});
      return iade.kind;
    case 'REFUND_REVERSED':
      if (await apple.refundInfo(transactionId) != null) return 'still_revoked';
      await sql("select purchase_reinstate('ios', @tx, 'app store refund reversed')", params: {'tx': transactionId});
      return 'reinstated';
    case 'ONE_TIME_CHARGE':
      final (v, hesap) = await apple.fromNotification(transactionId);
      if (!_uuid.hasMatch(hesap)) return 'unknown_account';
      try {
        await grantPurchase(
            sql,
            PurchaseClaim(
                platform: 'ios', storeProductId: v.storeProductId, userId: hesap, transactionId: transactionId),
            v);
      } catch (e) {
        if (!'$e'.contains(RegExp('product_not_found|user_not_found|foreign key'))) rethrow;
        return 'rejected';
      }
      return 'granted';
    case 'CONSUMPTION_REQUEST':
      await sql("select _purchase_event(null, 'ios', @tx, 'consumption_request', true, 'not_answered_no_consent')",
          params: {'tx': transactionId});
      return 'logged';
    default:
      return 'ignored';
  }
}
