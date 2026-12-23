import 'package:futbol_card_server/routes/captain_routes.dart';
import 'package:test/test.dart';

void main() {
  Map<String, dynamic> b({Object? day = '2026-12-23', Object? card = 0, Object? tactic = 'none', Object? hint = false}) =>
      {'day': day, 'card': card, 'tactic': tactic, 'hint': hint};

  test('geçerli yanıt', () {
    expect(validCaptainAnswer(b()), isTrue);
    expect(validCaptainAnswer(b(hint: null)), isTrue);
  });

  test('hatalı yanıt veritabanına gitmez', () {
    for (final x in [
      <String, dynamic>{}, b(day: null), b(day: '2026-02-31'), b(day: '23.12.2026'), b(card: '0'), b(card: -1),
      b(card: 99), b(card: 1.5), b(tactic: null), b(tactic: 'x' * 40), b(hint: 'evet'),
    ]) {
      expect(validCaptainAnswer(x), isFalse, reason: '$x');
    }
  });
}
