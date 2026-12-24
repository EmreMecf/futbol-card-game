import 'package:futbol_card_server/routes/tournament_routes.dart';
import 'package:test/test.dart';

void main() {
  test('turnuva yanıtı: bozuk istek veritabanına ulaşmaz', () {
    const iyi = {'week': '2027-01-11', 'slot': 1, 'card': 0, 'tactic': 'none'};
    expect(validTournamentAnswer(iyi), isTrue);
    for (final kotu in [
      {'week': '2027-02-31'}, {'week': '11.01.2027'}, {'week': null}, {'slot': 0}, {'slot': 11}, {'slot': '1'},
      {'card': -1}, {'card': 1.5}, {'tactic': null}, {'tactic': 'x' * 31},
    ]) {
      expect(validTournamentAnswer({...iyi, ...kotu}), isFalse, reason: '$kotu');
    }
  });
}
