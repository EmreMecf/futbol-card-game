import '../../core/network/api_client.dart';

/// Katalogdaki bir emoji (sahiplik sunucudan)
class EmoteInfo {
  final String slug;
  final String name;
  final String description;

  /// common | rare | epic | legendary
  final String rarity;
  final int durationMs;
  final bool free;
  final bool owned;
  const EmoteInfo({
    required this.slug,
    required this.name,
    this.description = '',
    this.rarity = 'common',
    this.durationMs = 1600,
    this.free = false,
    this.owned = false,
  });

  factory EmoteInfo.fromJson(Map<String, dynamic> j) => EmoteInfo(
    slug: j['slug'].toString(),
    name: j['name']?.toString() ?? '',
    description: j['description']?.toString() ?? '',
    rarity: j['rarity']?.toString() ?? 'common',
    durationMs: (j['duration_ms'] as num?)?.toInt() ?? 1600,
    free: j['free'] == true,
    owned: j['owned'] == true,
  );
}

/// `GET /api/emotes`
class EmoteOverview {
  /// Maç içi emoji sistemi açık mı (sunucu ayarı)
  final bool enabled;
  final int deckMax;
  final Duration cooldown;
  final Duration display;
  final List<String> deck;
  final List<EmoteInfo> emotes;
  const EmoteOverview({
    this.enabled = false,
    this.deckMax = 8,
    this.cooldown = const Duration(seconds: 3),
    this.display = const Duration(milliseconds: 1800),
    this.deck = const [],
    this.emotes = const [],
  });

  factory EmoteOverview.fromJson(Map<String, dynamic> j) => EmoteOverview(
    enabled: j['enabled'] == true,
    deckMax: (j['deck_max'] as num?)?.toInt() ?? 8,
    cooldown: Duration(milliseconds: (j['cooldown_ms'] as num?)?.toInt() ?? 3000),
    display: Duration(milliseconds: (j['display_ms'] as num?)?.toInt() ?? 1800),
    deck: [for (final s in j['deck'] as List? ?? const []) s.toString()],
    emotes: [for (final e in j['emotes'] as List? ?? const []) EmoteInfo.fromJson(Map<String, dynamic>.from(e as Map))],
  );
}

class EmoteApi {
  final ApiClient api;
  EmoteApi(this.api);

  Future<Map<String, dynamic>> overview() => api.get('/emotes');

  Future<Map<String, dynamic>> saveDeck(List<String> slugs) => api.put('/emotes/deck', govde: {'slugs': slugs});
}
