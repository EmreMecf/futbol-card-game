import '../../core/network/api_client.dart';
import 'monetization_models.dart';

/// 060 — Monetizasyon sunucu uçları. Platform ve sürüm her istekte
/// gönderilir (sunucu eski sürüme / desteklenmeyen platforma reklam açmaz).
class MonetizationApi {
  final ApiClient api;
  MonetizationApi(this.api);

  Map<String, dynamic> get _istemci => {'platform': clientPlatform, 'app_version': kAppVersion};

  Future<Map<String, dynamic>> config() => api.get('/monetization/config', sorgu: _istemci);

  Future<AdStatus> status() async => AdStatus.fromJson(await api.get('/monetization/ads/status', sorgu: _istemci));

  Future<AdSession> createSession(AdPlacement p, {String? targetId}) async => AdSession.fromJson(
    await api.post('/monetization/ads/sessions', govde: {..._istemci, 'placement': p.code, 'target_id': ?targetId}),
  );

  Future<AdSessionState> sessionState(String id) async =>
      AdSessionState.fromJson(await api.get('/monetization/ads/sessions/$id'));

  /// 065: KVKK tercihleri {personalized_ads, analytics, policy_version, updated_at}
  Future<Map<String, dynamic>> privacy() => api.get('/monetization/privacy');

  Future<Map<String, dynamic>> setPrivacy(String purpose, bool granted, String policyVersion) => api.post(
    '/monetization/privacy',
    govde: {..._istemci, 'purpose': purpose, 'granted': granted, 'policy_version': policyVersion},
  );

  /// shown | earned | closed | failed — ödül VERMEZ
  Future<AdSessionState> event(String id, String event) async =>
      AdSessionState.fromJson(await api.post('/monetization/ads/sessions/$id/event', govde: {'event': event}));

  Future<void> simulateTestReward(String id) async {
    if (!kStagingMonetizationTest) return;
    await api.post('/monetization/dev/ssv-simulate/$id', govde: const {});
  }

  Future<AdSessionState> applyCredit(String id, String chestId) async =>
      AdSessionState.fromJson(await api.post('/monetization/ads/sessions/$id/apply', govde: {'chest_id': chestId}));
}
