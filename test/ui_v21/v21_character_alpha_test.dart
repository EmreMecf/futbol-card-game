import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';

/// Portre kartın renkli zemini üstüne çizilir: arka planı opak kalan görsel
/// kartta siyah kutu olarak görünür.
///
/// Yalnız ÜST köşeler denetlenir. Gövdesi görselin alt kenarında kesilen
/// karakterlerde alt köşe forma ya da kolla dolu olabilir; bu bir hata değildir.
void main() {
  test('bütün karakter görsellerinin üst köşeleri saydam', () async {
    final opaque = <String>[];
    for (var i = 0; i < V21Characters.count; i++) {
      final asset = V21Characters.assetAt(i);
      final codec = await ui.instantiateImageCodec(File(asset).readAsBytesSync());
      final image = (await codec.getNextFrame()).image;
      final pixels = (await image.toByteData())!;
      final left = pixels.getUint8(3);
      final right = pixels.getUint8((image.width - 1) * 4 + 3);
      if (left != 0 || right != 0) opaque.add('$asset (sol $left, sağ $right)');
      image.dispose();
      codec.dispose();
    }
    expect(opaque, isEmpty);
  });
}
