import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:pointycastle/export.dart' as pc;

/// APPLE İMZALI VERİ (JWS) DOĞRULAMASI — App Store Server Notifications V2.
///
/// Başlıktaki `x5c` zinciri [yaprak, ara, kök] doğrulanır:
///   1. kök, bilinen Apple kökünün KENDİSİDİR (SHA-256 parmak izi sabit),
///   2. ara sertifika kökle, yaprak ara sertifikayla imzalanmıştır ve
///      adlar zincirlenir,
///   3. imza anında üçü de geçerlidir; ara sertifika CA'dır, yaprak değildir,
///   4. Apple'ın amaç uzantıları vardır (yaprak: makbuz imzalama, ara: WWDR),
///   5. JWS yalnız ES256'dır ve yaprağın anahtarıyla doğrulanır.
///
/// İptal (OCSP) denetimi YOKTUR. Satın alma kararı yine yalnız Apple API
/// cevabıyla verilir; bu denetim sahte bildirimi daha girişte reddeder.
class AppleJwsException implements Exception {
  final String code;
  const AppleJwsException(this.code);
  @override
  String toString() => 'AppleJwsException($code)';
}

/// "Apple Root CA - G3" SHA-256 parmak izi. Kaynak: Apple destek sayfası
/// "List of available root certificates" (support.apple.com/121728);
/// seri 2D C5 FC 88 D2 C5 4B 95, bitiş 30 Nisan 2039.
const appleRootG3Sha256 = '63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179';

const _leafOid = '1.2.840.113635.100.6.11.1';
const _intermediateOid = '1.2.840.113635.100.6.2.1';

class AppleJwsVerifier {
  AppleJwsVerifier({Set<String>? rootFingerprints, DateTime Function()? now})
      : _kokler = rootFingerprints ?? const {appleRootG3Sha256},
        _now = now ?? DateTime.now;

  final Set<String> _kokler;
  final DateTime Function() _now;

  /// Doğrulanmış içerik; herhangi bir adım tutmazsa [AppleJwsException]
  Map<String, dynamic> verify(String jws) {
    try {
      return _verify(jws);
    } on AppleJwsException {
      rethrow;
    } catch (_) {
      // Bozuk base64 / DER / JSON: ayrıntı sızdırmadan reddet
      throw const AppleJwsException('malformed');
    }
  }

  Map<String, dynamic> _verify(String jws) {
    if (jws.length > 200000) throw const AppleJwsException('malformed');
    final p = jws.split('.');
    if (p.length != 3) throw const AppleJwsException('malformed');
    final baslik = jsonDecode(utf8.decode(_b64u(p[0]))) as Map<String, dynamic>;
    if (baslik['alg'] != 'ES256') throw const AppleJwsException('bad_algorithm');
    final x5c = baslik['x5c'];
    if (x5c is! List || x5c.length != 3) throw const AppleJwsException('bad_chain');
    final zincir = [for (final c in x5c) _Cert.parse(base64.decode(c as String))];
    final yaprak = zincir[0], ara = zincir[1], kok = zincir[2];

    if (!_kokler.contains(crypto.sha256.convert(kok.der).toString())) {
      throw const AppleJwsException('untrusted_root');
    }
    if (!_esit(yaprak.issuer, ara.subject) || !_esit(ara.issuer, kok.subject)) {
      throw const AppleJwsException('bad_chain');
    }
    if (!ara.signedBy(kok) || !yaprak.signedBy(ara)) throw const AppleJwsException('bad_chain_signature');
    if (!ara.isCa || yaprak.isCa) throw const AppleJwsException('bad_chain');
    if (!yaprak.extensions.contains(_leafOid) || !ara.extensions.contains(_intermediateOid)) {
      throw const AppleJwsException('wrong_purpose');
    }

    final imza = _b64u(p[2]);
    if (imza.length != 64 ||
        !yaprak.verify(utf8.encode('${p[0]}.${p[1]}'), _sayi(imza.sublist(0, 32)), _sayi(imza.sublist(32)),
            pc.SHA256Digest())) {
      throw const AppleJwsException('bad_signature');
    }
    final icerik = jsonDecode(utf8.decode(_b64u(p[1]))) as Map<String, dynamic>;
    // Geçerlilik, Apple'ın imzaladığı ana göre (imza yukarıda doğrulandı)
    final an = icerik['signedDate'];
    final zaman = an is int ? DateTime.fromMillisecondsSinceEpoch(an, isUtc: true) : _now().toUtc();
    for (final c in zincir) {
      if (zaman.isBefore(c.notBefore) || zaman.isAfter(c.notAfter)) throw const AppleJwsException('expired');
    }
    return icerik;
  }

