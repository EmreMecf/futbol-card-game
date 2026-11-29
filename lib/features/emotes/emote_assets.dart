/// 070 — uygulamaya PAKETLENMİŞ emoji dosyaları.
///
/// Sunucu yalnız emoji kimliği (slug) gönderir; görsel cihazdan çizilir.
/// Burada olmayan kimlik (daha yeni sunucu) gösterilmez ve satılmaz.
/// Dosyalar `dart run tool/assets/emote_pipeline.dart` ile üretilir;
/// `test/emote_assets_test.dart` manifest ve sunucu kataloğuyla karşılaştırır.
const kEmoteSlugs = <String>{
  'captain_thumbsup',
  'captain_clap',
  'captain_laugh',
  'captain_shocked',
  'captain_cry',
  'captain_angry',
  'captain_victory',
  'sticker_football',
  'sticker_gift',
  'sticker_trophy',
};

bool emoteBundled(String? slug) => kEmoteSlugs.contains(slug);

/// Animasyon (GIF) yolu; paketlenmemişse null
String? emoteAnimation(String? slug) => emoteBundled(slug) ? 'assets/v21/emotes/$slug.gif' : null;

/// Duran önizleme yolu; paketlenmemişse null
String? emotePreview(String? slug) => emoteBundled(slug) ? 'assets/v21/emotes/preview/$slug.png' : null;
