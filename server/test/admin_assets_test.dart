import 'package:futbol_card_server/admin/admin_web.dart';
import 'package:test/test.dart';

/// 074: panel önizleme görselleri — yalnız iki klasör, düz ad, yol kaçışı yok.
void main() {
  test('paketli görsel doğru türle döner', () async {
    final gif = adminAsset('emotes', 'captain_clap.gif', root: '../assets/v21');
    expect(gif.statusCode, 200);
    expect(gif.headers['content-type'], 'image/gif');
    expect(gif.headers['x-content-type-options'], 'nosniff');
    expect(adminAsset('items', 'frame_neon.png', root: '../assets/v21').headers['content-type'], 'image/png');
  });

  test('yol kaçışı, başka klasör, başka tür ve olmayan dosya 404', () {
    for (final (k, f) in [
      ('emotes', '../manifest.json'),
      ('emotes', '..%2F..%2Fpubspec.yaml'),
      ('screens', 'home.png'),
      ('..', 'pubspec.yaml'),
      ('emotes', 'manifest.json'),
      ('items', 'olmayan.png'),
      ('items', 'Frame.PNG'),
    ]) {
      expect(adminAsset(k, f, root: '../assets/v21').statusCode, 404, reason: '$k/$f');
    }
  });
}
