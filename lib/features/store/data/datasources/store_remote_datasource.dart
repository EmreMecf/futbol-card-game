import '../../../../core/network/api_client.dart';

class StoreRemoteDataSource {
  final ApiClient _api;

  StoreRemoteDataSource(this._api);

  Future<Map<String, dynamic>> packs() => _api.get('/game/packs');

  Future<Map<String, dynamic>> open(String slug, String idempotencyKey) =>
      _api.postIdempotent('/game/packs/$slug/open', anahtar: idempotencyKey);

  Future<Map<String, dynamic>> order(String slug, String idempotencyKey) =>
      _api.get('/game/packs/$slug/order', anahtar: idempotencyKey);
}
