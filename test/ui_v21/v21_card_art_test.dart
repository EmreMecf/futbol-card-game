// 550 KART, 550 GÖRSEL: her futbolcunun görseli yalnız kendisine aittir.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/ui_v21/components/v21_card_art.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';

void main() {
  /// 010 (ilk 100) ve 122 (450 yeni) dosyalarındaki (slug, ad, mevki) üçlüleri
  final katalog = [
    for (final f in ['010_seed_cards.sql', '122_card_catalog_550.sql'])
      ...RegExp(r"^\s*\('([a-z0-9\-]+)', '((?:[^']|'')+)', '(GK|DEF|MID|FWD)'", multiLine: true)
          .allMatches(File('database/migrations/$f').readAsStringSync())
          .map((m) => (m[1]!, m[2]!, m[3]!)),
  ];

  test('katalogdaki 550 kartın her birinin ayrı görseli var', () {
    expect(katalog, hasLength(550));
    final kullanan = <String, String>{};
    for (final (slug, ad, mevki) in katalog) {
      final key = V21Characters.canonicalKey(V21Characters.keyFor(name: ad, slug: slug));
      expect(v21CardArt[mevki], contains(key), reason: 'haritada yok: $slug');
      final asset = V21Characters.assetFor(V21Characters.keyFor(name: ad, slug: slug), position: mevki);
      expect(File(asset).existsSync(), isTrue, reason: asset);
      expect(kullanan[asset], isNull, reason: '$slug ile aynı görsel');
      kullanan[asset] = slug;
    }
    expect(kullanan, hasLength(550));
    expect(v21CardArt.values.expand((m) => m.keys), hasLength(550), reason: 'haritada katalog dışı satır');
  });

  test('haritada olmayan futbolcu mevkisine uygun bir görsel alır', () {
    final pool = V21Characters.reviewedByPosition['DEF']!.map((n) => V21Characters.assetAt(n - 1));
    expect(pool, contains(V21Characters.assetFor('haritada olmayan biri', position: 'DEF')));
  });
}
