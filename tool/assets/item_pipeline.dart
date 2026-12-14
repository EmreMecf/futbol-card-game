import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// EŞYA BORU HATTI — 3×2'lik kaynak sayfalar → saydam arka planlı ayrı dosyalar.
///
///   dart run tool/assets/item_pipeline.dart [--onizleme <klasör>]
///
/// Girdi:  art_source/items/sheet_*.png  (koyu, saydam OLMAYAN zemin; ya da
///         [_saydam] sayfalarında arka planı önceden kaldırılmış saydam zemin)
/// Çıktı:  assets/v21/items/{ad}.png, manifest.json ve çerçeve ölçüleri
///         lib/features/items/cosmetics/item_art.dart
///
/// Ayırma: parlak dolgular çekirdek sayılır, içindeki boşluklar doldurulur,
/// sonra koyu kontur kalınlığı kadar genişletilir. Çerçevelerde ORTA boşluk
/// doldurulmaz (avatar oradan görünür).

/// Parlaklık eşiği ve aralık kapama payı (sayfaya göre): zemin ve hâle
/// eşiğin altında kalır; pay, koyu iç ayrıntıların dışarıya açılmasını önler
const _ayar = <String, (int, int)>{
  'sheet_frames': (138, 6),
  'sheet_items': (138, 6),
  'sheet_cosmetics': (158, 22),
};

/// Yeşil baskın piksel (Sezon 1 forması). Koyu yeşil gövdenin en parlak
/// kanalı 64..144: sayfa eşiği gövdeyi arka plan sayıp siliyordu; eşiği
/// düşürmek de zemindeki mor parıltıyı (31,25,87) nesneye katıyordu.
/// Bu görselde piksel, yeşili baskınsa ya da sayfa eşiğinden parlaksa
/// (altın şeritler) nesnedir; lacivert dış çizgi kontur payıyla geri gelir.
const _yesilBaskin = {'kit_season1'};

/// Arka planı önceden kaldırılmış (saydam zeminli) sayfalar: nesne, kaynağın
/// kendi alfa kanalıdır; parlaklık eşiği ve kontur genişletmesi uygulanmaz,
/// yumuşak kenarlar korunur.
const _saydam = {'sheet_frames2', 'sheet_mixed', 'sheet_stadiums', 'sheet_effects'};

/// Saydam sayfada nesne sayılan en düşük alfa
const _saydamEsik = 24;

/// Çıktının en uzun kenarı
const _boyut = 360;

/// (sayfa, soldan sağa üstten alta adlar; null: paketlenmez, kontur px)
const _sayfalar = <(String, List<String?>, int)>[
  (
    'sheet_frames',
    ['frame_neon', 'frame_crimson', 'frame_emerald', 'frame_starter', 'frame_pass_ice', 'frame_pass_gold'],
    15,
  ),
  ('sheet_items', ['energy_drink', 'joker', 'mastery_book', 'chest_key', 'level_discount', 'gems'], 19),
  // Yeşil-altın forma: Forma: Sezon 1 (renkleri birebir); taçlı profil
  // simgesi: tek karakter kozmetiği olan Kaptan Bandı
  ('sheet_cosmetics', ['card_back_gold', 'card_back_ice', 'kit_royal', 'kit_season1', 'stadium', 'captain_band'], 15),
  // Higgsfield ile üretilen, arka planı kaldırılmış sayfalar (14.12.2026)
  (
    'sheet_frames2',
    ['frame_league_usta', 'frame_league_master', 'frame_league_master_class', 'frame_pass_ember', 'frame_pass_jade', 'frame_pass_royal'],
    0,
  ),
  ('sheet_mixed', ['frame_pass_storm', 'frame_season1', 'badge_s1_bronze', 'badge_s1_gold', 'kit_flame', 'card_back_nebula'], 0),
  (
    'sheet_stadiums',
    ['card_skin_night', 'stadium_aurora', 'stadium_sunset', 'arena_rainy_night', 'goal_flames', 'intro_lightning'],
    0,
  ),
  // Tek satır, üç görsel
  ('sheet_effects', ['reveal_shockwave', 'victory_fireworks', 'victory_star_rain'], 0),
];

