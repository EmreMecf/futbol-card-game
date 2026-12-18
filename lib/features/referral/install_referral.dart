import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:play_install_referrer/play_install_referrer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/app_config.dart';
import 'referral.dart';

/// 091: davet bağlantısıyla gelip oyunu MAĞAZADAN YENİ kuran oyuncunun kodu.
///
/// Uygulama kurulmadan önce tıklanan bağlantının bilgisi iki yolla gelir;
/// ikisi de yalnız ilk açılışta, bir kez denenir:
///   * Android: Google Play, mağaza bağlantısındaki `referrer` parametresini
///     kurulumla birlikte iletir (Play Install Referrer). Davet bağlantısı
///     `utm_content=KOD` taşır.
///   * iPhone: Apple böyle bir yol sunmaz. Davet sayfasındaki App Store
///     düğmesi davet adresini (`https://futbolcardarena.com/d/KOD`) panoya
///     kopyalar; uygulama ilk açılışta panoda bu adresi arar. iOS bu sırada
///     oyuncuya bir kez "yapıştırmaya izin ver" diye sorar.
/// Bulunan kod [PendingReferral]'a verilir: oturum açılınca kendisi girilir.
class InstallReferral {
  static const _anahtar = 'referral_install_checked';

  final PendingReferral _pending;
  final Future<String?> Function() _androidReferrer;
  final Future<String?> Function() _clipboardText;
  final TargetPlatform Function() _platform;

  /// Yeni kurulum mu (cihazda oturum yok)? Güncellemeden sonra eski
  /// oyuncuya iOS yapıştırma izni sorulmasın diye; false ise hiç denenmez.
  final Future<bool> Function() _freshInstall;

  InstallReferral(
    this._pending, {
    required Future<bool> Function() freshInstall,
    Future<String?> Function()? androidReferrer,
    Future<String?> Function()? clipboardText,
    TargetPlatform Function()? platform,
  }) : _androidReferrer = androidReferrer ?? _playReferrer,
       _clipboardText = clipboardText ?? _pano,
       _platform = platform ?? (() => defaultTargetPlatform),
       _freshInstall = freshInstall; // ignore: prefer_initializing_formals

  static Future<String?> _playReferrer() async => (await PlayInstallReferrer.installReferrer).installReferrer;

  static Future<String?> _pano() async {
    // hasStrings izin sormaz; boş panoda iOS uyarısı hiç çıkmaz
    if (!await Clipboard.hasStrings()) return null;
    return (await Clipboard.getData(Clipboard.kTextPlain))?.text;
  }

  /// Play referrer metninden kod: `utm_source=davet&utm_medium=arkadas&utm_content=KOD`
  static String? codeFromPlayReferrer(String? referrer) {
    if (referrer == null || referrer.isEmpty) return null;
    try {
      final q = Uri.splitQueryString(referrer);
      if (q['utm_source'] != 'davet') return null;
      final kod = q['utm_content'];
      return kod == null ? null : ReferralLinks.normalize(kod);
    } on FormatException {
      return null;
    }
  }

  /// Panodaki metinde davet adresi: `…futbolcardarena.com/d/KOD`
  static String? codeFromClipboard(String? text) {
    if (text == null || text.length > 500) return null;
    final site = RegExp.escape(Uri.parse(AppConfig.siteUrl).host);
    final m = RegExp('$site/d/([A-Za-z0-9]{8})(?![A-Za-z0-9])').firstMatch(text);
    return m == null ? null : ReferralLinks.normalize(m.group(1)!);
  }

  /// İlk açılışta bir kez çağrılır; web'de ve sonraki açılışlarda hiçbir şey yapmaz.
  Future<void> checkOnce() async {
    if (kIsWeb) return;
    final depo = await SharedPreferences.getInstance();
    if (depo.getBool(_anahtar) ?? false) return;
    String? kod;
    try {
      if (!await _freshInstall()) {
        await depo.setBool(_anahtar, true);
        return;
      }
      kod = switch (_platform()) {
        TargetPlatform.android => codeFromPlayReferrer(await _androidReferrer()),
        TargetPlatform.iOS => codeFromClipboard(await _clipboardText()),
        _ => null,
      };
    } catch (_) {
      // Play Hizmetleri yok, zaman aşımı, pano okunamadı: davet kodu elle girilebilir
      kod = null;
    }
    await depo.setBool(_anahtar, true);
    if (kod != null && await _pending.peek() == null) await _pending.save(kod);
  }
}
