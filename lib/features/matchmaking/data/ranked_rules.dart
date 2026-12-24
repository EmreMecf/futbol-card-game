import 'package:shared_models/shared_models.dart';

import '../../../core/network/api_client.dart';

/// EKONOMİ V2 (037, R2): dereceli maçta kalıcı kart kaybı açık mı?
///
/// Sunucu kuralı: yeni maçlar kural sürümü 3 ile kurulur (kart transferi
/// YOK) ancak `economy_v2_enabled` ve `ranked_rewards_v2` ikisi de açıksa.
/// Asıl karar sunucuda maç kurulurken verilir; bu yalnız maç hazırlığı
/// ekranında koruma bölümünü göstermek / gizlemek için. Okunamazsa
/// güvenli taraf: kayıp AÇIK sayılır (koruma bölümü görünür).
Future<bool> fetchRankedCardLossEnabled(ApiClient api) async {
  try {
    final c = await api.get('/economy/config');
    final f = c['flags'] is Map ? c['flags'] as Map : const {};
    return !(f['economy_v2_enabled'] == true && f['ranked_rewards_v2'] == true);
  } catch (_) {
    return true;
  }
}

/// 041: antrenman modu (bota karşı, ödülsüz) açık mı? Okunamazsa kapalı:
/// düğme görünmez, dereceli akış değişmez. 099: ikinci değer, aramada
/// düğmenin kaçıncı saniyede çıkacağıdır (deneyin erken grubu: 8).
Future<(bool, Duration)> fetchTrainingOffer(ApiClient api) async {
  try {
    final c = await api.get('/economy/config');
    final f = c['flags'] is Map ? c['flags'] as Map : const {};
    return (f['training_mode'] == true, Duration(seconds: f['early_training_v1'] == true ? 8 : 20));
  } catch (_) {
    return (false, const Duration(seconds: 20));
  }
}

/// 108: dereceli maç uygun rakip çıkmazsa botla başlayabilir mi? Yalnız
/// bilgi satırı için; asıl karar sunucuda. Okunamazsa bilgi gösterilir.
Future<bool> fetchRankedBotsPossible(ApiClient api) async {
  try {
    final c = await api.get('/economy/config');
    final f = c['flags'] is Map ? c['flags'] as Map : const {};
    return f['ranked_bots'] != false;
  } catch (_) {
    return true;
  }
}

/// 042: öğretici durumu. Okunamazsa null: öğretici kartı görünmez.
Future<TutorialStatus?> fetchTutorialStatus(ApiClient api) async {
  try {
    return TutorialStatus.fromJson(await api.get('/match/tutorial'));
  } catch (_) {
    return null;
  }
}
