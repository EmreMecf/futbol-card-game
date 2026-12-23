import 'package:futbol_card_server/routes/album_routes.dart';
import 'package:futbol_card_server/utils/api_response.dart';
import 'package:test/test.dart';

void main() {
  const id = '0b5a1c2e-1111-4222-8333-0123456789ab';
  test('vitrin isteği: yalnız kart kimliği listesi', () {
    expect(parseShowcase([id]), [id]);
    expect(parseShowcase(const []), isEmpty);
    for (final kotu in [null, 'x', 5, {'a': 1}, [1], ['$id}'], ['a,b'], List.filled(11, id)]) {
      expect(() => parseShowcase(kotu), throwsA(isA<ApiException>()), reason: '$kotu');
    }
  });
}