void main(List<String> args) {
  final cikti = Directory('assets/v21/items')..createSync(recursive: true);
  final kayitlar = <Map<String, Object>>[];
  final onizleme = <img.Image>[];
  for (final (sayfa, adlar, kontur) in _sayfalar) {
    final dosya = File('art_source/items/$sayfa.png');
    final s = img.decodePng(dosya.readAsBytesSync())!;
    final w = s.width, h = s.height;
    final saydam = _saydam.contains(sayfa);
    final (esik, pay) = saydam ? (0, 2) : _ayar[sayfa]!;
    // Sütun ve satır sayısı: 3 görsel tek satır, 6 görsel iki satır
    final satirlar = adlar.length > 3 ? 2 : 1;
    // Eşik başına bir kez: çekirdek maske, kapama, parça etiketleri
    final onbellek = <bool, (Int32List, Map<int, _Parca>)>{};
    (Int32List, Map<int, _Parca>) parcala(bool yesil) => onbellek.putIfAbsent(yesil, () {
      final cekirdek = Uint8List(w * h);
      for (final p in s) {
        if (saydam) {
          if (p.a >= _saydamEsik) cekirdek[p.y * w + p.x] = 1;
          continue;
        }
        final parlak = math.max(p.r, math.max(p.g, p.b)) > esik;
        final yesilBaskin = yesil && p.g > 50 && p.g > p.r + 10 && p.g > p.b + 10;
        if (parlak || yesilBaskin) cekirdek[p.y * w + p.x] = 1;
      }
      // Küçük aralıkları kapat, sonra parçaları etiketle
      final kapali = _genislet(cekirdek, w, h, pay.toDouble());
      return _etiketle(kapali, w, h);
    });
    for (var i = 0; i < adlar.length; i++) {
      final ad = adlar[i];
      if (ad == null) continue;
      final (etiket, parcalar) = parcala(_yesilBaskin.contains(ad));
      final sutun = i % 3, satir = i ~/ 3;
      final secilen = <int>{
        for (final e in parcalar.entries)
          if (e.value.alan > 150 &&
              (e.value.x ~/ (w / 3)).clamp(0, 2) == sutun &&
              (e.value.y ~/ (h / satirlar)).clamp(0, satirlar - 1) == satir)
            e.key,
      };
      if (secilen.isEmpty) {
        stderr.writeln('EKSİK: $ad bulunamadı');
        exitCode = 1;
        continue;
      }
      var maske = Uint8List(w * h);
      for (var k = 0; k < w * h; k++) {
        // Kapama payı aşağıda geri alınır
        if (secilen.contains(etiket[k])) maske[k] = 1;
      }
      final cerceve = ad.startsWith('frame_');
      maske = _doldur(maske, w, h, ortaAcik: cerceve);
      // Kapama payını geri al, kontur kadar dışarıda kal: sonuç r > 0 ise
      // genişletme, r < 0 ise daraltma
      // Saydam sayfada kapama payı kadar daralt: sınır kaynağın alfasıdır
      final r = saydam ? -pay.toDouble() : (kontur - pay).toDouble();
      final dis = _uzaklik(maske, w, h, hedef: r >= 0 ? 1 : 0);
      final alfa = Uint8List(w * h);
      var x0 = w, y0 = h, x1 = 0, y1 = 0;
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final uzak = dis[y * w + x];
          var a = (((r >= 0 ? r - uzak : uzak + r) + 0.5).clamp(0.0, 1.0) * 255).round();
          // Saydam sayfa: seçilen nesnenin içinde kaynağın kendi alfası
          if (saydam && a > 0) a = s.getPixel(x, y).a.toInt();
          if (a == 0) continue;
          alfa[y * w + x] = a;
          if (x < x0) x0 = x;
          if (y < y0) y0 = y;
          if (x > x1) x1 = x;
          if (y > y1) y1 = y;
        }
      }
      final kw = x1 - x0 + 1, kh = y1 - y0 + 1;
      final kesim = img.Image(width: kw, height: kh, numChannels: 4);
      for (var y = 0; y < kh; y++) {
        for (var x = 0; x < kw; x++) {
          final p = s.getPixel(x0 + x, y0 + y);
          final a = alfa[(y0 + y) * w + x0 + x];
          kesim.setPixelRgba(x, y, a == 0 ? 0 : p.r, a == 0 ? 0 : p.g, a == 0 ? 0 : p.b, a);
        }
      }
      final oran = _boyut / math.max(kw, kh);
      final kucuk = img.copyResize(
        kesim,
        width: (kw * oran).round(),
        height: (kh * oran).round(),
        interpolation: img.Interpolation.average,
      );
      final png = img.encodePng(kucuk, level: 9);
      final yol = '${cikti.path}/$ad.png';
      File(yol).writeAsBytesSync(png);
      onizleme.add(kucuk);
      final kayit = <String, Object>{
        'name': ad,
        'source': dosya.path.replaceAll('\\', '/'),
        'asset': yol,
        'width': kucuk.width,
        'height': kucuk.height,
        'bytes': png.length,
      };
      if (cerceve) {
        // Ortadaki boşluk: alan merkezi ve eşdeğer yarıçap (avatar oraya)
        final bos = Uint8List(kucuk.width * kucuk.height);
        for (final p in kucuk) {
          if (p.a < 128) bos[p.y * kucuk.width + p.x] = 1;
        }
        final (no, delikler) = _etiketle(bos, kucuk.width, kucuk.height);
        final orta = delikler[no[(kucuk.height ~/ 2) * kucuk.width + kucuk.width ~/ 2]];
        final yaricap = orta == null ? 0.0 : math.sqrt(orta.alan / math.pi);
        if (orta == null || yaricap < kucuk.width * 0.2 || yaricap > kucuk.width * 0.42) {
          stderr.writeln('HATA: $ad ortası saydam değil (yarıçap $yaricap)');
          exitCode = 1;
        } else {
          kayit['hole'] = {'cx': orta.x.round(), 'cy': orta.y.round(), 'radius': yaricap.round()};
        }
      }
      kayitlar.add(kayit);
      stdout.writeln('$ad: ${kucuk.width}x${kucuk.height} ${(png.length / 1024).round()} KB'
          '${kayit.containsKey('hole') ? ' delik=${jsonEncode(kayit['hole'])}' : ''}');
    }
  }
  File('${cikti.path}/manifest.json').writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert({'version': 1, 'items': kayitlar})}\n',
  );
  _dartYaz(kayitlar);

  final k = args.indexOf('--onizleme');
  if (k >= 0) {
    // Dama zeminde bütün çıktılar (saydamlık gözle denetlenir)
    const h = 380;
    final sayfa = img.Image(width: h * 6, height: h * ((onizleme.length + 5) ~/ 6), numChannels: 4);
    for (final p in sayfa) {
      final acik = ((p.x ~/ 20) + (p.y ~/ 20)).isEven;
      p.setRgba(acik ? 210 : 60, acik ? 220 : 160, acik ? 210 : 80, 255);
    }
    for (var i = 0; i < onizleme.length; i++) {
      img.compositeImage(sayfa, onizleme[i], dstX: (i % 6) * h + 10, dstY: (i ~/ 6) * h + 10);
    }
    File('${args[k + 1]}/item_sheet.png').writeAsBytesSync(img.encodePng(sayfa));
  }
}

