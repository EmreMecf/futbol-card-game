// İzole API + Chrome. Yalnızca test hesapları. Başlangıç ve ikinci maç akışı.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/l10n/app_language.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:futbol_card/core/router/app_routes.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/features/onboarding/academy_progress.dart';
import 'package:futbol_card/main.dart' as app;
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:futbol_card/ui_v21/web/web_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final adimlar = <String>[];

  String rota(WidgetTester t) => GoRouter.of(t.element(find.byType(Navigator).first)).state.uri.path;

  /// Gerçek ağ isteği beklenir: koşul sağlanana kadar kare kare ilerler
  Future<void> bekleKosul(WidgetTester t, bool Function() kosul, String ne, {int saniye = 30}) async {
    final son = DateTime.now().add(Duration(seconds: saniye));
    while (DateTime.now().isBefore(son)) {
      await t.pump(const Duration(milliseconds: 200));
      if (kosul()) {
        adimlar.add('TAMAM: $ne');
        return;
      }
    }
    fail('BEKLENEN GELMEDİ: $ne / Adımlar: ${adimlar.join(' → ')}');
  }

  Future<void> bekle(WidgetTester t, Finder f, String ne, {int saniye = 30}) =>
      bekleKosul(t, () => f.evaluate().isNotEmpty, ne, saniye: saniye);

  /// Gerçek kullanıcı gibi basar: hedefin üstünde başka bir şey varsa
  /// (ör. alttan çıkan bildirim) kalkmasını bekler, sonra dokunur.
  Future<void> bas(WidgetTester t, Finder f, String ne) async {
    await t.ensureVisible(f.last);
    await bekle(t, f.hitTestable(), 'basılabilir: $ne', saniye: 10);
    await t.tap(f.hitTestable().last);
    await t.pump(const Duration(milliseconds: 300));
  }

  Future<void> yaz(WidgetTester t, String etiket, String metin) async {
    final alan = find.byWidgetPredicate((w) => w is TextField && w.decoration?.labelText == etiket);
    await t.enterText(alan.first, metin);
    await t.pump(const Duration(milliseconds: 100));
  }

  final elKarti = find
      .byWidgetPredicate((w) => (w is V21PlayerCard && w.onTap != null) || (w is WCard && w.onTap != null))
      .hitTestable();

  /// Basılabilir oyun düğmesi (telefon: V21GameButton, geniş web: WButton)
  Finder dugme(String etiket) => find
      .byWidgetPredicate(
        (w) =>
            (w is V21GameButton && w.label == etiket && w.status == V21ButtonStatus.normal) ||
            (w is WButton && w.label == etiket && w.onTap != null && !w.busy),
      )
      .hitTestable();

  /// Maçı bitene kadar oynar: sıra bizdeyse elden basılabilir ilk kartı
  /// seçer ve OYNA! der; bot hamlesini sunucu yapar. Hamle sayısını döner.
  Future<int> macOyna(WidgetTester t) async {
    final son = DateTime.now().add(const Duration(minutes: 8));
    var hamle = 0;
    while (DateTime.now().isBefore(son)) {
      await t.pump(const Duration(milliseconds: 250));
      if (find.text('ANA MENÜ').evaluate().isNotEmpty) return hamle;
      if (dugme('PAS GEÇ · TURU KAYBET').evaluate().isNotEmpty) {
        await t.tap(dugme('PAS GEÇ · TURU KAYBET').first);
        hamle++;
        continue;
      }
      if (find.text('OYNA!').evaluate().isEmpty) continue; // sıra rakipte / sahne oynuyor
      if (dugme('OYNA!').evaluate().isEmpty) {
        if (elKarti.evaluate().isNotEmpty) await t.tap(elKarti.first);
        continue;
      }
      await t.tap(dugme('OYNA!').first);
      hamle++;
    }
    fail('MAÇ 8 DAKİKADA BİTMEDİ ($hamle hamle)\nAdımlar: ${adimlar.join(' → ')}\nEkran: ${ekran()}');
  }

  testWidgets('arena | atla, rakip ara, antrenman, tekrar oyna', (t) async {
    final base = Uri.parse(const String.fromEnvironment('API_BASE_URL'));
    expect(base.host, '127.0.0.1');
    // Her çalıştırmada yeni hesap (aynı veritabanında tekrar çalıştırılabilsin)
    final no = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    final kullanici = 'e2e_$no';
    final eposta = 'e2e_$no@test.local';
    const sifre = 'UcTanUca-2026!';

    // Senaryo Türkçe metinleri arar. İlk açılışta dil CİHAZDAN gelir (CI'daki
    // Chrome İngilizce: "LOG IN" açılıyordu); dili açıkça Türkçe seçiyoruz.
    await (await SharedPreferences.getInstance()).setString(AppLanguageController.prefsKey, 'tr');

    unawaited(app.main());
    await bekle(t, find.text('GİRİŞ YAP'), 'giriş ekranı açıldı');

    // 1) KAYIT
    await bas(t, find.text('KAYDOL'), 'KAYDOL');
    await bekle(t, find.text('HESAP OLUŞTUR'), 'kayıt ekranı');
    await yaz(t, 'Kullanıcı adı', kullanici);
    await yaz(t, 'E-posta', eposta);
    await yaz(t, 'Şifre', sifre);
    await bas(t, find.text('HESAP OLUŞTUR'), 'HESAP OLUŞTUR');

    await bekle(t, find.text('BAŞLAYALIM'), 'Akademi', saniye: 45);
    await bas(t, find.text('ATLA'), 'atla');
    await bekle(t, find.text('EĞİTİMİ ATLA?'), 'onay soruldu');
    await bas(t, find.text('VAZGEÇ'), 'vazgeç');
    await bekle(t, find.text('BAŞLAYALIM'), 'akademiye dönüş');
    await bas(t, find.text('ATLA'), 'atla');
    await bekle(t, find.text('EĞİTİMİ ATLA?'), 'onay soruldu');
    await bas(t, find.text('ATLA'), 'atlamayı onayla');
    await bekle(t, find.text('MAÇA BAŞLA'), 'ana sayfa', saniye: 45);
    final step = await AcademyProgress.read(getIt<SessionManager>().userId);
    adimlar.add('SKIP_STEP=$step');
    await bas(t, find.text('MAÇA BAŞLA'), 'maç hazırlığı');
    await bekle(t, find.text('BOTLA ANTRENMAN'), 'beklemeden antrenman var');
    await bas(t, find.text('RAKİP BUL'), 'rakip ara');
    await bekle(t, find.text('ARAMAYI İPTAL ET'), 'arama başladı');
    final clock = Stopwatch()..start();
    final early = find.text('BOTLA ANTRENMAN').evaluate().isNotEmpty;
    adimlar.add('EARLY_TRAIN=$early');
    await bekleKosul(t, () => find.text('BOTLA ANTRENMAN').evaluate().isNotEmpty ||
        rota(t).startsWith('${AppRoutes.match}/'), 'arama sonucu', saniye: 75);
    final elapsed = clock.elapsedMilliseconds;
    adimlar.add('SEARCH_MS=$elapsed');
    if (!rota(t).startsWith('${AppRoutes.match}/')) {
      await bas(t, find.text('BOTLA ANTRENMAN'), 'aramadan bota geç');
    }
    await bekleKosul(t, () => rota(t).startsWith('${AppRoutes.match}/'), 'ilk maç', saniye: 45);
    final first = rota(t);
    final moves = await macOyna(t);
    expect(moves, greaterThan(0));
    await bekle(t, find.text('ANA MENÜ'), 'ilk sonuç');
    final training = find.text('ANTRENMAN · ÖDÜL VE PUAN YOK').evaluate().isNotEmpty;
    adimlar.add('TRAINING=$training MOVES=$moves');
    final next = find.text('YENİ MAÇ').evaluate().isNotEmpty;
    adimlar.add('DIRECT_NEW_MATCH=$next');
    final second = Stopwatch()..start();
    if (next) {
      await bas(t, find.text('YENİ MAÇ'), 'sonuçtan yeni maç');
    } else {
      await bas(t, find.text('ANA MENÜ'), 'ana menü');
      await bekle(t, find.text('MAÇA BAŞLA'), 'ikinci maç için ana sayfa');
      await bas(t, find.text('MAÇA BAŞLA'), 'yeniden başla');
    }
    bool started() => rota(t).startsWith('${AppRoutes.match}/') && rota(t) != first;
    await bekleKosul(t, () => started() || find.text('BOTLA ANTRENMAN').evaluate().isNotEmpty ||
        find.text('ARAMAYI İPTAL ET').evaluate().isNotEmpty, 'ikinci maça geçiş', saniye: 45);
    if (!started()) {
      await bekle(t, find.text('BOTLA ANTRENMAN'), 'ikinci antrenman seçeneği', saniye: 65);
      await bas(t, find.text('BOTLA ANTRENMAN'), 'ikinci antrenman');
    }
    await bekleKosul(t, started, 'ikinci maç açıldı', saniye: 45);
    adimlar.add('SECOND_START_MS=${second.elapsedMilliseconds}');
    final moves2 = await macOyna(t);
    expect(moves2, greaterThan(0));
    adimlar.add('SECOND_MOVES=$moves2');
    await bas(t, find.text('ANA MENÜ'), 'sonuçtan dön');
    await bekle(t, find.text('MAÇA BAŞLA'), 'iki maç sonrası ana sayfa');
    binding.reportData = {'adimlar': adimlar};
  }, timeout: const Timeout(Duration(minutes: 14)));
}
