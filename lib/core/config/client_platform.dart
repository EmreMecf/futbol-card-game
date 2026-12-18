import 'package:flutter/foundation.dart';

/// Sunucuya bildirilen platform: android | ios | web | other
String get clientPlatform {
  if (kIsWeb) return 'web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    _ => 'other',
  };
}

/// Cihazın dil ve bölge ayarı, BCP-47 biçiminde (ör. "tr-TR", "pt-BR").
/// Sunucu bunu yalnız kayıt anında saklar: yeni oyuncu hunisini ülkeye
/// göre ayırmak için (090). Oyunun görüntü dili bundan bağımsızdır.
String get deviceLocaleTag => PlatformDispatcher.instance.locale.toLanguageTag();
