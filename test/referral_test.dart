import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/features/referral/install_referral.dart';
import 'package:futbol_card/features/referral/referral.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:material_ui/material_ui.dart' show ChangeNotifier;
import 'package:shared_preferences/shared_preferences.dart';

class _Oturum extends ChangeNotifier {
  bool acik = false;
  void ac() {
    acik = true;
    notifyListeners();
  }
}

void main() {
  group('ReferralLinks', () {
    test('uygulamayı açan adresten kod', () {
      expect(ReferralLinks.codeFromUri(Uri.parse('futbolcard://kod/K7M2QX9A')), 'K7M2QX9A');
      expect(ReferralLinks.codeFromUri(Uri.parse('futbolcard:///kod/k7m2qx9a')), 'K7M2QX9A');
      // Dostluk maçı daveti ve başka adresler davet kodu değildir
      expect(ReferralLinks.codeFromUri(Uri.parse('futbolcard://davet/K7M2QX9A')), isNull);
      expect(ReferralLinks.codeFromUri(Uri.parse('https://futbolcardarena.com/d/K7M2QX9A')), isNull);
      expect(ReferralLinks.codeFromUri(Uri.parse('futbolcard://kod/K7M2QX9')), isNull);
    });

    test('yazılan kod sadeleşir; karışan harfler (O, I, L, 0, 1) geçersiz', () {
      expect(ReferralLinks.normalize(' k7m2-qx9a '), 'K7M2QX9A');
      expect(ReferralLinks.normalize('K7M2QX9O'), isNull);
      expect(ReferralLinks.normalize('K7M2QX91'), isNull);
      expect(ReferralLinks.normalize(''), isNull);
    });

    test('paylaşılan bağlantı siteye gider', () {
      expect(ReferralLinks.shareUrl('K7M2QX9A'), 'https://futbolcardarena.com/d/K7M2QX9A');
    });
  });

  test('ReferralStatus sunucu cevabını okur', () {
    final s = ReferralStatus.fromJson({
      'code': 'K7M2QX9A',
      'rules': {'invitee_gems': 50, 'inviter_gems': 60, 'inviter_cap': 20, 'matches_needed': 3, 'entry_days': 7},
      'invited': 2,
      'qualified': 1,
      'rewarded': 1,
      'recent': [
        {'username': 'ali', 'qualified': true},
        {'username': 'veli', 'qualified': false},
      ],
      'invited_by': 'ayse',
      'my_progress': 1,
      'can_enter_code': false,
    });
    expect(s.code, 'K7M2QX9A');
    expect(s.inviterGems, 60);
    expect(s.recent.map((r) => r.username), ['ali', 'veli']);
    expect(s.recent.first.qualified, isTrue);
    expect(s.invitedBy, 'ayse');
    expect(s.myProgress, 1);
    expect(s.canEnterCode, isFalse);
  });

  group('PendingReferral', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('oturum yokken bekler, oturum açılınca bir kez gönderir', () async {
      final oturum = _Oturum();
      final gonderilen = <String>[];
      final p = PendingReferral(
        (k) async {
          gonderilen.add(k);
          return const ReferralStatus(code: 'AAAAAAAA');
        },
        isSignedIn: () => oturum.acik,
        sessionChanges: oturum,
      );
      await p.save('K7M2QX9A');
      expect(gonderilen, isEmpty);
      expect(await p.peek(), 'K7M2QX9A');

      oturum.ac();
      await Future<void>.delayed(Duration.zero);
      await p.tryApply();
      expect(gonderilen, ['K7M2QX9A']);
      expect(await p.peek(), isNull);
    });

    test('kural hatasında kod silinir, ağ hatasında saklanır', () async {
      var hata = const AppException(message: 'x', technicalDetail: 'referral_too_late');
      final p = PendingReferral((k) async => throw hata, isSignedIn: () => true);
      await p.save('K7M2QX9A');
      expect(await p.peek(), isNull);

      hata = AppException.network();
      await p.save('K7M2QX9A');
      expect(await p.peek(), 'K7M2QX9A');
    });
  });

  group('InstallReferral (mağazadan yeni kurulum)', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('Play referrer metninden kod', () {
      expect(InstallReferral.codeFromPlayReferrer('utm_source=davet&utm_medium=arkadas&utm_content=K7M2QX9A'), 'K7M2QX9A');
      expect(InstallReferral.codeFromPlayReferrer('utm_source=google-play&utm_medium=organic'), isNull);
      expect(InstallReferral.codeFromPlayReferrer('utm_source=davet&utm_medium=arkadas'), isNull);
      expect(InstallReferral.codeFromPlayReferrer(null), isNull);
    });

    test('panodaki davet adresinden kod', () {
      expect(InstallReferral.codeFromClipboard('https://futbolcardarena.com/d/K7M2QX9A'), 'K7M2QX9A');
      // Paylaşılan mesajın tamamı kopyalanmış olabilir
      expect(InstallReferral.codeFromClipboard('Kodum: K7M2QX9A\nhttps://futbolcardarena.com/d/k7m2qx9a'), 'K7M2QX9A');
      expect(InstallReferral.codeFromClipboard('K7M2QX9A'), isNull, reason: 'yalnız kod: başka bir şey de olabilir');
      expect(InstallReferral.codeFromClipboard('https://baska.com/d/K7M2QX9A'), isNull);
      expect(InstallReferral.codeFromClipboard('https://futbolcardarena.com/d/K7M2QX9AB'), isNull);
    });

    InstallReferral kur(PendingReferral p, TargetPlatform platform, {bool yeni = true, List<String>? okunan}) => InstallReferral(
      p,
      freshInstall: () async => yeni,
      platform: () => platform,
      androidReferrer: () async {
        okunan?.add('play');
        return 'utm_source=davet&utm_content=B2C3D4E5';
      },
      clipboardText: () async {
        okunan?.add('pano');
        return 'https://futbolcardarena.com/d/B2C3D4E5';
      },
    );

    PendingReferral bekleyen() => PendingReferral((k) async => const ReferralStatus(code: 'X'), isSignedIn: () => false);

    test('Android: ilk açılışta kod saklanır, ikinci açılışta bir daha okunmaz', () async {
      final p = bekleyen();
      final okunan = <String>[];
      await kur(p, TargetPlatform.android, okunan: okunan).checkOnce();
      expect(await p.peek(), 'B2C3D4E5');
      await kur(p, TargetPlatform.android, okunan: okunan).checkOnce();
      expect(okunan, ['play']);
    });

    test('iPhone: pano okunur', () async {
      final p = bekleyen();
      await kur(p, TargetPlatform.iOS).checkOnce();
      expect(await p.peek(), 'B2C3D4E5');
    });

    test('güncellemeyle gelen eski oyuncuda pano hiç okunmaz', () async {
      final p = bekleyen();
      final okunan = <String>[];
      await kur(p, TargetPlatform.iOS, yeni: false, okunan: okunan).checkOnce();
      expect(okunan, isEmpty);
      expect(await p.peek(), isNull);
    });

    test('bağlantıyla gelen kod varsa mağaza kodu üstüne yazmaz', () async {
      final p = bekleyen();
      await p.save('K7M2QX9A');
      await kur(p, TargetPlatform.android).checkOnce();
      expect(await p.peek(), 'K7M2QX9A');
    });

    test('Play Hizmetleri hata verirse sessizce geçer', () async {
      final p = bekleyen();
      await InstallReferral(
        p,
        freshInstall: () async => true,
        platform: () => TargetPlatform.android,
        androidReferrer: () async => throw Exception('play yok'),
      ).checkOnce();
      expect(await p.peek(), isNull);
    });
  });
}
