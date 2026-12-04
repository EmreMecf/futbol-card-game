import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:web_socket_channel/web_socket_channel.dart';

/// İKİ OYUNCULU EMOJİ TESTİ (gerçek sunucu + PostgreSQL)
///
/// İki yeni oyuncu açar, eşleştirir, iki WebSocket üzerinden emoji gönderir
/// ve sunucu kurallarını doğrular. Sunucuda `emote_settings.enabled = true`
/// olmalı.
///
///   API=http://localhost:8080 dart run tool/emote_test.dart
Future<void> main() async {
  final kok = Platform.environment['API'] ?? 'http://localhost:8080';
  final base = '$kok/api';
  final wsBase = '${kok.replaceFirst('http', 'ws')}/ws';
  final client = HttpClient();
  final ek = DateTime.now().millisecondsSinceEpoch.toString().substring(5);
  var gecti = 0, kaldi = 0;
  void kontrol(String ad, bool kosul, [Object? ayrinti]) {
    kosul ? gecti++ : kaldi++;
    stdout.writeln('${kosul ? 'GECTI' : 'KALDI'}: $ad${kosul ? '' : ' -> $ayrinti'}');
  }

  Future<(int, Map<String, dynamic>)> istek(String metot, String yol, {Object? govde, String? token}) async {
    final req = await client.openUrl(metot, Uri.parse('$base$yol'));
    req.headers.set('content-type', 'application/json');
    if (token != null) req.headers.set('authorization', 'Bearer $token');
    if (govde != null) req.add(utf8.encode(jsonEncode(govde)));
    final res = await req.close();
    final metin = await res.transform(utf8.decoder).join();
    return (res.statusCode, metin.isEmpty ? <String, dynamic>{} : jsonDecode(metin) as Map<String, dynamic>);
  }

  final oyuncu = <({String token, String id, String deste})>[];
  for (final ad in ['em1', 'em2', 'em3']) {
    final (_, c) = await istek('POST', '/auth/register',
        govde: {'email': '$ad$ek@test.local', 'password': 'Deneme-12345', 'username': '$ad$ek'});
    final token = (c['tokens'] as Map?)?['access_token'] as String? ?? c['access_token'] as String;
    final (_, d) = await istek('GET', '/game/decks', token: token);
    oyuncu.add((
      token: token,
      id: (c['user'] as Map)['id'] as String,
      deste: ((d['decks'] as List).first as Map)['id'] as String,
    ));
  }

  final gelen = [<Map<String, dynamic>>[], <Map<String, dynamic>>[], <Map<String, dynamic>>[]];
  final soket = <WebSocketChannel>[];
  for (var i = 0; i < 3; i++) {
    final s = WebSocketChannel.connect(Uri.parse('$wsBase?token=${oyuncu[i].token}'));
    await s.ready;
    s.stream.listen((m) => gelen[i].add(jsonDecode(m as String) as Map<String, dynamic>));
    soket.add(s);
  }

  await istek('POST', '/match/find', govde: {'deck_id': oyuncu[0].deste}, token: oyuncu[0].token);
  final (_, eslesme) = await istek('POST', '/match/find', govde: {'deck_id': oyuncu[1].deste}, token: oyuncu[1].token);
  final mac = eslesme['match_id'] as String?;
  kontrol('iki oyuncu eslesti', mac != null, eslesme);
  if (mac == null) exit(1);

  Future<void> bekle([int ms = 900]) => Future<void>.delayed(Duration(milliseconds: ms));

  /// i. oyuncu gönderir; kendi yanıtı döner
  Future<Map<String, dynamic>?> gonder(int i, String emoji, {String? match, int bekleMs = 900}) async {
    final once = gelen[i].length;
    soket[i].sink.add(jsonEncode({'type': 'emote_send', 'match_id': match ?? mac, 'emote_id': emoji}));
    await bekle(bekleMs);
    return gelen[i].skip(once).where((m) => m['type'] == 'emote_ack').firstOrNull;
  }

  List<Map<String, dynamic>> alinan(int i) => gelen[i].where((m) => m['type'] == 'emote_received').toList();

  await bekle();
  final (_, durumOnce) = await istek('GET', '/match/$mac/state', token: oyuncu[0].token);

  final kronometre = Stopwatch()..start();
  final ilkAlim = Completer<int>();
  final izle = Timer.periodic(const Duration(milliseconds: 5), (t) {
    if (alinan(1).isNotEmpty && !ilkAlim.isCompleted) ilkAlim.complete(kronometre.elapsedMilliseconds);
  });
  final y1 = await gonder(0, 'captain_clap');
  izle.cancel();
  kontrol('gonderim onaylandi', y1?['ok'] == true, y1);
  kontrol('rakip aldi', alinan(1).length == 1, alinan(1));
  if (ilkAlim.isCompleted) stdout.writeln('      rakibe ulasma suresi: ${await ilkAlim.future} ms');
  final mesaj = alinan(1).isEmpty ? <String, dynamic>{} : alinan(1).first;
  kontrol(
    'mesaj yalniz kimlik tasir',
    mesaj.keys.toSet().difference({'type', 'match_id', 'user_id', 'emote_id', 'at'}).isEmpty &&
        mesaj['emote_id'] == 'captain_clap' &&
        mesaj['user_id'] == oyuncu[0].id,
    mesaj,
  );
  kontrol('gonderene emote_received gitmedi', alinan(0).isEmpty, alinan(0));
  kontrol('ucuncu oyuncu hicbir sey almadi', alinan(2).isEmpty, alinan(2));

  final y2 = await gonder(0, 'captain_laugh');
  kontrol('bekleme suresi', y2?['code'] == 'emote_cooldown', y2);
  final y3 = await gonder(1, 'captain_laugh');
  kontrol('rakip de gonderebilir', y3?['ok'] == true && alinan(0).length == 1, y3);
  await bekle(2200);
  final y4 = await gonder(0, 'captain_victory');
  kontrol('sahip olunmayan engellendi', y4?['code'] == 'emote_not_owned', y4);
  final y5 = await gonder(2, 'captain_clap');
  kontrol('katilimci olmayan engellendi', y5?['code'] == 'match_not_found', y5);

  // Seli: art arda 20 istek, en fazla biri rakibe ulasir
  await bekle(1500);
  final once = alinan(1).length;
  for (var i = 0; i < 20; i++) {
    soket[0].sink.add(jsonEncode({'type': 'emote_send', 'match_id': mac, 'emote_id': 'captain_clap'}));
  }
  await bekle(2000);
  kontrol('sel korumasi (20 istek -> 1)', alinan(1).length - once == 1, alinan(1).length - once);

  // Ayni oyuncunun iki cihazi ayni anda: rakibe yalniz biri ulasir
  final ikinci = WebSocketChannel.connect(Uri.parse('$wsBase?token=${oyuncu[0].token}'));
  await ikinci.ready;
  ikinci.stream.listen((_) {});
  await bekle(3500);
  final onceIki = alinan(1).length;
  for (final s in [soket[0], ikinci]) {
    s.sink.add(jsonEncode({'type': 'emote_send', 'match_id': mac, 'emote_id': 'captain_clap'}));
  }
  await bekle(1500);
  kontrol('iki cihaz ayni anda -> rakibe 1', alinan(1).length - onceIki == 1, alinan(1).length - onceIki);
  await ikinci.sink.close();

  // Rakip koparken gonderilen emoji kuyruklanmaz; yeniden baglaninca akar
  await soket[1].sink.close();
  await bekle(3500);
  final kopukken = await gonder(0, 'captain_clap');
  kontrol('rakip kopukken gonderim kabul edilir', kopukken?['ok'] == true, kopukken);
  final yeni = WebSocketChannel.connect(Uri.parse('$wsBase?token=${oyuncu[1].token}'));
  await yeni.ready;
  final yeniGelen = <Map<String, dynamic>>[];
  yeni.stream.listen((m) => yeniGelen.add(jsonDecode(m as String) as Map<String, dynamic>));
  soket[1] = yeni;
  await bekle(1500);
  kontrol('yeniden baglaninca eski emoji tekrar gelmez',
      !yeniGelen.any((m) => m['type'] == 'emote_received'), yeniGelen);
  await bekle(2500);
  await gonder(0, 'captain_laugh');
  kontrol('yeniden baglanan rakip yeni emojiyi alir',
      yeniGelen.any((m) => m['type'] == 'emote_received' && m['emote_id'] == 'captain_laugh'), yeniGelen);

  // Gecersiz jetonla soket acilamaz
  var reddedildi = false;
  try {
    final sahte = WebSocketChannel.connect(Uri.parse('$wsBase?token=sahte.jeton.x'));
    await sahte.ready;
    await sahte.sink.close();
  } catch (_) {
    reddedildi = true;
  }
  kontrol('gecersiz jetonla baglanti reddedilir', reddedildi);

  // Bozuk mesaj baglantiyi dusurmez
  soket[0].sink.add('{bozuk');
  soket[0].sink.add('ping');
  await bekle();
  kontrol('bozuk mesajdan sonra ping calisiyor', gelen[0].any((m) => m['type'] == 'pong'), gelen[0].last);

  final (_, durumSonra) = await istek('GET', '/match/$mac/state', token: oyuncu[0].token);
  bool ayni(String k) => '${durumOnce[k]}' == '${durumSonra[k]}';
  kontrol(
    'mac durumu degismedi',
    ['status', 'round_number', 'my_score', 'opponent_score', 'is_my_turn', 'turn_deadline'].every(ayni),
    '$durumOnce / $durumSonra',
  );

  // Deste ve katalog uclari
  final (k1, katalog) = await istek('GET', '/emotes', token: oyuncu[0].token);
  kontrol('katalog 10 emoji', k1 == 200 && (katalog['emotes'] as List).length == 10, katalog);
  final (k2, red) = await istek('PUT', '/emotes/deck', govde: {'slugs': ['captain_cry']}, token: oyuncu[0].token);
  kontrol('sahip olunmayan deste 409', k2 == 409 && red['code'] == 'emote_not_owned', '$k2 $red');
  final (k3, _) = await istek('PUT', '/emotes/deck', govde: {'slugs': ['captain_clap']}, token: oyuncu[0].token);
  kontrol('deste kaydedildi', k3 == 200, k3);
  final (k4, _) = await istek('PUT', '/emotes/deck', govde: {'slugs': ['a,b}']}, token: oyuncu[0].token);
  kontrol('bozuk deste 400', k4 == 400, k4);
  await bekle(1500);
  final y6 = await gonder(0, 'captain_laugh');
  kontrol('desteden cikan gonderilemez', y6?['code'] == 'emote_not_equipped', y6);
  final (k5, cerceve) = await istek('GET', '/social/frames?ids=${oyuncu[0].id},${oyuncu[1].id}', token: oyuncu[0].token);
  kontrol('cerceve sorgusu 200', k5 == 200 && cerceve['frames'] is Map, '$k5 $cerceve');
  final (k6, _) = await istek('GET', '/social/frames?ids=x', token: oyuncu[0].token);
  kontrol('bozuk cerceve sorgusu 400', k6 == 400, k6);

  await istek('POST', '/match/$mac/surrender', token: oyuncu[1].token, govde: <String, dynamic>{});
  await bekle(1500);
  final y7 = await gonder(0, 'captain_clap');
  kontrol('biten macta engellendi', y7?['code'] == 'match_not_active', y7);

  for (final s in soket) {
    await s.sink.close();
  }
  client.close();
  stdout.writeln('SONUC: $gecti gecti, $kaldi kaldi');
  exit(kaldi == 0 ? 0 : 1);
}
