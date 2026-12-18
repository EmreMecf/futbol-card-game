import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/features/referral/referral.dart';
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
}