void _dartYaz(List<Map<String, Object>> kayitlar) {
  final b = StringBuffer()
    ..writeln('// ÜRETİLDİ: dart run tool/assets/item_pipeline.dart — elle düzenleme.')
    ..writeln()
    ..writeln('/// Paketlenmiş eşya görselleri')
    ..writeln('const kItemArt = <String>{')
    ..writeAll(kayitlar.map((k) => "  '${k['name']}',\n"))
    ..writeln('};')
    ..writeln()
    ..writeln('/// Profil çerçevesi görseli: boyut ve avatarın oturacağı boş daire (piksel)')
    ..writeln('class FrameArt {')
    ..writeln('  final String asset;')
    ..writeln('  final double width, height, cx, cy, radius;')
    ..writeln('  const FrameArt(this.asset, this.width, this.height, this.cx, this.cy, this.radius);')
    ..writeln('}')
    ..writeln()
    ..writeln('const kFrameArt = <String, FrameArt>{');
  for (final k in kayitlar.where((k) => k.containsKey('hole'))) {
    final d = k['hole'] as Map;
    b.writeln(
      "  '${k['name']}': FrameArt('${k['asset']}', ${k['width']}, ${k['height']}, ${d['cx']}, ${d['cy']}, ${d['radius']}),",
    );
  }
  b
    ..writeln('};')
    ..writeln()
    ..writeln('/// Görsel yolu; paketlenmemişse null')
    ..writeln("String? itemArtAsset(String? name) => kItemArt.contains(name) ? 'assets/v21/items/\$name.png' : null;");
  File('lib/features/items/cosmetics/item_art.dart').writeAsStringSync(b.toString());
}

