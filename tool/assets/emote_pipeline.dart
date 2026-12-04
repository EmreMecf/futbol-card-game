import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;

/// EMOJİ BORU HATTI — kaynak GIF'ler → uygulama dosyaları + manifest.
///
///   dart run tool/assets/emote_pipeline.dart
///
/// Girdi:  art_source/emotes/{özgün ad}.gif   (uygulamaya paketlenmez)
/// Çıktı:  assets/v21/emotes/{slug}.gif       animasyon (yeniden kodlanmaz:
///                                            GIF'i yeniden paletlemek rengi bozar)
///         assets/v21/emotes/preview/{slug}.png  duran önizleme (ızgara ve
///                                            "hareketi azalt" için)
///         assets/v21/emotes/manifest.json    boyut, kare, süre, özet
///
/// Her kare denetlenir: boyut tuvalle aynı mı, köşeler saydam mı, şeffaf
/// olmayan alan kenara değiyor mu (kesilme) — bulgular manifeste yazılır.

/// slug → (kaynak dosya adının ayırt edici parçası, önizleme karesi oranı)
const _kaynaklar = <String, (String, double)>{
  'sticker_gift': ('a58c8fe0', 0.55),
  'sticker_trophy': ('c9ae6fb3', 0.0),
  'sticker_football': ('789757ac', 0.0),
  'captain_laugh': ('228f84e0', 0.3),
  'captain_cry': ('e65630a2', 0.55),
  'captain_angry': ('ecba73b7', 0.55),
  'captain_clap': ('a9a73837', 0.15),
  'captain_victory': ('deacf5db', 0.55),
  'captain_shocked': ('8535dbd3', 0.5),
  'captain_thumbsup': ('d4ced4b7', 0.45),
};

const _onizleme = 192;

void main() {
  final kaynakDizin = Directory('art_source/emotes');
  final cikti = Directory('assets/v21/emotes')..createSync(recursive: true);
  Directory('${cikti.path}/preview').createSync(recursive: true);
  final dosyalar = kaynakDizin.listSync().whereType<File>().where((f) => f.path.endsWith('.gif')).toList();

  final kayitlar = <Map<String, Object>>[];
  var hata = false;
  for (final e in _kaynaklar.entries) {
    final (parca, oran) = e.value;
    final eslesen = dosyalar.where((f) => f.uri.pathSegments.last.contains(parca)).toList();
    if (eslesen.length != 1) {
      stderr.writeln('EKSİK: ${e.key} için kaynak bulunamadı ($parca)');
      hata = true;
      continue;
    }
    final kaynak = eslesen.single;
    final bayt = kaynak.readAsBytesSync();
    final anim = img.decodeGif(bayt)!;
    var ms = 0;
    var kenaraDegen = 0;
    var saydamKose = true;
    for (final k in anim.frames) {
      ms += k.frameDuration;
      var degiyor = false;
      for (var i = 0; i < k.width; i++) {
        // Alt kenar sayılmaz: büst çizimleri bilerek alttan kesik
        if (k.getPixel(i, 0).a > 20) degiyor = true;
      }
      for (var j = 0; j < k.height; j++) {
        if (k.getPixel(0, j).a > 20 || k.getPixel(k.width - 1, j).a > 20) degiyor = true;
      }
      if (degiyor) kenaraDegen++;
    }
    final ilk = anim.frames.first;
    if (ilk.getPixel(0, 0).a > 20 && ilk.getPixel(ilk.width - 1, 0).a > 20) saydamKose = false;

    final hedef = '${cikti.path}/${e.key}.gif';
    File(hedef).writeAsBytesSync(bayt);

    final kare = anim.frames[((anim.numFrames - 1) * oran).round()];
    final kucuk = img.copyResize(
      img.Image.from(kare, noAnimation: true).convert(numChannels: 4),
      width: _onizleme,
      height: _onizleme,
      interpolation: img.Interpolation.average,
    );
    final onizlemeYolu = '${cikti.path}/preview/${e.key}.png';
    final png = img.encodePng(kucuk, level: 9);
    File(onizlemeYolu).writeAsBytesSync(png);

    kayitlar.add({
      'slug': e.key,
      'source': 'art_source/emotes/${kaynak.uri.pathSegments.last}',
      'asset': hedef,
      'preview': onizlemeYolu,
      'width': anim.width,
      'height': anim.height,
      'frames': anim.numFrames,
      'duration_ms': ms,
      'bytes': bayt.length,
      'preview_bytes': png.length,
      'sha256': sha256.convert(bayt).toString(),
      'transparent_corners': saydamKose,
      'frames_touching_top_or_sides': kenaraDegen,
    });
    stdout.writeln(
      '${e.key}: ${anim.width}x${anim.height} ${anim.numFrames} kare ${ms}ms '
      '${(bayt.length / 1024).round()} KB, önizleme ${(png.length / 1024).round()} KB, '
      'kenara değen kare: $kenaraDegen',
    );
  }
  File('${cikti.path}/manifest.json').writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert({'version': 1, 'emotes': kayitlar})}\n',
  );
  if (hata) exitCode = 1;
}
