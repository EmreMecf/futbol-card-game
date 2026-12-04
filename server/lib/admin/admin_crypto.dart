import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

/// 069 — yönetici girişi yardımcıları: TOTP (RFC 6238), base32, anahtar
/// şifreleme (AES-256-GCM) ve rastgele jeton.

final _rastgele = Random.secure();

Uint8List randomBytes(int n) => Uint8List.fromList(List.generate(n, (_) => _rastgele.nextInt(256)));

String randomToken([int n = 32]) => base64Url.encode(randomBytes(n)).replaceAll('=', '');

String sha256Hex(String v) => sha256.convert(utf8.encode(v)).toString();

/// Zamanlama saldırısına karşı sabit süreli karşılaştırma
bool constantEquals(String a, String b) {
  if (a.length != b.length) return false;
  var fark = 0;
  for (var i = 0; i < a.length; i++) {
    fark |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return fark == 0;
}

const _b32 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

String base32Encode(List<int> veri) {
  final out = StringBuffer();
  var tampon = 0, bit = 0;
  for (final b in veri) {
    tampon = ((tampon << 8) | b) & 0xFFFFFF;
    bit += 8;
    while (bit >= 5) {
      out.write(_b32[(tampon >> (bit - 5)) & 31]);
      bit -= 5;
    }
  }
  if (bit > 0) out.write(_b32[(tampon << (5 - bit)) & 31]);
  return out.toString();
}

Uint8List base32Decode(String s) {
  final out = <int>[];
  var tampon = 0, bit = 0;
  for (final c in s.toUpperCase().replaceAll(RegExp(r'[\s=]'), '').split('')) {
    final v = _b32.indexOf(c);
    if (v < 0) throw const FormatException('base32');
    tampon = ((tampon << 5) | v) & 0xFFFFFF;
    bit += 5;
    if (bit >= 8) {
      out.add((tampon >> (bit - 8)) & 255);
      bit -= 8;
    }
  }
  return Uint8List.fromList(out);
}

/// RFC 6238 (HMAC-SHA1, 30 sn, 6 hane)
String totpCode(List<int> secret, int step, {int digits = 6}) {
  final sayac = ByteData(8)..setUint64(0, step);
  final h = Hmac(sha1, secret).convert(sayac.buffer.asUint8List()).bytes;
  final i = h.last & 0xF;
  final n = ((h[i] & 0x7F) << 24) | (h[i + 1] << 16) | (h[i + 2] << 8) | h[i + 3];
  var mod = 1;
  for (var k = 0; k < digits; k++) {
    mod *= 10;
  }
  return (n % mod).toString().padLeft(digits, '0');
}

int totpStep(DateTime now) => now.toUtc().millisecondsSinceEpoch ~/ 30000;

/// Geçerli kodun adımı (±1 adım saat farkı); [after] ve öncesi kabul edilmez
/// (aynı kod ikinci kez geçmez). Geçersizse null.
int? totpMatch(List<int> secret, String code, DateTime now, {int after = 0}) {
  if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) return null;
  final adim = totpStep(now);
  for (final s in [adim - 1, adim, adim + 1]) {
    if (s > after && constantEquals(totpCode(secret, s), code)) return s;
  }
  return null;
}

/// ADMIN_SECRET_KEY: base64 ile 32 bayt. Biçim yanlışsa null (panel kapalı).
Uint8List? parseAdminKey(String? b64) {
  if (b64 == null || b64.trim().isEmpty) return null;
  try {
    final k = base64.decode(base64.normalize(b64.trim()));
    return k.length == 32 ? k : null;
  } on FormatException {
    return null;
  }
}

/// AES-256-GCM: base64(nonce(12) || şifreli+etiket)
String encryptSecret(Uint8List key, List<int> plain) {
  final nonce = randomBytes(12);
  final c = GCMBlockCipher(AESEngine())
    ..init(true, AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)));
  final out = c.process(Uint8List.fromList(plain));
  return base64.encode([...nonce, ...out]);
}

Uint8List decryptSecret(Uint8List key, String enc) {
  final ham = base64.decode(enc);
  final c = GCMBlockCipher(AESEngine())
    ..init(false, AEADParameters(KeyParameter(key), 128, ham.sublist(0, 12), Uint8List(0)));
  return c.process(ham.sublist(12));
}
