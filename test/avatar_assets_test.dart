import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/features/items/cosmetics/avatar_art.dart';
import 'package:futbol_card/ui_v21/components/v21_cosmetics.dart';
import 'package:futbol_card/ui_v21/components/v21_item_art.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('20 unique profile avatars are drawable and bundled', () async {
    expect(avatarSlugs.toSet(), hasLength(20));
    expect(avatarAsset('unknown'), isNull);
    for (final slug in avatarSlugs) {
      final asset = avatarAsset(slug)!;
      expect(cosmeticDrawable('avatar', slug), isTrue);
      expect(v21ItemAsset(category: 'profile_avatar', slug: slug), asset);
      final bytes = await rootBundle.load(asset);
      expect(bytes.lengthInBytes, greaterThan(1000), reason: slug);
      expect(bytes.getUint32(0), 0x52494646, reason: 'WebP RIFF $slug');
    }
  });
}
