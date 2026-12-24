import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/l10n/app_language.dart';
import 'package:futbol_card/core/router/app_routes.dart';
import 'package:futbol_card/features/clubs/club_api.dart';
import 'package:futbol_card/ui_v21/screens/clubs/v21_club_entry.dart';
import 'package:futbol_card/ui_v21/screens/clubs/v21_club_screen.dart';
import 'package:futbol_card/ui_v21/ui_v21.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'v21_test_support.dart';

/// Sunucunun gerçek cevabının biçimi (104_clubs.sql)
Map<String, dynamic> _durum({Map<String, dynamic>? kulup, List<String> odul = const [], bool davet = false}) => {
  'open': true,
  'server_time': '2027-01-13T12:00:00+03:00',
  'rules': {'max_members': 20, 'matches_per_member': 5, 'min_players': 3, 'min_mine': 3, 'coins': 200, 'invite_days': 7, 'max_invites': 20, 'cheers_per_day': 5},
  'rewards': odul,
  'invites': [
    if (davet) {'id': 'd1', 'name': ['red', 'wolves'], 'from': 'cok_uzun_kullanici_1', 'size': 4, 'expires_at': '2027-01-19T12:00:00+03:00'},
  ],
  'club': kulup,
};

Map<String, dynamic> _kulup({bool kaptan = true, bool ulasti = false, bool alindi = false, int benim = 1, int hak = 5, int uye = 3}) => {
  'id': 'k1', 'name': ['northern', 'knights'], 'captain': kaptan, 'ends_at': '2027-01-18T00:00:00+03:00',
  'done': ulasti ? 15 : 7, 'target': 15, 'reached': ulasti, 'mine': benim, 'claimed': alindi,
  'members': [
    {'id': 'u0', 'username': 'ben', 'me': true, 'captain': kaptan, 'matches': benim},
    for (var i = 1; i < uye; i++) {'id': 'u$i', 'username': 'cok_uzun_kullanici_$i', 'me': false, 'captain': !kaptan && i == 1, 'matches': 3},
  ],
  'friends': [
    {'id': 'f1', 'username': 'cok_uzun_arkadas_adi', 'invited': false},
    {'id': 'f2', 'username': 'bekleyen', 'invited': true},
  ],
  'cheers': [
    {'id': 2, 'username': 'cok_uzun_kullanici_1', 'kind': 'we_did_it', 'at': '2027-01-13T11:30:00+03:00', 'me': false},
    {'id': 1, 'username': 'ben', 'kind': 'yeni_sunucu_turu', 'at': '2027-01-13T11:00:00+03:00', 'me': true},
  ],
  'cheers_left': hak,
};

class _Api implements ClubApi {
  Map<String, dynamic> durum = _durum();
  AppException? durumHatasi;
  AppException? hata;
  final cagri = <String>[];

  Future<ClubState> _yap(String ad) async {
    cagri.add(ad);
    if (hata != null) throw hata!;
    return ClubState.fromJson(durum);
  }

  @override
  Future<ClubState> state() async => durumHatasi != null ? throw durumHatasi! : ClubState.fromJson(durum);
  @override
  Future<ClubState> create(String first, String second) => _yap('kur $first $second');
  @override
  Future<ClubState> invite(String userId) => _yap('davet $userId');
  @override
  Future<ClubState> respond(String inviteId, {required bool accept}) => _yap('yanit $inviteId $accept');
  @override
  Future<ClubState> remove(String userId) => _yap('cikar $userId');
  @override
  Future<ClubState> transfer(String userId) => _yap('devret $userId');
  @override
  Future<ClubState> leave() => _yap('ayril');
  @override
  Future<ClubState> cheer(String kind) => _yap('tebrik $kind');
  @override
  Future<ClubState> claim() => _yap('odul');
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late _Api api;
  setUpAll(loadV21Fonts);
  setUp(() => api = _Api());
  tearDown(() => AppLanguageController.instance.value = AppLanguage.tr);

