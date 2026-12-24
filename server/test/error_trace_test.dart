import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'package:futbol_card_server/utils/api_response.dart';
import 'package:futbol_card_server/utils/idempotency.dart';
import 'package:futbol_card_server/utils/middlewares.dart';

void main() {
  Request istek([Map<String, String> baslik = const {}]) =>
      Request('POST', Uri.parse('http://yerel/api/sbc/x/submit'), headers: baslik);

  test('beklenmeyen hata: takip kimliği döner, iç ayrıntı sızmaz', () async {
    final cevap = await errorHandler()((_) => throw StateError('insert into users parola'))(istek());
    final govde = jsonDecode(await cevap.readAsString()) as Map<String, dynamic>;
    expect(cevap.statusCode, 500);
    expect(govde['trace_id'], matches(RegExp(r'^[0-9a-f]{8}$')));
    expect(jsonEncode(govde), isNot(contains('insert')));
  });

  test('istek anahtarı: yoksa null, kısa ise 400', () {
    expect(idempotencyKeyOf(istek()), isNull);
    expect(idempotencyKeyOf(istek({'Idempotency-Key': 'abcdefgh12'})), 'abcdefgh12');
    expect(() => idempotencyKeyOf(istek({'Idempotency-Key': 'kisa'})),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 400)));
  });
}
