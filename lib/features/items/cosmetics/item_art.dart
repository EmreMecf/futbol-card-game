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
  'frame_league_usta',
  'frame_league_master',
  'frame_league_master_class',
  'frame_pass_ember',
  'frame_pass_jade',
  'frame_pass_royal',
  'frame_pass_storm',
  'frame_season1',
  'badge_s1_bronze',
  'badge_s1_gold',
  'kit_flame',
  'card_back_nebula',
  'card_skin_night',
  'stadium_aurora',
  'stadium_sunset',
  'arena_rainy_night',
  'goal_flames',
  'intro_lightning',
  'reveal_shockwave',
  'victory_fireworks',
  'victory_star_rain',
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
  'frame_league_usta': FrameArt('assets/v21/items/frame_league_usta.png', 339, 360, 170, 157, 112),
  'frame_league_master': FrameArt('assets/v21/items/frame_league_master.png', 360, 353, 180, 154, 109),
  'frame_league_master_class': FrameArt('assets/v21/items/frame_league_master_class.png', 340, 360, 170, 179, 94),
  'frame_pass_ember': FrameArt('assets/v21/items/frame_pass_ember.png', 335, 360, 166, 155, 105),
  'frame_pass_jade': FrameArt('assets/v21/items/frame_pass_jade.png', 330, 360, 164, 156, 102),
  'frame_pass_royal': FrameArt('assets/v21/items/frame_pass_royal.png', 347, 360, 174, 160, 100),
  'frame_pass_storm': FrameArt('assets/v21/items/frame_pass_storm.png', 336, 360, 168, 172, 94),
  'frame_season1': FrameArt('assets/v21/items/frame_season1.png', 326, 360, 163, 165, 98),
};

/// Görsel yolu; paketlenmemişse null
String? itemArtAsset(String? name) => kItemArt.contains(name) ? 'assets/v21/items/$name.png' : null;