  Future<void> ac(WidgetTester t, {Size boyut = const Size(360, 640), double yazi = 1, bool giris = false}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = boyut;
    addTearDown(t.view.reset);
    final r = GoRouter(initialLocation: giris ? AppRoutes.social : AppRoutes.club, routes: [
      GoRoute(path: AppRoutes.club, builder: (_, _) => V21ClubScreen(debugApi: api)),
      GoRoute(path: AppRoutes.social, builder: (_, _) => Scaffold(body: Column(children: [V21ClubEntry(scale: 1, debugApi: api)]))),
    ]);
    await t.pumpWidget(MaterialApp.router(
      key: UniqueKey(),
      routerConfig: r,
      builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(yazi), disableAnimations: true), child: w!),
    ));
    await t.pumpAndSettle();
  }

  Future<Finder> bul(WidgetTester t, String anahtar) async {
    final hedef = find.byKey(Key(anahtar));
    await t.scrollUntilVisible(hedef, 250, scrollable: find.byType(Scrollable).last);
    await t.ensureVisible(hedef);
    await t.pumpAndSettle();
    return hedef;
  }

  Future<void> bas(WidgetTester t, String anahtar) async {
    await t.tap(await bul(t, anahtar));
    await t.pumpAndSettle();
  }

  testWidgets('kulüpsüz: hazır kelimelerle ad seçilir, kulüp kurulur', (t) async {
    await ac(t);
    expect(find.text('Mavi Şahinler'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await bas(t, 'ad-red');
    await bas(t, 'ad-dragons');
    api.durum = _durum(kulup: _kulup(uye: 1));
    await bas(t, 'kulup-kur');
    expect(api.cagri, ['kur red dragons']);
    await t.drag(find.byType(Scrollable).last, const Offset(0, 3000));
    await t.pumpAndSettle();
    expect(find.text('Kuzeyli Şövalyeler'), findsOneWidget);
  });

  testWidgets('davet: kabul ve ret; geçersiz davette neden yazar, liste yenilenir', (t) async {
    api.durum = _durum(davet: true);
    await ac(t);
    expect(find.text('Kızıl Kurtlar'), findsOneWidget);
    await bas(t, 'ret-d1');
    api
      ..hata = const AppException(type: AppErrorType.unknown, message: 'Bu davet artık geçerli değil.', technicalDetail: 'club_invite_gone')
      ..durum = _durum();
    await bas(t, 'kabul-d1');
    expect(api.cagri, ['yanit d1 false', 'yanit d1 true']);
    expect(find.text('Bu davet artık geçerli değil.'), findsOneWidget);
    expect(find.byKey(const Key('kabul-d1')), findsNothing);
  });

  testWidgets('hedef ve pay metni: eksik, tamam, ulaşıldı, alındı', (t) async {
    for (final (k, odul, metin) in [
      (_kulup(), const <String>[], 'Ödül için 2 maçın daha sayılmalı.'),
      (_kulup(benim: 4), const <String>[], 'Payın tamam (4 maç). Hedef dolunca 200 altın alırsın.'),
      (_kulup(benim: 4, ulasti: true), const ['2027-01-11'], 'Ödülün hazır.'),
      (_kulup(benim: 4, ulasti: true, alindi: true), const <String>[], 'Bu haftanın ödülünü aldın.'),
    ]) {
      api.durum = _durum(kulup: k, odul: odul);
      await ac(t);
      expect(find.byKey(const Key('kulup-odul')), odul.isEmpty ? findsNothing : findsOneWidget);
      await bul(t, 'kulup-pay');
      expect(find.text(metin), findsOneWidget);
    }
  });

  testWidgets('ödül: alınır, eklenen altın yazar', (t) async {
    api.durum = _durum(kulup: _kulup(benim: 4, ulasti: true), odul: ['2027-01-04', '2027-01-11']);
    await ac(t);
    expect(find.text('400 ALTIN ÖDÜLÜNÜ AL'), findsOneWidget);
    api.durum = _durum(kulup: _kulup(benim: 4, ulasti: true, alindi: true))..addAll({'coins_added': 400, 'coins_after': 900});
    await bas(t, 'kulup-odul');
    expect(api.cagri, ['odul']);
    expect(find.text('400 altın hesabına eklendi.'), findsOneWidget);
    expect(find.byKey(const Key('kulup-odul')), findsNothing);
  });

  testWidgets('kaptan: devir, çıkarma ve ayrılma onay ister; üye bu düğmeleri görmez', (t) async {
    api.durum = _durum(kulup: _kulup());
    await ac(t);
    await bas(t, 'devret-u1');
    await t.tap(find.text('VAZGEÇ'));
    await t.pumpAndSettle();
    expect(api.cagri, isEmpty);
    await bas(t, 'devret-u1');
    await t.tap(find.text('DEVRET'));
    await t.pumpAndSettle();
    await bas(t, 'cikar-u2');
    await t.tap(find.text('ÇIKAR'));
    await t.pumpAndSettle();
    await bas(t, 'kulup-ayril');
    await t.tap(find.text('AYRIL'));
    await t.pumpAndSettle();
    expect(api.cagri, ['devret u1', 'cikar u2', 'ayril']);

    api.durum = _durum(kulup: _kulup(kaptan: false));
    await ac(t);
    await bul(t, 'kulup-ayril');
    expect(find.byKey(const Key('devret-u1'), skipOffstage: false), findsNothing);
    expect(find.byKey(const Key('cikar-u2'), skipOffstage: false), findsNothing);
  });

  testWidgets('arkadaş daveti ve hazır tebrikler; hak bitince düğmeler kapalı', (t) async {
    api.durum = _durum(kulup: _kulup());
    await ac(t);
    await bas(t, 'davet-f1');
    expect(find.byKey(const Key('davet-f2')), findsNothing);
    await bas(t, 'tebrik-thanks');
    expect(api.cagri, ['davet f1', 'tebrik thanks']);
    api.durum = _durum(kulup: _kulup(hak: 0));
    await ac(t);
    await bas(t, 'tebrik-thanks');
    expect(api.cagri.length, 2);
    expect(find.text('Bugünkü tebrik hakkın bitti.'), findsOneWidget);
  });

  testWidgets('kapalı, bağlantı yok ve eldeki durumun korunması', (t) async {
    api.durum = {'open': false};
    await ac(t);
    expect(find.text('KULÜPLER KAPALI'), findsOneWidget);
    api.durumHatasi = const AppException(type: AppErrorType.network, message: 'İnternet bağlantısı yok.');
    await ac(t);
    expect(find.text('İnternet bağlantısı yok.'), findsOneWidget);
    api
      ..durumHatasi = null
      ..durum = _durum(kulup: _kulup());
    await ac(t);
    api
      ..durumHatasi = const AppException(type: AppErrorType.network, message: 'İnternet bağlantısı yok.')
      ..hata = const AppException(type: AppErrorType.network, message: 'İnternet bağlantısı yok.');
    await bas(t, 'davet-f1');
    // Mesaj, düğmenin olduğu yerde (kaydırmadan) görünür
    expect(find.text('İnternet bağlantısı yok.').hitTestable(), findsOneWidget);
    await t.drag(find.byType(Scrollable).last, const Offset(0, 3000));
    await t.pumpAndSettle();
    expect(find.text('Kuzeyli Şövalyeler'), findsOneWidget);
  });

  testWidgets('giriş düğmesi: kapalıyken ve bağlantı yokken yok; duruma göre metin; ekrana gider', (t) async {
    api.durum = {'open': false};
    await ac(t, giris: true);
    expect(find.byKey(const Key('kulup-giris')), findsNothing);
    api.durumHatasi = const AppException(type: AppErrorType.network, message: 'yok');
    await ac(t, giris: true);
    expect(find.byKey(const Key('kulup-giris')), findsNothing);
    api.durumHatasi = null;
    for (final (d, metin) in [
      (_durum(), 'KULÜP KUR'),
      (_durum(davet: true), 'KULÜP DAVETİN VAR (1)'),
      (_durum(kulup: _kulup()), 'KULÜBÜM: KUZEYLİ ŞÖVALYELER'),
      (_durum(odul: ['2027-01-11']), 'KULÜP ÖDÜLÜN HAZIR'),
    ]) {
      api.durum = d;
      await ac(t, giris: true);
      expect(find.text(metin), findsOneWidget);
    }
    await t.tap(find.byKey(const Key('kulup-giris')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('kulup-odul')), findsOneWidget);
  });

  for (final boyut in kV21AllSizes) {
    testWidgets('taşma yok, düğmeler yeterince büyük: $boyut', (t) async {
      for (final (dil, durum) in [
        (AppLanguage.tr, _durum(davet: true, odul: ['2027-01-11'])),
        (AppLanguage.en, _durum(kulup: _kulup(ulasti: true, benim: 12), odul: ['2027-01-11'])),
        (AppLanguage.tr, _durum(kulup: _kulup(uye: 6))),
      ]) {
        AppLanguageController.instance.value = dil;
        api.durum = durum;
        await ac(t, boyut: boyut, yazi: 1.2);
        final son = await bul(t, durum['club'] == null ? 'kulup-kur' : 'kulup-ayril');
        expect(son.hitTestable(), findsOneWidget);
        // Yatay telefonda bütün uygulama 0,78 ölçekle çizilir
        if (boyut.width >= 360 && boyut.height >= 500) {
          for (final b in find.byType(V21GameButton).evaluate()) {
            expect(b.size!.height, greaterThanOrEqualTo(40));
          }
        }
        expect(t.takeException(), isNull);
        await ac(t, boyut: boyut, yazi: 1.2, giris: true);
        expect(t.takeException(), isNull);
      }
    });
  }
}
