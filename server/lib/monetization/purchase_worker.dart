import 'dart:async';

import '../utils/row_mappers.dart';
import 'purchase_events.dart';
import 'purchase_routes.dart';
import 'purchase_verifier.dart';

/// 066 — SATIN ALMA İŞÇİSİ (sunucu içinde zamanlayıcı).
///
///  * Dakikada bir: kuyruktaki mağaza onaylarını yeniden dener
///    (kira + artan bekleme veritabanında; birden çok sunucu aynı işi almaz).
///  * 6 saatte bir MUTABAKAT: Google Voided Purchases (son 7 gün) ve Apple
///    işlemlerinin iade durumu. Kaçan bildirim böylece yakalanır.
/// Hepsi tekrar güvenlidir: veritabanı aynı iadeyi/onayı ikinci kez uygulamaz.
class PurchaseWorker {
  final SqlCall sql;
  final PurchaseVerifiers verifiers;
  final DateTime Function() now;
  final void Function(String) log;

  PurchaseWorker(this.sql, this.verifiers, {DateTime Function()? now, void Function(String)? log})
      : now = now ?? DateTime.now,
        // ignore: avoid_print
        log = log ?? print;

  Timer? _onay;
  Timer? _mutabakat;
  bool _onayCalisiyor = false;

  void start() {
    stop();
    _onay = Timer.periodic(const Duration(minutes: 1), (_) => unawaited(runAckJobs()));
    _mutabakat = Timer.periodic(const Duration(hours: 6), (_) => unawaited(reconcile()));
  }

  void stop() {
    _onay?.cancel();
    _mutabakat?.cancel();
    _onay = _mutabakat = null;
  }

  /// Vadesi gelen onay işlerini çalıştır. Döner: (başarılı, başarısız)
  Future<(int, int)> runAckJobs() async {
    if (_onayCalisiyor) return (0, 0);
    _onayCalisiyor = true;
    var tamam = 0, kalan = 0;
    try {
      // Doğrulayıcı yoksa iş alınmaz (anahtar tanımlanınca işlenir)
      if (verifiers.platforms.isEmpty) return (0, 0);
      final ham = await sql('select purchase_jobs_claim(@n)', params: {'n': 20});
      for (final j in (ham as List? ?? const [])) {
        final is_ = RowMappers.asMap(j);
        final platform = '${is_['platform']}';
        try {
          final v = verifiers[platform];
          if (v == null) throw const PurchaseVerificationException('verifier_unavailable', retryable: true);
          final claim = PurchaseClaim(
              platform: platform,
              storeProductId: '${is_['store_product_id']}',
              userId: '',
              purchaseToken: is_['purchase_token'] as String?);
          await v.acknowledge(claim,
              VerifiedPurchase(
                  storeTransactionId: '', storeProductId: claim.storeProductId, state: 'purchased', environment: ''));
          await sql('select purchase_mark_acknowledged(@id::uuid)', params: {'id': is_['purchase_id']});
          tamam++;
        } catch (e) {
          // Hata metni jeton içermez (yalnız kod / tür)
          final kod = e is PurchaseVerificationException ? e.code : e.runtimeType.toString();
          await sql('select purchase_job_failed(@id::uuid, @e)', params: {'id': is_['job_id'], 'e': kod});
          kalan++;
        }
      }
    } catch (e) {
      log('[SATIN ALMA] onay isleri calismadi: ${e.runtimeType}');
    } finally {
      _onayCalisiyor = false;
    }
    return (tamam, kalan);
  }

  /// Mağazaların bildirdiği iadeleri veritabanıyla eşleştir
  Future<void> reconcile() async {
    final google = verifiers['android'];
    if (google is GooglePlayPurchaseVerifier) {
      try {
        for (final k in await google.voidedPurchases(now().subtract(const Duration(days: 7)))) {
          final siparis = k['orderId'];
          if (siparis is! String) continue;
          await applyGoogleVoided(sql, google,
              orderId: siparis,
              token: k['purchaseToken'] as String?,
              partial: k['voidedQuantity'] != null,
              reason: 'reconcile voided');
        }
      } catch (e) {
        log('[SATIN ALMA] Google mutabakati basarisiz: ${e.runtimeType}');
      }
    }
    final apple = verifiers['ios'];
    if (apple is AppStorePurchaseVerifier) {
      try {
        final liste = await sql("select purchase_reconcile_batch('ios', 50, 90)");
        for (final tx in (liste as List? ?? const [])) {
          await handleAppleNotification(sql, apple, 'REFUND', '$tx');
        }
      } catch (e) {
        log('[SATIN ALMA] Apple mutabakati basarisiz: ${e.runtimeType}');
      }
    }
  }
}
