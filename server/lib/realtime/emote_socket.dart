import 'dart:convert';

/// 070 — WebSocket üzerinden emoji gönderme isteği.
///
/// İstemci → sunucu: `{"type":"emote_send","match_id":"…","emote_id":"…"}`
/// Sunucu → gönderen: `{"type":"emote_ack","match_id":…,"emote_id":…,
///                       "ok":bool,"code":…,"retry_after_ms":…}`
/// Sunucu → rakip (veritabanı bildirimiyle): `{"type":"emote_received",…}`
///
/// Bütün kurallar (katılımcı, aktif maç, sahiplik, deste, bekleme, sınır)
/// veritabanında `send_emote` içindedir. Burada yalnız biçim denetlenir ve
/// veritabanı çağrı seli engellenir. Görsel verisi taşınmaz.

/// Doğrulama ve gönderim (`select send_emote(...)`)
typedef EmoteSender = Future<Map<String, dynamic>> Function(String userId, String matchId, String emoteId);

final _uuid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
final _slug = RegExp(r'^[a-z0-9_]{3,60}$');

class EmoteSocketHandler {
  EmoteSocketHandler(this.send, {this.minGap = const Duration(milliseconds: 700), DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final EmoteSender send;

  /// Aynı kullanıcının iki isteği arasında veritabanına gitmeden beklenen süre
  final Duration minGap;
  final DateTime Function() _now;
  final _son = <String, DateTime>{};

  /// Gelen ham mesaj emoji isteği değilse null; öyleyse gönderene dönülecek
  /// yanıt (biçim bozuksa sessizce null: yanıt seli yaratılmaz).
  Future<Map<String, dynamic>?> handle(String userId, Object? message) async {
    if (message is! String || message.length > 300 || !message.startsWith('{')) return null;
    final Object? json;
    try {
      json = jsonDecode(message);
    } on FormatException {
      return null;
    }
    if (json is! Map || json['type'] != 'emote_send') return null;
    final mac = json['match_id'];
    final emoji = json['emote_id'];
    if (mac is! String || emoji is! String || !_uuid.hasMatch(mac) || !_slug.hasMatch(emoji)) return null;

    Map<String, dynamic> yanit(Map<String, dynamic> sonuc) => {
      'type': 'emote_ack',
      'match_id': mac,
      'emote_id': emoji,
      'ok': sonuc['ok'] == true,
      'code': sonuc['code'],
      'retry_after_ms': sonuc['retry_after_ms'],
    };

    final simdi = _now();
    final onceki = _son[userId];
    if (onceki != null && simdi.difference(onceki) < minGap) {
      return yanit({
        'ok': false,
        'code': 'emote_cooldown',
        'retry_after_ms': (minGap - simdi.difference(onceki)).inMilliseconds,
      });
    }
    if (_son.length > 5000) _son.removeWhere((_, t) => simdi.difference(t) > minGap);
    _son[userId] = simdi;

    try {
      return yanit(await send(userId, mac, emoji));
    } catch (e) {
      // ignore: avoid_print
      print('[EMOJI] Gonderilemedi: ${e.runtimeType}');
      return yanit({'ok': false, 'code': 'emote_failed'});
    }
  }
}