Uint8List _genislet(Uint8List m, int w, int h, double r) {
  final d = _uzaklik(m, w, h, hedef: 1);
  return Uint8List.fromList([for (var i = 0; i < w * h; i++) d[i] <= r ? 1 : 0]);
}

class _Parca {
  int alan = 0;
  double x = 0, y = 0;
}

(Int32List, Map<int, _Parca>) _etiketle(Uint8List m, int w, int h) {
  final etiket = Int32List(w * h);
  final parcalar = <int, _Parca>{};
  final yigin = <int>[];
  var n = 0;
  for (var b = 0; b < w * h; b++) {
    if (m[b] == 0 || etiket[b] != 0) continue;
    n++;
    final p = parcalar[n] = _Parca();
    etiket[b] = n;
    yigin.add(b);
    while (yigin.isNotEmpty) {
      final i = yigin.removeLast();
      final x = i % w, y = i ~/ w;
      p.alan++;
      p.x += x;
      p.y += y;
      for (final j in [if (x > 0) i - 1, if (x < w - 1) i + 1, if (y > 0) i - w, if (y < h - 1) i + w]) {
        if (m[j] == 1 && etiket[j] == 0) {
          etiket[j] = n;
          yigin.add(j);
        }
      }
    }
    p.x /= p.alan;
    p.y /= p.alan;
  }
  return (etiket, parcalar);
}

/// İçeride kalan boşlukları doldurur. [ortaAcik]: en büyük boşluk (çerçevenin
/// ortası) açık kalır.
Uint8List _doldur(Uint8List m, int w, int h, {required bool ortaAcik}) {
  final ters = Uint8List.fromList([for (final v in m) 1 - v]);
  final (etiket, parcalar) = _etiketle(ters, w, h);
  final disari = <int>{
    for (var x = 0; x < w; x++) ...[etiket[x], etiket[(h - 1) * w + x]],
    for (var y = 0; y < h; y++) ...[etiket[y * w], etiket[y * w + w - 1]],
  };
  int? orta;
  if (ortaAcik) {
    var alan = 0;
    for (final e in parcalar.entries) {
      if (!disari.contains(e.key) && e.value.alan > alan) {
        alan = e.value.alan;
        orta = e.key;
      }
    }
  }
  return Uint8List.fromList([
    for (var i = 0; i < w * h; i++)
      m[i] == 1 || (!disari.contains(etiket[i]) && etiket[i] != orta) ? 1 : 0,
  ]);
}

/// Her pikselin değeri [hedef] olan en yakın piksele Öklid uzaklığı
/// (Felzenszwalb–Huttenlocher, iki tek boyutlu geçiş)
Float32List _uzaklik(Uint8List m, int w, int h, {required int hedef}) {
  const sonsuz = 1e12;
  final g = Float64List(w * h);
  for (var i = 0; i < w * h; i++) {
    g[i] = m[i] == hedef ? 0 : sonsuz;
  }
  final n = math.max(w, h);
  final f = Float64List(n), d = Float64List(n), z = Float64List(n + 1);
  final v = Int32List(n);
  void gecis(int uzunluk) {
    var k = 0;
    v[0] = 0;
    z[0] = -sonsuz;
    z[1] = sonsuz;
    for (var q = 1; q < uzunluk; q++) {
      var s = ((f[q] + q * q) - (f[v[k]] + v[k] * v[k])) / (2 * q - 2 * v[k]);
      while (s <= z[k]) {
        k--;
        s = ((f[q] + q * q) - (f[v[k]] + v[k] * v[k])) / (2 * q - 2 * v[k]);
      }
      k++;
      v[k] = q;
      z[k] = s;
      z[k + 1] = sonsuz;
    }
    k = 0;
    for (var q = 0; q < uzunluk; q++) {
      while (z[k + 1] < q) {
        k++;
      }
      d[q] = (q - v[k]) * (q - v[k]) + f[v[k]];
    }
  }

  for (var x = 0; x < w; x++) {
    for (var y = 0; y < h; y++) {
      f[y] = g[y * w + x];
    }
    gecis(h);
    for (var y = 0; y < h; y++) {
      g[y * w + x] = d[y];
    }
  }
  final out = Float32List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      f[x] = g[y * w + x];
    }
    gecis(w);
    for (var x = 0; x < w; x++) {
      out[y * w + x] = math.sqrt(d[x]);
    }
  }
  return out;
}
