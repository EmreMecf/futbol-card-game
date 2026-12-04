import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/features/items/cosmetics/player_frames.dart';
import 'package:futbol_card/ui_v21/components/v21_framed.dart';
import 'package:material_ui/material_ui.dart';

/// 070 — başka oyuncuların çerçeveleri: toplu istek, saklama, hata ve
/// yerleşimi büyütmeyen çizim.

const _a = '00000000-0000-0000-0000-00000000000a';
const _b = '00000000-0000-0000-0000-00000000000b';

void main() {
  tearDown(() => getIt.reset());

  test('aynı karedeki oyuncular tek istekte; süre dolmadan yeniden sorulmaz', () async {
    final istekler = <List<String>>[];
    var saat = DateTime(2026);
    final f = PlayerFrames((ids) async {
      istekler.add(ids);
      return {
        'frames': {_a: 'frame_neon'},
      };
    }, now: () => saat);
    expect(f.frameOf(_a), isNull);
    expect(f.frameOf(_b), isNull);
    expect(f.frameOf('bot'), isNull, reason: 'kimlik değilse sorulmaz');
    await Future<void>.delayed(Duration.zero);
    expect(istekler, [
      [_a, _b],
    ]);
    expect(f.frameOf(_a), 'frame_neon');
    f.frameOf(_b);
    await Future<void>.delayed(Duration.zero);
    expect(istekler.length, 1);
    saat = saat.add(const Duration(minutes: 6));
    f.frameOf(_a);
    await Future<void>.delayed(Duration.zero);
    expect(istekler.length, 2);
  });

  test('istek hatasında çerçevesiz kalır, hata yayılmaz', () async {
    final f = PlayerFrames((ids) async => throw StateError('ag'));
    f.frameOf(_a);
    await Future<void>.delayed(Duration.zero);
    expect(f.frameOf(_a), isNull);
  });

  testWidgets('çerçeve çizilir ama yerleşim büyümez; bilinmeyen slug çizilmez', (t) async {
    getIt.registerSingleton(
      PlayerFrames(
        (ids) async => {
          'frames': {_a: 'frame_neon', _b: 'frame_gelecek'},
        },
      ),
    );
    await t.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              V21Framed(userId: _a, size: 40, child: SizedBox(key: Key('a'), width: 40, height: 40)),
              V21Framed(userId: _b, size: 40, child: SizedBox(key: Key('b'), width: 40, height: 40)),
            ],
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('cerceve-frame_neon')), findsOneWidget);
    expect(find.byKey(const Key('cerceve-frame_gelecek')), findsNothing);
    expect(t.getSize(find.byType(V21Framed).first), const Size(40, 40));
  });
}
