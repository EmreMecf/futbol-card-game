import 'dart:convert';
import 'dart:io';

import 'package:futbol_card_server/monetization/apple_jws.dart';
import 'package:test/test.dart';

/// Apple bildirim imzası: sertifika zinciri, amaç uzantıları, süre, imza.
/// Örnekler SAHTE bir test zinciriyle üretildi (gerçek Apple verisi değil).
void main() {
  final f = (jsonDecode(File('test/fixtures/apple_jws.json').readAsStringSync()) as Map).cast<String, String>();
  final dogrulayici = AppleJwsVerifier(rootFingerprints: {f['root_sha256']!});

  Matcher red(String kod) => throwsA(isA<AppleJwsException>().having((e) => e.code, 'code', kod));

  test('geçerli zincir ve iç işlem imzası doğrulanır', () {
    final b = dogrulayici.verify(f['valid']!);
    expect(b['notificationType'], 'REFUND');
    final ic = dogrulayici.verify((b['data'] as Map)['signedTransactionInfo'] as String);
    expect(ic['transactionId'], '2000000123');
  });

  test('bildirim okuma: paket kimliği, iç imza ve TEST bildirimi', () {
    final b = readAppleNotice(f['valid']!, dogrulayici, 'com.test.app')!;
    expect((b.type, b.transactionId), ('REFUND', '2000000123'));
    expect(readAppleNotice(f['test_notification']!, dogrulayici, 'com.test.app'), isNull);
    expect(() => readAppleNotice(f['wrong_bundle']!, dogrulayici, 'com.test.app'), red('wrong_bundle'));
    expect(() => readAppleNotice(f['inner_rogue']!, dogrulayici, 'com.test.app'), red('untrusted_root'));
    expect(() => readAppleNotice(f['rogue_chain']!, dogrulayici, 'com.test.app'), red('untrusted_root'));
  });

  test('üretim ayarı yalnız Apple köküne güvenir', () {
    expect(() => AppleJwsVerifier().verify(f['valid']!), red('untrusted_root'));
    expect(appleRootG3Sha256, matches(RegExp(r'^[0-9a-f]{64}$')));
  });

  test('yabancı kök, ödünç kök ve kısa zincir reddedilir', () {
    expect(() => dogrulayici.verify(f['rogue_chain']!), red('untrusted_root'));
    // Gerçek kökü başlığa koymak yetmez: adlar ve imzalar zincirlenmeli
    expect(() => dogrulayici.verify(f['borrowed_root']!),
        throwsA(isA<AppleJwsException>().having((e) => e.code, 'code', startsWith('bad_chain'))));
    expect(() => dogrulayici.verify(f['short_chain']!), red('bad_chain'));
  });

  test('amaç uzantısı, süre, CA yaprak ve yanlış anahtar reddedilir', () {
    expect(() => dogrulayici.verify(f['wrong_purpose']!), red('wrong_purpose'));
    expect(() => dogrulayici.verify(f['expired_leaf']!), red('expired'));
    expect(() => dogrulayici.verify(f['ca_leaf']!), red('bad_chain'));
    expect(() => dogrulayici.verify(f['wrong_key']!), red('bad_signature'));
  });

  test('kurcalanmış içerik, imzasız ve bozuk girdi reddedilir', () {
    final p = f['valid']!.split('.');
    final icerik = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(p[1])))) as Map<String, dynamic>;
    final sahte = base64Url.encode(utf8.encode(jsonEncode({...icerik, 'notificationType': 'ONE_TIME_CHARGE'})));
    expect(() => dogrulayici.verify('${p[0]}.${sahte.replaceAll('=', '')}.${p[2]}'), red('bad_signature'));
    final none = base64Url.encode(utf8.encode(jsonEncode({'alg': 'none'}))).replaceAll('=', '');
    expect(() => dogrulayici.verify('$none.${p[1]}.'), red('bad_algorithm'));
    for (final bozuk in ['', 'a.b', 'a.b.c', '${p[0]}.${p[1]}.${p[2]}.x', 'e30.e30.e30']) {
      expect(() => dogrulayici.verify(bozuk), throwsA(isA<AppleJwsException>()), reason: bozuk);
    }
  });
}