  static Uint8List _b64u(String s) => base64Url.decode(base64Url.normalize(s));
}

bool _esit(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

BigInt _sayi(List<int> b) => b.fold(BigInt.zero, (t, x) => (t << 8) | BigInt.from(x));

/// En küçük DER okuyucu: yalnız sertifika alanları için
class _Der {
  _Der(this.tag, this.whole, this.content);
  final int tag;

  /// Etiket ve uzunluk dahil
  final Uint8List whole;
  final Uint8List content;

  static (_Der, int) read(Uint8List b, int at) {
    final tag = b[at];
    var i = at + 1;
    var uzunluk = b[i++];
    if (uzunluk >= 0x80) {
      final n = uzunluk & 0x7f;
      if (n == 0 || n > 3) throw const AppleJwsException('malformed');
      uzunluk = 0;
      for (var k = 0; k < n; k++) {
        uzunluk = (uzunluk << 8) | b[i++];
      }
    }
    final son = i + uzunluk;
    if (son > b.length) throw const AppleJwsException('malformed');
    return (_Der(tag, Uint8List.sublistView(b, at, son), Uint8List.sublistView(b, i, son)), son);
  }

  List<_Der> get children {
    final l = <_Der>[];
    var i = 0;
    while (i < content.length) {
      final (d, son) = read(content, i);
      l.add(d);
      i = son;
    }
    return l;
  }

  String get oid {
    final parcalar = <int>[];
    var v = 0;
    for (final x in content) {
      v = (v << 7) | (x & 0x7f);
      if (x < 0x80) {
        parcalar.add(v);
        v = 0;
      }
    }
    final ilk = parcalar.first;
    final a = ilk < 80 ? ilk ~/ 40 : 2;
    return [a, ilk - a * 40, ...parcalar.skip(1)].join('.');
  }

  DateTime get time {
    final s = ascii.decode(content);
    final uzun = tag == 0x18; // GeneralizedTime
    final yil = uzun ? int.parse(s.substring(0, 4)) : int.parse(s.substring(0, 2));
    final k = uzun ? 4 : 2;
    int at(int i) => int.parse(s.substring(k + i, k + i + 2));
    if (!s.endsWith('Z')) throw const AppleJwsException('malformed');
    return DateTime.utc(uzun ? yil : (yil < 50 ? 2000 + yil : 1900 + yil), at(0), at(2), at(4), at(6), at(8));
  }
}

class _Cert {
  _Cert._(this.der, this.tbs, this.issuer, this.subject, this.notBefore, this.notAfter, this.curve, this.point,
      this.signatureOid, this.signature, this.extensions, this.isCa);

  final Uint8List der;
  final Uint8List tbs;
  final Uint8List issuer;
  final Uint8List subject;
  final DateTime notBefore;
  final DateTime notAfter;
  final String curve;
  final Uint8List point;
  final String signatureOid;
  final Uint8List signature;
  final Set<String> extensions;
  final bool isCa;

  static _Cert parse(Uint8List der) {
    final (cert, son) = _Der.read(der, 0);
    if (son != der.length) throw const AppleJwsException('malformed');
    final [tbs, algoritma, imza] = cert.children;
    final alanlar = tbs.children;
    var i = alanlar.first.tag == 0xa0 ? 1 : 0; // sürüm
    i += 2; // seri, imza algoritması
    final issuer = alanlar[i++];
    final [once, sonra] = alanlar[i++].children;
    final subject = alanlar[i++];
    final [anahtarAlg, anahtar] = alanlar[i++].children;
    final uzantilar = <String>{};
    var ca = false;
    for (final a in alanlar.skip(i)) {
      if (a.tag != 0xa3) continue;
      for (final u in a.children.first.children) {
        final c = u.children;
        final oid = c.first.oid;
        uzantilar.add(oid);
        if (oid == '2.5.29.19') {
          // basicConstraints: OCTET STRING içinde SEQUENCE { cA BOOLEAN ... }
          final (seq, _) = _Der.read(c.last.content, 0);
          final ic = seq.children;
          ca = ic.isNotEmpty && ic.first.tag == 0x01 && ic.first.content.first != 0;
        }
      }
    }
    final alg = anahtarAlg.children;
    if (alg.first.oid != '1.2.840.10045.2.1') throw const AppleJwsException('bad_chain');
    return _Cert._(
      der,
      tbs.whole,
      issuer.whole,
      subject.whole,
      once.time,
      sonra.time,
      alg[1].oid,
      Uint8List.sublistView(anahtar.content, 1),
      algoritma.children.first.oid,
      Uint8List.sublistView(imza.content, 1),
      uzantilar,
      ca,
    );
  }

  bool signedBy(_Cert veren) {
    final ozet = switch (signatureOid) {
      '1.2.840.10045.4.3.2' => pc.SHA256Digest() as pc.Digest,
      '1.2.840.10045.4.3.3' => pc.SHA384Digest(),
      _ => throw const AppleJwsException('bad_algorithm'),
    };
    final (seq, _) = _Der.read(signature, 0);
    final [r, s] = seq.children;
    return veren.verify(tbs, _sayi(r.content), _sayi(s.content), ozet);
  }

  bool verify(List<int> veri, BigInt r, BigInt s, pc.Digest ozet) {
    final pc.ECDomainParameters egri = switch (curve) {
      '1.2.840.10045.3.1.7' => pc.ECCurve_secp256r1(),
      '1.3.132.0.34' => pc.ECCurve_secp384r1(),
      _ => throw const AppleJwsException('bad_algorithm'),
    };
    if (r <= BigInt.zero || s <= BigInt.zero || r >= egri.n || s >= egri.n) return false;
    final q = egri.curve.decodePoint(point);
    if (q == null) return false;
    final imzaci = pc.ECDSASigner(ozet)..init(false, pc.PublicKeyParameter<pc.ECPublicKey>(pc.ECPublicKey(q, egri)));
    return imzaci.verifySignature(Uint8List.fromList(veri), pc.ECSignature(r, s));
  }
}

/// İşlem içeren doğrulanmış bildirim
class AppleNotice {
  final String type;
  final String transactionId;
  const AppleNotice(this.type, this.transactionId);
}

/// Bildirimi ve içindeki işlem imzasını doğrular. Bu uygulamaya ait değilse
/// [AppleJwsException]; TEST gibi işlem taşımayan bildirimde null.
AppleNotice? readAppleNotice(String signedPayload, AppleJwsVerifier verifier, String bundleId) {
  final bildirim = verifier.verify(signedPayload);
  final tur = '${bildirim['notificationType']}';
  final veri = bildirim['data'];
  if (veri is! Map) return null;
  if (veri['bundleId'] != bundleId) throw const AppleJwsException('wrong_bundle');
  final ic = veri['signedTransactionInfo'];
  if (tur == 'TEST' || ic is! String) return null;
  final islem = verifier.verify(ic);
  if (islem['bundleId'] != bundleId) throw const AppleJwsException('wrong_bundle');
  final id = islem['transactionId'];
  return id == null ? null : AppleNotice(tur, '$id');
}
