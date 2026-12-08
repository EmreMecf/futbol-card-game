import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';

/// 550 karakter yalnız kartlarda; maskot Efsane Kaptan ayrı görsellerde kalır.
void main() {
  test('550 kart karakteri eksiksiz ve maskot görselleri yerinde', () {
    final files = Directory('assets/v21/characters').listSync().whereType<File>().toList();
    expect(files, hasLength(V21Characters.count));
    for (var i = 0; i < V21Characters.count; i++) {
      expect(File(V21Characters.assetAt(i)).existsSync(), isTrue, reason: V21Characters.assetAt(i));
    }
    for (final a in [V21Assets.homeHero, V21Assets.victoryMascot, V21Assets.loginHeroes, V21Assets.loadingSplash]) {
      expect(File(a).existsSync(), isTrue, reason: a);
    }
  });

  test('anahtar her zaman aynı karaktere gider ve aralık dışına çıkmaz', () {
    expect(V21Characters.assetFor('Emre Yilmaz', position: 'GK'), V21Characters.assetFor('emre yilmaz ', position: 'GK'));
    for (var i = 0; i < 2000; i++) {
      expect(V21Characters.indexFor('oyuncu-$i'), inInclusiveRange(0, V21Characters.count - 1));
    }
  });

  test('katalogdaki futbolcuların karakterleri birbirinden farklı', () {
    final sql = File('database/migrations/010_seed_cards.sql').readAsStringSync();
    final names = RegExp(
      r"^\s*\('[a-z0-9-]+', '([^']+)', '(?:GK|DEF|MID|FWD)'",
      multiLine: true,
    ).allMatches(sql).map((m) => m[1]!).toSet();
    expect(names.length, greaterThanOrEqualTo(90));
    final used = names.map(V21Characters.indexFor).toSet();
    expect(used.length, names.length);
  });

  test('düzeltilen isimler aynı kart portresini korur', () {
    const corrected = [
      ('bronz-defans-tom-baker', 'Tessa Baker', 'DEF', 171),
      ('bronz-orta-alvaro-navarro', 'Alba Navarro', 'MID', 204),
      ('bronz-orta-facundo-ortega', 'Lucia Ortega', 'MID', 222),
      ('bronz-forvet-julian-weber', 'Julia Weber', 'FWD', 517),
      ('gumus-orta-emiliano-molina', 'Emilia Molina', 'MID', 400),
      ('gumus-forvet-theo-fontaine', 'Thea Fontaine', 'FWD', 515),
      ('altin-defans-bruno-almeida', 'Bruna Almeida', 'DEF', 326),
      ('altin-defans-joost-bos', 'Jolien Bos', 'DEF', 171),
      ('altin-orta-moussa-sow', 'Awa Sow', 'MID', 461),
      ('altin-orta-cenk-dogan', 'Ceren Dogan', 'MID', 297),
      ('altin-orta-niklas-krause', 'Nina Krause', 'MID', 78),
      ('diamond-defans-volkan-aydin', 'Selin Aydin', 'DEF', 171),
      ('diamond-defans-iker-castillo', 'Irene Castillo', 'DEF', 346),
      ('diamond-orta-maximilian-winkler', 'Mila Winkler', 'MID', 532),
      ('diamond-orta-federico-bruno', 'Federica Bruno', 'MID', 318),
    ];
    for (final (slug, name, position, number) in corrected) {
      final expected = V21Characters.assetAt(number - 1);
      expect(V21Characters.assetFor(V21Characters.keyFor(name: name, slug: slug),
        position: position), expected, reason: slug);
      expect(V21Characters.assetFor(name, position: position), expected,
        reason: 'slug gelmeyen eski sunucu: $name');
    }
  });

  test('eski tasarım ve yüz çizicisi kodda yok', () {
    final banned = RegExp(r'AvatarPortrait\(|AvatarSpec\.|ref_tokens|forceLegacy|kV21Home');
    final hits = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart') && banned.hasMatch(f.readAsStringSync()))
        .map((f) => f.path)
        .toList();
    expect(hits, isEmpty);
  });
}
