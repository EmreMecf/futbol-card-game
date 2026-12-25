import 'package:shared_models/shared_models.dart';

import '../../../../core/utils/result.dart';

/// Magaza islemlerinin sozlesmesi.
abstract interface class StoreRepository {
  /// Satin alinabilir paketler
  Future<Result<List<PackType>>> fetchPacks();

  /// Paket ac.
  ///
  /// ANTI-HILE: Cekilis TAMAMEN sunucuda yapilir. Istemci sadece
  /// "su paketi acmak istiyorum" der; hangi kartlarin ciktigina
  /// karisamaz. Rastgeleligi bile veritabani uretir.
  ///
  /// [idempotencyKey]: ayni satin alma niyetinin tekrarinda ayni anahtar.
  Future<Result<PackOpenResult>> openPack(String slug, {required String idempotencyKey});

  /// Cevabı kaybolan siparişin sonucu. null: sunucuda böyle bir işlem yok,
  /// altın harcanmadı. Hiçbir şey satın almaz.
  Future<Result<PackOpenResult?>> findOrder(String slug, {required String idempotencyKey});
}
