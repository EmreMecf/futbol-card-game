import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/features/emotes/emote_assets.dart';

/// 070 — paketlenen emoji dosyaları, manifest ve sunucu kataloğu aynı
/// kimlikleri taşır. Uygulamada görseli olmayan emoji katalogda olamaz.
void main() {
  final manifest = (jsonDecode(File('assets/v21/emotes/manifest.json').readAsStringSync()) as Map)['emotes'] as List;

  test('her kimliğin animasyonu ve önizlemesi var, bozulmamış', () {
    expect(manifest.map((e) => (e as Map)['slug']).toSet(), kEmoteSlugs);
    for (final e in manifest.cast<Map<String, dynamic>>()) {
      final slug = e['slug'] as String;
      final gif = File(emoteAnimation(slug)!);
      expect(gif.existsSync(), isTrue, reason: slug);
      expect(File(emotePreview(slug)!).existsSync(), isTrue, reason: slug);
      expect(gif.lengthSync(), e['bytes'], reason: '$slug manifest güncel değil');
      expect(gif.lengthSync(), lessThan(600 * 1024), reason: '$slug çok büyük');
      expect(e['transparent_corners'], isTrue, reason: slug);
      expect(e['duration_ms'], inInclusiveRange(800, 2500), reason: slug);
      expect(File(e['source'] as String).existsSync(), isTrue, reason: '$slug kaynağı');
    }
  });

  test('pubspec emoji klasörlerini tanımlar', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- assets/v21/emotes/\n'.trim()));
    expect(pubspec, contains('assets/v21/emotes/preview/'));
    expect(pubspec, isNot(contains('art_source')), reason: 'kaynaklar pakete girmez');
  });

  test('sunucu kataloğu yalnız paketlenmiş emojileri tanımlar', () {
    final sql = File('database/migrations/070_emotes.sql').readAsStringSync();
    final katalog = RegExp(r"\('([a-z_]+)', 'cosmetic', 'emote'").allMatches(sql).map((m) => m.group(1)!).toSet();
    expect(katalog, kEmoteSlugs);
  });

  test('bilinmeyen kimlik için yol üretilmez', () {
    expect(emoteAnimation('captain_future'), isNull);
    expect(emotePreview(null), isNull);
  });
}
