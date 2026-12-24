import '../../../../core/network/api_client.dart';

/// Eslestirme uc noktalariyla ham iletisim.
class MatchmakingRemoteDataSource {
  final ApiClient _api;

  MatchmakingRemoteDataSource(this._api);

  Future<Map<String, dynamic>> decks() => _api.get('/game/decks');

  Future<Map<String, dynamic>> deckCards(String deckId) =>
      _api.get('/game/decks/$deckId/cards');

  Future<Map<String, dynamic>> validateDeck(String deckId) =>
      _api.get('/game/decks/$deckId/validate');

  Future<Map<String, dynamic>> findMatch({
    required String deckId,
    required List<String> protectedCardIds,
    String? searchId,
  }) {
    return _api.post('/match/find', govde: {
      'deck_id': deckId,
      'protected_card_ids': protectedCardIds,
      'search_id': ?searchId,
    });
  }

  /// 041: bota karşı ödülsüz antrenman maçı
  Future<Map<String, dynamic>> startTraining({required String deckId}) =>
      _api.post('/match/training', govde: {'deck_id': deckId});

  /// 042: öğreticinin sıradaki adımını başlat
  Future<Map<String, dynamic>> startTutorial({required String deckId}) =>
      _api.post('/match/tutorial/start', govde: {'deck_id': deckId});

  Future<Map<String, dynamic>> cancel({String? searchId}) =>
      _api.post('/match/cancel', govde: {'search_id': ?searchId});

  Future<Map<String, dynamic>> active() => _api.get('/match/active');
}
