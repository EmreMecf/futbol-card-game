// ÜRETİLDİ: dart run tool/assets/item_pipeline.dart — elle düzenleme.

/// Paketlenmiş eşya görselleri
const kItemArt = <String>{
  'frame_neon',
  'frame_crimson',
  'frame_emerald',
  'frame_starter',
  'frame_pass_ice',
  'frame_pass_gold',
  'energy_drink',
  'joker',
  'mastery_book',
  'chest_key',
  'level_discount',
  'gems',
  'card_back_gold',
  'card_back_ice',
  'kit_royal',
  'kit_season1',
  'stadium',
  'captain_band',
};

/// Profil çerçevesi görseli: boyut ve avatarın oturacağı boş daire (piksel)
class FrameArt {
  final String asset;
  final double width, height, cx, cy, radius;
  const FrameArt(this.asset, this.width, this.height, this.cx, this.cy, this.radius);
}

const kFrameArt = <String, FrameArt>{
  'frame_neon': FrameArt('assets/v21/items/frame_neon.png', 351, 360, 175, 164, 119),
  'frame_crimson': FrameArt('assets/v21/items/frame_crimson.png', 360, 336, 180, 149, 110),
  'frame_emerald': FrameArt('assets/v21/items/frame_emerald.png', 360, 360, 180, 172, 115),
  'frame_starter': FrameArt('assets/v21/items/frame_starter.png', 339, 360, 169, 158, 115),
  'frame_pass_ice': FrameArt('assets/v21/items/frame_pass_ice.png', 341, 360, 171, 165, 109),
  'frame_pass_gold': FrameArt('assets/v21/items/frame_pass_gold.png', 353, 360, 176, 176, 104),
};

/// Görsel yolu; paketlenmemişse null
String? itemArtAsset(String? name) => kItemArt.contains(name) ? 'assets/v21/items/$name.png' : null;
