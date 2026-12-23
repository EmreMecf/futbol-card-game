import 'dart:async';
import 'dart:ui' show FrameTiming;

import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

/// 103 — hareketli kart görünümünün kare maliyeti.
///
/// Maç ekranına benzer yerleşim: elde 8 kart, masada 1 büyük kart. Her
/// durumda 6 saniye ölçer, sonucu ekrana ve günlüğe yazar.
///
///   Gerçek telefon:  flutter run --profile -t tool/kart_olcum.dart
///
/// Her durumda köşede her karede değişen küçük bir kutu çizilir; böylece
/// kare üretimi eşit olur ve yalnız temanın eklediği maliyet görülür.
void main() => runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: _Olcum()));

/// (ad, tema, masadaki oynar, eldekilerin hepsi oynar)
const _durumlar = <(String, String?, bool, bool)>[
  ('isinma', 'card_skin_aurora', true, true),
  ('klasik', null, false, false),
  ('durgun aurora', 'card_skin_aurora', false, false),
  ('oynayan aurora', 'card_skin_aurora', true, false),
  ('oynayan ember', 'card_skin_ember', true, false),
  ('oynayan comet', 'card_skin_comet', true, false),
  ('klasik (tekrar)', null, false, false),
  ('hepsi oynar aurora', 'card_skin_aurora', true, true),
];

class _Olcum extends StatefulWidget {
  const _Olcum();
  @override
  State<_Olcum> createState() => _OlcumState();
}

class _OlcumState extends State<_Olcum> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
  final _kareler = <FrameTiming>[];
  final _sonuc = <String>[];
  int _i = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addTimingsCallback(_kareler.addAll);
    unawaited(_calistir());
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _calistir() async {
    for (_i = 0; _i < _durumlar.length; _i++) {
      setState(() {});
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      _kareler.clear();
      await Future<void>.delayed(const Duration(seconds: 6));
      final k = [..._kareler];
      double ms(Iterable<Duration> d, double p) {
        final l = d.map((x) => x.inMicroseconds / 1000).toList()..sort();
        return l.isEmpty ? 0 : l[((l.length - 1) * p).round()];
      }

      final yapi = k.map((f) => f.buildDuration), cizim = k.map((f) => f.rasterDuration);
      final uzun = k.where((f) => (f.buildDuration + f.rasterDuration).inMicroseconds > 16667).length;
      final satir = '${_durumlar[_i].$1}: ${(k.length / 6).toStringAsFixed(1)} kare/sn | '
          'yapı p50 ${ms(yapi, .5).toStringAsFixed(2)} p95 ${ms(yapi, .95).toStringAsFixed(2)} | '
          'çizim p50 ${ms(cizim, .5).toStringAsFixed(2)} p95 ${ms(cizim, .95).toStringAsFixed(2)} ms | '
          '16,7 ms üstü %${k.isEmpty ? 0 : (100 * uzun / k.length).toStringAsFixed(1)}';
      _sonuc.add(satir);
      debugPrint('OLCUM $satir');
    }
    _i = 0;
    debugPrint('OLCUM BITTI');
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final (_, tema, masa, el) = _durumlar[_i];
    Widget kart(int n, double w, bool oynar) => V21PlayerCard(
      name: 'Oyuncu $n', artKey: 'olcum-$n', position: CardPosition.values[n % 4],
      tier: CardTier.values[n % CardTier.values.length], power: 60 + n, width: w, skin: tema, skinMotion: oynar,
    );
    return Scaffold(
      backgroundColor: V21Colors.ink,
      body: SafeArea(
        child: Column(
          children: [
            RepaintBoundary(
              child: AnimatedBuilder(
                animation: _c,
                builder: (_, _) => Container(width: 8 + 8 * _c.value, height: 8, color: Colors.green),
              ),
            ),
            kart(0, 126, masa),
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [for (var n = 1; n <= 8; n++) kart(n, 84, el)]),
            Expanded(
              child: SingleChildScrollView(
                child: Text(_sonuc.join('\n'), style: const TextStyle(color: Colors.white, fontSize: 11)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
