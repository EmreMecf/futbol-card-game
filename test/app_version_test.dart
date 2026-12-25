import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/features/monetization/monetization_models.dart';

/// Sürümün tek kaynağı pubspec'tir. Uygulama başka sürüm bildirirse sunucu
/// reklam, mağaza ve satın almayı yanlış sürüme göre açar ya da kapatır.
void main() {
  String oku(String yol) => File(yol).readAsStringSync();
  final surum = RegExp(r'^version:\s*(\d+\.\d+\.\d+)\+\d+', multiLine: true).firstMatch(oku('pubspec.yaml'))!.group(1)!;

  test('uygulamanın bildirdiği sürüm pubspec ile aynı', () => expect(kAppVersion, surum));

  test('yayın derlemeleri sürümü pubspec\'ten okur ve uygulamaya verir', () {
    for (final yol in [
      '.github/workflows/android-play.yml',
      '.github/workflows/ios-testflight.yml',
      '.github/workflows/web-oyna.yml',
    ]) {
      final s = oku(yol);
      expect(s, contains(r"grep -E '^version:' pubspec.yaml"), reason: yol);
      expect(s, contains(r'--dart-define=APP_VERSION="$SURUM"'), reason: yol);
      expect(RegExp(r'APP_VERSION="?\d').hasMatch(s), isFalse, reason: '$yol: elle yazılmış sürüm');
    }
  });

  test('Android ve iOS sürümü Flutter\'dan alır, elle yazılmaz', () {
    final android = ['android/app/build.gradle.kts', 'android/app/build.gradle'].firstWhere((y) => File(y).existsSync());
    expect(oku(android), contains('flutter.versionName'));
    expect(oku('ios/Runner/Info.plist'), contains(r'$(FLUTTER_BUILD_NAME)'));
  });

  test('istek sürümü tek sabitten gelir', () {
    final sabit = RegExp('''app_version['"]\\s*:\\s*['"]''');
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      expect(sabit.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
    }
  });
}
