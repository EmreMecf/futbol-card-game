import 'dart:convert';

import 'package:futbol_card_server/realtime/emote_socket.dart';
import 'package:test/test.dart';

const _mac = '11111111-2222-3333-4444-555555555555';

String _istek({String match = _mac, String emote = 'captain_clap', String type = 'emote_send'}) =>
    jsonEncode({'type': type, 'match_id': match, 'emote_id': emote});

void main() {
  late List<(String, String, String)> cagrilar;
  late DateTime saat;
  late EmoteSocketHandler h;
  Map<String, dynamic> sonuc = {'ok': true, 'retry_after_ms': 3000};

  setUp(() {
    cagrilar = [];
    saat = DateTime(2026, 1, 1);
    sonuc = {'ok': true, 'retry_after_ms': 3000};
    h = EmoteSocketHandler((u, m, e) async {
      cagrilar.add((u, m, e));
      return sonuc;
    }, now: () => saat);
  });

  test('gecerli istek veritabanina gider ve yanit doner', () async {
    final y = await h.handle('u1', _istek());
    expect(cagrilar, [('u1', _mac, 'captain_clap')]);
    expect(y, containsPair('type', 'emote_ack'));
    expect(y, containsPair('ok', true));
  });

  test('bicimi bozuk mesajlar yok sayilir', () async {
    for (final m in <Object?>[
      'ping',
      'selam',
      '{bozuk',
      '[]',
      _istek(type: 'baska'),
      _istek(match: 'x'),
      _istek(emote: "a'; drop table users;--"),
      jsonEncode({'type': 'emote_send', 'match_id': 5, 'emote_id': 'captain_clap'}),
      '{"type":"emote_send","x":"${'a' * 400}"}',
      <int>[1, 2],
    ]) {
      expect(await h.handle('u1', m), isNull, reason: '$m');
    }
    expect(cagrilar, isEmpty);
  });

  test('istek seli veritabanina ulasmaz; kullanicilar ayri sayilir', () async {
    await h.handle('u1', _istek());
    final y = await h.handle('u1', _istek());
    expect(y, containsPair('code', 'emote_cooldown'));
    await h.handle('u2', _istek());
    expect(cagrilar.length, 2);
    saat = saat.add(const Duration(seconds: 1));
    await h.handle('u1', _istek());
    expect(cagrilar.length, 3);
  });

  test('veritabani reddi koduyla iletilir', () async {
    sonuc = {'ok': false, 'code': 'emote_not_owned'};
    final y = await h.handle('u1', _istek());
    expect(y, containsPair('ok', false));
    expect(y, containsPair('code', 'emote_not_owned'));
  });

  test('veritabani hatasi baglantiyi dusurmez', () async {
    final bozuk = EmoteSocketHandler((u, m, e) async => throw StateError('db'));
    expect(await bozuk.handle('u1', _istek()), containsPair('code', 'emote_failed'));
  });
}
