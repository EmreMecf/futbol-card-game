import '../../features/hub/arena_hub.dart';
import '../../features/items/cosmetics/equipped_cosmetics.dart';
import 'session_manager.dart';

/// Hesap değişince bellekte kalan, önceki oyuncuya ait görselleri boşaltır:
/// giyilen kozmetikler (avatar, çerçeve, kart arkası) ve alt menü rozetleri.
///
/// Çıkış düğmesi yetmez: jetonu reddedilen oturum [SessionManager.clear] ile
/// kapanır; ardından giren oyuncu, kendi bilgisi gelene kadar (ağ yoksa hep)
/// önceki oyuncunun avatarını görürdü.
void clearCachesOnAccountChange(SessionManager session) {
  var userId = session.userId;
  session.addListener(() {
    if (session.userId == userId) return;
    userId = session.userId;
    EquippedCosmetics.current?.clear();
    ArenaHub.clearBadges();
  });
}
