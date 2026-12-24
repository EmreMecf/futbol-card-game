import 'package:futbol_card_server/routes/match_routes.dart';
import 'package:test/test.dart';

/// Hatalı akademi olayı veritabanına ulaşmadan reddedilir.
void main() {
  const id = '3f2504e0-4f89-41d3-9a0c-0305e82c3301';
  Map<String, Object?> olay(String ad, {Object? adim = 4, Object? cikis = false, Object? kimlik = id}) =>
      {'id': kimlik, 'name': ad, 'step': adim, 'exit': cikis};

  test('geçerli olaylar', () {
    for (final ad in ['skipped', 'bot_match', 'core_completed', 'completed']) {
      expect(validAcademyEvent(olay(ad, cikis: true)), isTrue, reason: ad);
    }
    expect(validAcademyEvent(olay('paused')), isTrue);
    expect(validAcademyEvent(olay('free_move')), isTrue);
    expect(validAcademyEvent(olay('free_move', cikis: true)), isFalse, reason: 'serbest hamle çıkış değildir');
    expect(validAcademyEvent(olay('replayed', cikis: null)), isTrue);
  });

  test('geçersiz olaylar', () {
    for (final e in [
      null, 'skipped', olay('bitti'), olay('paused', cikis: true), olay('skipped', adim: 18), olay('skipped', adim: -1),
      olay('skipped', adim: '4'), olay('skipped', cikis: 'evet'), olay('skipped', kimlik: 'x'), olay('skipped', kimlik: null),
    ]) {
      expect(validAcademyEvent(e), isFalse, reason: '$e');
    }
  });
}
