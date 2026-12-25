import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/di/injection.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/features/energy/match_energy.dart';
import 'package:futbol_card/features/reminders/reminder_dialogs.dart';
import 'package:futbol_card/features/reminders/reminder_gateway.dart';
import 'package:futbol_card/features/reminders/reminder_plan.dart';
import 'package:futbol_card/features/reminders/reminder_service.dart';
import 'package:futbol_card/features/settings/presentation/viewmodel/settings_view_model.dart';
import 'package:futbol_card/ui_v21/screens/inner/v21_settings_screen.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Telefon implements ReminderGateway {
  bool izin = true;
  List<Reminder> kurulu = [];
  @override
  bool get isSupported => true;
  @override
  Future<bool> isAllowed() async => izin;
  @override
  Future<bool> requestPermission() async => izin;
  @override
  Future<void> replaceAll(List<Reminder> reminders) async => kurulu = reminders;
}

class _Oturum implements SessionManager {
  final _dinleyen = <void Function()>[];
  String? kim = 'u1';
  void degistir(String? yeni) {
    kim = yeni;
    for (final f in [..._dinleyen]) {
      f();
    }
  }

  @override
  String? get userId => kim;
  @override
  bool get isSignedIn => kim != null;
  @override
  void addListener(void Function() f) => _dinleyen.add(f);
  @override
  void removeListener(void Function() f) => _dinleyen.remove(f);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Api implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Enerji extends MatchEnergyController {
  _Enerji() : super(MatchEnergyApi(_Api()));
  MatchEnergy? durum;
  @override
  MatchEnergy? get value => durum;
  @override
  Duration? get untilNext => durum == null ? null : const Duration(minutes: 10);
  void yenile(MatchEnergy e) {
    durum = e;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final oglen = DateTime(2027, 1, 4, 12);

  group('plan', () {
    test('sandık vaktinde, günlük sandık akşam, sonra 3. ve 7. gün; ardından susar', () {
      final p = planReminders(ReminderFacts(chestReadyAt: DateTime(2027, 1, 4, 15), dailyFrom: oglen), oglen);
      expect(p.map((r) => r.at), [
        DateTime(2027, 1, 4, 15),
        DateTime(2027, 1, 4, 19),
        DateTime(2027, 1, 7, 19),
        DateTime(2027, 1, 11, 19),
      ]);
      expect(p.first.title, 'Sandığın hazır!');
    });

    test('gece biten sandık sabah 10:00\'da haber verilir', () {
      for (final t in [DateTime(2027, 1, 4, 23), DateTime(2027, 1, 5, 4)]) {
        expect(planReminders(ReminderFacts(chestReadyAt: t), oglen).first.at, DateTime(2027, 1, 5, 10));
      }
    });

    test('geçmişteki sandık ve enerji için bildirim kurulmaz', () {
      final p = planReminders(
        ReminderFacts(chestReadyAt: DateTime(2027, 1, 4, 11), energyFullAt: oglen),
        oglen,
      );
      expect(p.map((r) => r.title), ['Saha seni bekliyor', 'Takımın seni özledi']);
    });

    test('bütün saatlerde: günde en çok iki, arada en az üç saat, sessiz saatte hiç', () {
      for (var cikis = 0; cikis < 24; cikis++) {
        for (var sandik = 1; sandik <= 24; sandik++) {
          for (var enerji = 1; enerji <= 6; enerji++) {
            final now = DateTime(2027, 1, 4, cikis, 20);
            final p = planReminders(
              ReminderFacts(
                chestReadyAt: now.add(Duration(hours: sandik)),
                energyFullAt: now.add(Duration(hours: enerji)),
                dailyFrom: now,
              ),
              now,
            );
            final gunler = <int, int>{};
            for (final (i, r) in p.indexed) {
              expect(r.at.isAfter(now), isTrue);
              expect(r.at.hour, inInclusiveRange(10, 21));
              gunler.update(r.at.day, (n) => n + 1, ifAbsent: () => 1);
              if (i > 0) expect(r.at.difference(p[i - 1].at), greaterThanOrEqualTo(kReminderGap));
            }
            expect(gunler.values.every((n) => n <= kReminderDailyLimit), isTrue);
            // En önemlisi sandıktır, hiç düşmez
            expect(p.any((r) => r.title == 'Sandığın hazır!'), isTrue);
          }
        }
      }
    });
  });

  group('servis', () {
    late _Telefon telefon;
    late _Oturum oturum;
    late _Enerji enerji;
    late ReminderService s;

    Future<void> bekle() => pumpEventQueue();
    Future<void> kur() async {
      s = ReminderService(telefon, oturum, enerji);
      await s.start();
    }

    ChestInventory envanter() => ChestInventory(
      enabled: true,
      energy: RewardEnergy(energy: 0, max: 5, serverTime: DateTime.utc(2027)),
      // Sunucu saati cihazdan farklı olsa da kalan süre doğru sayılır
      serverTime: DateTime.utc(2027, 1, 4, 3),
      slots: [
        Chest(
          id: 'c', chestType: 'gold', status: ChestStatus.unlocking, location: 'slot', sourceType: 'match',
          sourceId: 'm', createdAt: DateTime.utc(2027), unlockReadyAt: DateTime.utc(2027, 1, 4, 7),
        ),
      ],
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      telefon = _Telefon();
      oturum = _Oturum();
      enerji = _Enerji();
      await kur();
    });
    tearDown(() => s.dispose());

    test('varsayılan kapalı: izin verilmeden hiçbir şey kurulmaz', () async {
      expect(s.enabled, isFalse);
      s.didChangeAppLifecycleState(AppLifecycleState.paused);
      await bekle();
      expect(telefon.kurulu, isEmpty);
    });

    test('çıkınca kurulur, dönünce silinir; ağ gelmeden kapansa da sandık haberi kalır', () async {
      await withClock(Clock.fixed(oglen), () async {
        await s.setEnabled(true);
        s.onChests(envanter());
        s.didChangeAppLifecycleState(AppLifecycleState.paused);
        await bekle();
        expect(telefon.kurulu.first.at, DateTime(2027, 1, 4, 16));
        s.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await bekle();
        expect(telefon.kurulu, isEmpty);

        s.dispose();
        await kur();
        expect(s.enabled, isTrue);
        s.didChangeAppLifecycleState(AppLifecycleState.paused);
        await bekle();
        expect(telefon.kurulu.first.title, 'Sandığın hazır!');
      });
    });

    test('enerjinin dolacağı an doğru hesaplanır', () async {
      await withClock(Clock.fixed(oglen), () async {
        await s.setEnabled(true);
        // 10'da 6: ilk enerji 10 dk sonra, kalan üçü 30'ar dk
        enerji.yenile(MatchEnergy(enabled: true, energy: 6, max: 10, serverTime: oglen));
        s.didChangeAppLifecycleState(AppLifecycleState.paused);
        await bekle();
        expect(telefon.kurulu.first.at, DateTime(2027, 1, 4, 13, 40));
      });
    });

    test('bugünkü günlük sandık alındıysa yarın haber verilir', () async {
      await withClock(Clock.fixed(oglen), () async {
        await s.setEnabled(true);
        s.onDaily(DailyStatus(enabled: true, claimedToday: true, nextResetAt: DateTime(2027, 1, 5)));
        s.didChangeAppLifecycleState(AppLifecycleState.paused);
        await bekle();
        expect(telefon.kurulu.first.at, DateTime(2027, 1, 5, 19));
      });
    });

    test('çıkış yapınca hatırlatmalar silinir, bilgi yeni hesaba geçmez', () async {
      await s.setEnabled(true);
      s.onChests(envanter());
      s.didChangeAppLifecycleState(AppLifecycleState.paused);
      await bekle();
      expect(telefon.kurulu, isNotEmpty);
      oturum.degistir(null);
      await bekle();
      expect(telefon.kurulu, isEmpty);
      s.didChangeAppLifecycleState(AppLifecycleState.paused);
      await bekle();
      expect(telefon.kurulu, isEmpty);
      oturum.degistir('u2');
      s.didChangeAppLifecycleState(AppLifecycleState.paused);
      await bekle();
      expect(telefon.kurulu.any((r) => r.title == 'Sandığın hazır!'), isFalse);
    });

    test('telefon izin vermezse açılmaz; izin sonradan kapatılırsa düğme kapanır', () async {
      telefon.izin = false;
      expect(await s.setEnabled(true), isFalse);
      expect(s.enabled, isFalse);
      telefon.izin = true;
      expect(await s.setEnabled(true), isTrue);
      telefon.izin = false;
      s.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await bekle();
      expect(s.enabled, isFalse);
    });

    test('izin geri verilince oyuncunun tercihi durur; izinsiz bildirim kurulmaz', () async {
      await s.setEnabled(true);
      telefon.izin = false;
      s.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await bekle();
      s.didChangeAppLifecycleState(AppLifecycleState.paused);
      await bekle();
      expect(telefon.kurulu, isEmpty);
      expect(s.shouldOffer, isFalse, reason: 'tercihi belli olan oyuncuya yeniden sorulmaz');
      telefon.izin = true;
      s.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await bekle();
      expect(s.enabled, isTrue);
      s.didChangeAppLifecycleState(AppLifecycleState.paused);
      await bekle();
      expect(telefon.kurulu, isNotEmpty);
    });

    /// Oyuncu [gun] boyunca rastgele girip çıkar; gerçekten gösterilen anlar döner
    Future<List<DateTime>> yasa(int gun, int tohum, {bool yenidenBaslat = false}) async {
      final zar = Random(tohum);
      final gosterilen = <DateTime>[];
      var now = DateTime(2027, 1, 4, 9);
      final son = now.add(Duration(days: gun));
      await withClock(Clock(() => now), () async {
        await s.setEnabled(true);
        while (now.isBefore(son)) {
          s
            ..onDaily(const DailyStatus(enabled: true))
            ..onChests(ChestInventory(
              enabled: true,
              energy: RewardEnergy(energy: 0, max: 5, serverTime: now),
              serverTime: now,
              slots: [
                Chest(
                  id: 'c', chestType: 'gold', status: ChestStatus.unlocking, location: 'slot', sourceType: 'match',
                  sourceId: 'm', createdAt: now, unlockReadyAt: now.add(Duration(minutes: 10 + zar.nextInt(240))),
                ),
              ],
            ));
          enerji.yenile(MatchEnergy(enabled: true, energy: 9, max: 10, serverTime: now));
          s.didChangeAppLifecycleState(AppLifecycleState.paused);
          await bekle();
          final cikis = now;
          now = now.add(Duration(minutes: 5 + zar.nextInt(300)));
          gosterilen.addAll([
            for (final r in telefon.kurulu)
              if (r.at.isAfter(cikis) && !r.at.isAfter(now)) r.at,
          ]);
          if (yenidenBaslat) {
            s.dispose();
            await kur();
          } else {
            s.didChangeAppLifecycleState(AppLifecycleState.resumed);
          }
          await bekle();
          now = now.add(Duration(minutes: 1 + zar.nextInt(20)));
        }
      });
      return gosterilen;
    }

    for (final yeniden in [false, true]) {
      test('sık girip çıkan oyuncu (${yeniden ? 'uygulama her seferinde kapanır' : 'arka plan'}): günde en çok iki, arada üç saat', () async {
        // Hata: her açılışta sınır baştan başlıyordu
        for (var tohum = 0; tohum < 10; tohum++) {
          final anlar = await yasa(10, tohum, yenidenBaslat: yeniden);
          expect(anlar, isNotEmpty);
          final gunler = <int, int>{};
          for (final (i, t) in anlar.indexed) {
            gunler.update(t.day, (n) => n + 1, ifAbsent: () => 1);
            expect(t.hour, inInclusiveRange(10, 21));
            if (i > 0) expect(t.difference(anlar[i - 1]), greaterThanOrEqualTo(kReminderGap));
          }
          expect(gunler.values.every((n) => n <= kReminderDailyLimit), isTrue, reason: '$gunler');
        }
      });
    }

    test('iptal edilen bildirim sınırdan düşmez, gösterilen düşer', () async {
      var now = oglen;
      await withClock(Clock(() => now), () async {
        await s.setEnabled(true);
        s.onChests(envanter()); // 16:00
        s.didChangeAppLifecycleState(AppLifecycleState.paused);
        now = DateTime(2027, 1, 4, 15);
        s.didChangeAppLifecycleState(AppLifecycleState.resumed);
        s.didChangeAppLifecycleState(AppLifecycleState.paused);
        await bekle();
        expect(telefon.kurulu.first.at, DateTime(2027, 1, 4, 16), reason: 'iptal edilen yeniden kurulur');
        now = DateTime(2027, 1, 4, 16, 5);
        s
          ..didChangeAppLifecycleState(AppLifecycleState.resumed)
          ..onDaily(const DailyStatus(enabled: true));
        enerji.yenile(MatchEnergy(enabled: true, energy: 9, max: 10, serverTime: now));
        s.didChangeAppLifecycleState(AppLifecycleState.paused);
        await bekle();
        // Enerji 16:15'te dolar ama 16:00 bildiriminden üç saat geçmedi
        expect(telefon.kurulu.first.at, DateTime(2027, 1, 4, 19));
      });
    });

    test('hesapların tercihi ve geçmişi ayrıdır', () async {
      var now = oglen;
      await withClock(Clock(() => now), () async {
        await s.setEnabled(true);
        s.onChests(envanter());
        s.didChangeAppLifecycleState(AppLifecycleState.paused);
        await bekle();
        now = DateTime(2027, 1, 4, 16, 30);
        oturum.degistir('u2');
        await bekle();
        expect(s.enabled, isFalse, reason: 'öteki oyuncu izin vermedi');
        await s.setEnabled(true);
        enerji.yenile(MatchEnergy(enabled: true, energy: 9, max: 10, serverTime: now));
        s.didChangeAppLifecycleState(AppLifecycleState.paused);
        await bekle();
        expect(telefon.kurulu.first.at, DateTime(2027, 1, 4, 16, 40));
        oturum.degistir('u1');
        await bekle();
        expect(s.enabled, isTrue);
        s.didChangeAppLifecycleState(AppLifecycleState.paused);
        await bekle();
        expect(telefon.kurulu.any((r) => r.at.isBefore(DateTime(2027, 1, 4, 19))), isFalse, reason: 'kendi 16:00 bildirimi sayılır');
      });
    });

    test('eski sürümün tercihi korunur', () async {
      s.dispose();
      SharedPreferences.setMockInitialValues({'hatirlatma_acik': true});
      await kur();
      expect(s.enabled, isTrue);
    });

    test('soru en çok iki kez, yedi gün arayla sorulur', () async {
      await withClock(Clock.fixed(oglen), () async {
        expect(s.shouldOffer, isTrue);
        await s.markOffered();
        expect(s.shouldOffer, isFalse);
      });
      await withClock(Clock.fixed(oglen.add(const Duration(days: 8))), () async {
        expect(s.shouldOffer, isTrue);
        await s.markOffered();
      });
      withClock(Clock.fixed(oglen.add(const Duration(days: 60))), () => expect(s.shouldOffer, isFalse));
    });

    group('ekran', () {
      setUp(() => getIt
        ..registerSingleton<ReminderService>(s)
        ..registerSingleton<SettingsViewModel>(SettingsViewModel()));
      tearDown(() => getIt
        ..unregister<ReminderService>()
        ..unregister<SettingsViewModel>());

      Future<void> soruAc(WidgetTester t) async {
        await t.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (c) => TextButton(onPressed: () => offerReminders(c), child: const Text('sandığı aç')),
            ),
          ),
        );
        await t.tap(find.text('sandığı aç'));
        await t.pumpAndSettle();
      }

      testWidgets('EVET izni ister ve açar', (t) async {
        await soruAc(t);
        await t.tap(find.text('EVET, HABER VER'));
        await t.pumpAndSettle();
        expect(s.enabled, isTrue);
      });

      testWidgets('ŞİMDİ DEĞİL kapalı bırakır, hemen yeniden sorulmaz', (t) async {
        await soruAc(t);
        await t.tap(find.text('ŞİMDİ DEĞİL'));
        await t.pumpAndSettle();
        expect(s.enabled, isFalse);
        await t.tap(find.text('sandığı aç'));
        await t.pumpAndSettle();
        expect(find.text('HABER VERELİM Mİ?'), findsNothing);
      });

      testWidgets('Ayarlar düğmesi açar, kapatır; telefon engelliyse söyler', (t) async {
        t.view
          ..physicalSize = const Size(390, 1600)
          ..devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(const MaterialApp(home: V21SettingsScreen()));
        await t.pump(const Duration(milliseconds: 500));
        final dugme = find.byWidgetPredicate((w) => w is V21Toggle && w.semanticsLabel == 'Hatırlatmalar');
        await t.tap(dugme);
        await t.pump(const Duration(milliseconds: 500));
        expect(s.enabled, isTrue);
        await t.tap(dugme);
        await t.pump(const Duration(milliseconds: 500));
        expect(s.enabled, isFalse);
        telefon.izin = false;
        await t.tap(dugme);
        await t.pump(const Duration(milliseconds: 500));
        await t.pump(const Duration(milliseconds: 500));
        expect(find.text('BİLDİRİM İZNİ KAPALI'), findsOneWidget);
        expect(s.enabled, isFalse);
      });
    });
  });
}
