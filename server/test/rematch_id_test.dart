import 'package:futbol_card_server/routes/match_routes.dart';
import 'package:futbol_card_server/utils/api_response.dart';
import 'package:test/test.dart';

void main() {
  test('rövanş: bozuk maç kimliği 404 olur, sunucu hatası vermez', () {
    const id = '0b5a1c2e-1111-4222-8333-0123456789ab';
    expect(requireMatchUuid(id), id);
    for (final kotu in ['', 'x', "$id'", '0b5a1c2e11114222833301234567 89ab']) {
      expect(() => requireMatchUuid(kotu), throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)));
    }
  });
}
