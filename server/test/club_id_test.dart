import 'package:futbol_card_server/routes/club_routes.dart';
import 'package:futbol_card_server/utils/api_response.dart';
import 'package:test/test.dart';

void main() {
  test('kulüp: bozuk kimlik 400 olur, sunucu hatası vermez', () {
    const id = '0b5a1c2e-1111-4222-8333-0123456789ab';
    expect(requireClubUuid(id), id);
    for (final kotu in [null, 5, '', 'x', "$id'", [id]]) {
      expect(() => requireClubUuid(kotu), throwsA(isA<ApiException>().having((e) => e.status, 'status', 400)));
    }
  });
}
