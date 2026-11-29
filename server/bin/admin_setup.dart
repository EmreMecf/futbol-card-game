import 'dart:convert';
import 'dart:io';

import 'package:futbol_card_server/admin/admin_crypto.dart';
import 'package:futbol_card_server/auth/password_service.dart';
import 'package:futbol_card_server/config/env.dart';
import 'package:futbol_card_server/db/database.dart';

/// 069 — yönetici hesabı oluştur / yenile. Yalnız veritabanı erişimi olan
/// kişi çalıştırır. Parola ekrana yazılmaz ve parametre olarak ALINMAZ.
///
///   `dart run bin/admin_setup.dart oyuncu-adi giris-adi viewer|operator|owner`
///
/// Ortam: DB_* (sunucuyla aynı) ve ADMIN_SECRET_KEY (sunucuyla aynı).
/// ADMIN_SECRET_KEY üretmek için:  dart run bin/admin_setup.dart --anahtar
Future<void> main(List<String> args) async {
  if (args.length == 1 && args.first == '--anahtar') {
    stdout.writeln('ADMIN_SECRET_KEY=${base64.encode(randomBytes(32))}');
    return;
  }
  if (args.length != 3 || !const {'viewer', 'operator', 'owner'}.contains(args[2])) {
    stderr.writeln('Kullanim: dart run bin/admin_setup.dart <oyuncu-adi> <giris-adi> <viewer|operator|owner>');
    exit(64);
  }
  final anahtar = parseAdminKey(Env.adminSecretKey);
  if (anahtar == null) {
    stderr.writeln('ADMIN_SECRET_KEY tanimli degil ya da 32 bayt base64 degil.');
    exit(78);
  }
  String oku(String soru) {
    stdout.write(soru);
    final terminal = stdin.hasTerminal;
    if (terminal) stdin.echoMode = false;
    final v = stdin.readLineSync() ?? '';
    if (terminal) stdin.echoMode = true;
    stdout.writeln();
    return v;
  }

  final parola = oku('Yeni yonetici parolasi (en az 12 karakter): ');
  if (parola.length < 12) {
    stderr.writeln('Parola en az 12 karakter olmali.');
    exit(65);
  }
  if (parola != oku('Parola (tekrar): ')) {
    stderr.writeln('Parolalar ayni degil.');
    exit(65);
  }
  final gizli = randomBytes(20);
  final db = Database();
  await db.connect();
  try {
    await db.scalar('select admin_credential_set(@u, @l, @h, @t, @r, @b)', params: {
      'u': args[0],
      'l': args[1],
      'h': PasswordService.hash(parola),
      't': encryptSecret(anahtar, gizli),
      'r': args[2],
      'b': 'cli:${Platform.environment['USERNAME'] ?? Platform.environment['USER'] ?? 'bilinmiyor'}',
    });
  } finally {
    await db.close();
  }
  final b32 = base32Encode(gizli);
  stdout.writeln('Hesap hazir. Dogrulama uygulamasina ekle (bu bilgi bir daha GOSTERILMEZ):');
  stdout.writeln('  Anahtar: $b32');
  stdout.writeln('  otpauth://totp/FutbolCardArena:${args[1]}?secret=$b32&issuer=FutbolCardArena');
}
