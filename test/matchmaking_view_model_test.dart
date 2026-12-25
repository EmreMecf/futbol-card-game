import 'dart:async';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/error/app_exception.dart';
import 'package:futbol_card/core/network/websocket_service.dart';
import 'package:futbol_card/core/storage/token_storage.dart';
import 'package:futbol_card/core/utils/result.dart';
import 'package:futbol_card/features/matchmaking/domain/repositories/matchmaking_repository.dart';
import 'package:futbol_card/features/matchmaking/presentation/viewmodel/matchmaking_view_model.dart';
import 'package:shared_models/shared_models.dart';

/// FAZ 7 — Eşleştirme akışı (kalite kontrolde %0 kapsamla bulundu).
///
/// Eşleşme İKİ kanaldan gelebiliyor (WebSocket + 4 sn'lik yoklama).
/// En önemli güvence: aynı maç iki kanaldan da bildirilse bile oyuncu
/// maça BİR KEZ girer ve kuyrukta kalmaz.
void main() {
  setUpAll(() => dotenv.loadFromString(envString: 'ENABLE_LOGGING=false'));

  late _Repo repo;
  late _Soket soket;
  late SessionManager oturum;
  late MatchmakingViewModel vm;

  InventoryCard kart(String id, CardTier t, int g) => InventoryCard(
        userCardId: id,
        cardId: 'c$id',
        fullName: 'Oyuncu $id',
        position: CardPosition.defender,
        tier: t,
        power: g,
      );

  setUp(() async {
    // Test verisi: 3 kartlık kadro
    repoKartlari = [
      kart('1', CardTier.gold, 85),
      kart('2', CardTier.gold, 80),
      kart('3', CardTier.legend, 70),
    ];
    repo = _Repo();
    soket = _Soket();
    oturum = SessionManager(_Depo());
    await oturum.updateUser(
        const UserModel(id: 'u', username: 'Ben', protectionSlots: 2));
    vm = MatchmakingViewModel(repo, soket, oturum);
  });

  tearDown(() async {
    vm.dispose();
    await soket.kapat();
  });

  group('Hazırlık', () {
    test('yarım kalmış maç varsa doğrudan oraya gidilir', () async {
      repo.aktifMac = 'eski-mac';
      await vm.initialize();

      expect(vm.stage, MatchmakingStage.found);
      expect(vm.foundMatchId, 'eski-mac');
      expect(repo.desteIstegi, 0, reason: 'Kadro yüklemeye gerek yok');
    });

    test('aktif kadro seçilir, doğrulanır ve aranabilir olur', () async {
      await vm.initialize();

      expect(vm.selectedDeck?.id, 'd2', reason: 'isActive olan seçilmeli');
      expect(vm.deckCards, hasLength(3));
      expect(vm.canSearch, isTrue);
    });

    test('geçersiz kadroyla arama yapılamaz', () async {
      repo.gecerli = false;
      await vm.initialize();
      expect(vm.canSearch, isFalse);
    });

    test('koruma hakkı sınırı aşılamaz', () async {
      await vm.initialize();
      vm.toggleProtection('1');
      vm.toggleProtection('2');
      vm.toggleProtection('3'); // hak 2
      expect(vm.protectedCardIds, {'1', '2'});

      vm.toggleProtection('1'); // geri al
      expect(vm.protectedCardIds, {'2'});
    });

    test('otomatik koruma en değerli kartları seçer', () async {
      await vm.initialize();
      vm.autoProtectBest();
      // 3: Legend, 1: Altın 85 > 2: Altın 80
      expect(vm.protectedCardIds, {'3', '1'});
    });
  });

  group('Arama', () {
    test('sunucu hemen eşleştirirse maça geçilir', () async {
      repo.bulSonucu = const MatchFindResult(
          status: MatchmakingStatus.matched, matchId: 'm1');
      await vm.initialize();
      await vm.startSearch();

      expect(vm.stage, MatchmakingStage.found);
      expect(vm.foundMatchId, 'm1');
    });

    test('037 (R2): kart kaybı kapalıysa koruma gönderilmez, başlangıçta açık sayılır', () async {
      expect(vm.cardLossEnabled, isTrue, reason: 'sorgu yoksa bugünkü davranış');
      final yeni = MatchmakingViewModel(repo, soket, oturum, cardLossEnabled: () async => false);
      await yeni.initialize();
      expect(yeni.cardLossEnabled, isFalse);
      yeni.toggleProtection('3');
      await yeni.startSearch();
      expect(repo.gonderilenKoruma, isEmpty, reason: 'yeni kurallarda koruma anlamsız');
      yeni.dispose();
    });

    test('041: antrenman anahtarı yoksa kapalı, düğme çalışmaz', () async {
      await vm.initialize();
      expect(vm.trainingEnabled, isFalse);
      await vm.startTraining();
      expect(repo.antrenmanCagrisi, 0);
      expect(vm.foundMatchId, isNull);
    });

    test('041: antrenman açıkken bota karşı maç hemen kurulur (kuyruk yok)', () async {
      final yeni = MatchmakingViewModel(repo, soket, oturum, trainingOffer: () async => (true, const Duration(seconds: 20)));
      await yeni.initialize();
      expect(yeni.trainingEnabled, isTrue);
      await yeni.startTraining();
      expect(repo.antrenmanCagrisi, 1);
      expect(yeni.foundMatchId, 'antrenman-1');
      expect(yeni.stage, MatchmakingStage.found);
      yeni.dispose();
    });

    test('042: öğretici durumu yoksa kart yok, başlatılamaz', () async {
      await vm.initialize();
      expect(vm.tutorial, isNull);
      await vm.startTutorial();
      expect(repo.ogreticiCagrisi, 0);
    });

    test('042: öğretici sunulduğunda sıradaki adım hemen başlar', () async {
      final yeni = MatchmakingViewModel(repo, soket, oturum,
          tutorialStatus: () async => const TutorialStatus(enabled: true, step: 1, nextStep: 2));
      await yeni.initialize();
      expect(yeni.tutorial?.shouldOffer, isTrue);
      await yeni.startTutorial();
      expect(repo.ogreticiCagrisi, 1);
      expect(yeni.foundMatchId, 'ogretici-1');
      yeni.dispose();
    });

    test('042: tamamlanmış öğretici bir daha başlamaz', () async {
      final yeni = MatchmakingViewModel(repo, soket, oturum,
          tutorialStatus: () async => const TutorialStatus(enabled: true, step: 3, completed: true));
      await yeni.initialize();
      expect(yeni.tutorial?.shouldOffer, isFalse);
      await yeni.startTutorial();
      expect(repo.ogreticiCagrisi, 0);
      yeni.dispose();
    });

    test('korunan kartlar sunucuya gönderilir', () async {
      await vm.initialize();
      vm.toggleProtection('3');
      await vm.startSearch();
      expect(repo.gonderilenKoruma, ['3']);
    });

    test('sunucu hata verirse hazırlığa dönülür', () async {
      repo.bulHatasi = 'Kadro gecersiz.';
      await vm.initialize();
      await vm.startSearch();

      expect(vm.stage, MatchmakingStage.preparing);
      expect(vm.errorMessage, 'Kadro gecersiz.');
    });

    test('WebSocket bildirimiyle maç bulunur', () async {
      await vm.initialize();
      await vm.startSearch();
      expect(vm.stage, MatchmakingStage.searching);

      soket.yayinla(const RealtimeEvent(
          type: RealtimeEventType.queueUpdated, matchId: 'm-ws'));
      await Future<void>.delayed(Duration.zero);

      expect(vm.stage, MatchmakingStage.found);
      expect(vm.foundMatchId, 'm-ws');
    });

    test('iki kanaldan aynı anda gelse bile maça BİR KEZ girilir', () async {
      await vm.initialize();
      await vm.startSearch();

      var bildirim = 0;
      vm.addListener(() {
        if (vm.stage == MatchmakingStage.found) bildirim++;
      });

      soket.yayinla(const RealtimeEvent(
          type: RealtimeEventType.queueUpdated, matchId: 'm-ilk'));
      soket.yayinla(const RealtimeEvent(
          type: RealtimeEventType.queueUpdated, matchId: 'm-ikinci'));
      await Future<void>.delayed(Duration.zero);

      expect(vm.foundMatchId, 'm-ilk', reason: 'İlk gelen geçerli');
      expect(bildirim, 1);
    });

    // testWidgets: zamanlayıcılar Flutter'ın SAHTE saatinde çalışır,
    // 4 saniyelik yoklamayı gerçekten beklemeden ilerletebiliyoruz.
    // (Ayrı bir fake_async bağımlılığı eklememek için.)
    testWidgets('WebSocket koparsa yoklama maçı yakalar', (t) async {
      await vm.initialize();
      await vm.startSearch();
      expect(vm.stage, MatchmakingStage.searching);

      // Bildirim hiç gelmiyor; sunucu sonraki yoklamada eşleştiriyor
      repo.bulSonucu = const MatchFindResult(
          status: MatchmakingStatus.matched, matchId: 'm-yoklama');
      await t.pump(GameRules.matchmakingPollInterval);

      expect(vm.stage, MatchmakingStage.found);
      expect(vm.foundMatchId, 'm-yoklama');

      // Maç bulunduktan sonra yoklama DURUR (sunucuyu boşuna yormaz)
      final sayi = repo.bulIstegi;
      await t.pump(GameRules.matchmakingPollInterval * 3);
      expect(repo.bulIstegi, sayi);
    });

    testWidgets('iptal: hazırlığa dönülür ve yoklama durur', (t) async {
      await vm.initialize();
      await vm.startSearch();

      await vm.cancelSearch();
      expect(vm.stage, MatchmakingStage.preparing);

      final sayi = repo.bulIstegi;
      await t.pump(GameRules.matchmakingPollInterval * 3);
      expect(repo.bulIstegi, sayi);
    });

    test('iptal ederken eşleşme olmuşsa maça girilir', () async {
      await vm.initialize();
      await vm.startSearch();

      repo.iptalSonucu = const MatchFindResult(
          status: MatchmakingStatus.inMatch, matchId: 'm-son-an');
      await vm.cancelSearch();

      expect(vm.stage, MatchmakingStage.found);
      expect(vm.foundMatchId, 'm-son-an');
    });

    test('099: yoldaki arama cevabı gelmeden iptal gönderilmez', () async {
      await vm.initialize();
      repo.bulBekle = Completer<void>();
      final arama = vm.startSearch();
      final iptal = vm.cancelSearch();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(repo.sira, isEmpty);
      repo.bulBekle!.complete();
      await Future.wait([arama, iptal]);
      expect(repo.sira, ['bul', 'iptal']);
      expect(vm.stage, MatchmakingStage.preparing);
    });

    test('099: yoldaki arama rakip bulduysa ne iptal ne antrenman gider', () async {
      final yeni = MatchmakingViewModel(repo, soket, oturum, trainingOffer: () async => (true, Duration.zero));
      await yeni.initialize();
      repo.bulBekle = Completer<void>();
      final arama = yeni.startSearch();
      expect(yeni.offersTraining, isTrue);
      final gecis = yeni.switchToTraining();
      repo.bulSonucu = const MatchFindResult(status: MatchmakingStatus.matched, matchId: 'canli');
      repo.bulBekle!.complete();
      await Future.wait([arama, gecis]);
      expect(repo.sira, ['bul']);
      expect(yeni.foundMatchId, 'canli');
      yeni.dispose();
    });

    test('099: antrenmana geçiş tek istektir; o anda canlı maç kurulduysa oraya gidilir', () async {
      final yeni = MatchmakingViewModel(repo, soket, oturum, trainingOffer: () async => (true, Duration.zero));
      await yeni.initialize();
      await yeni.startSearch();
      repo.antrenmanSonucu = const MatchFindResult(status: MatchmakingStatus.inMatch, matchId: 'canli');
      await Future.wait([yeni.switchToTraining(), yeni.switchToTraining(), yeni.cancelSearch()]);
      expect(repo.sira, ['bul', 'antrenman']);
      expect(yeni.foundMatchId, 'canli');
      yeni.dispose();
    });

    testWidgets('099: antrenman kurulamazsa arama sürer', (t) async {
      final yeni = MatchmakingViewModel(repo, soket, oturum, trainingOffer: () async => (true, Duration.zero));
      await yeni.initialize();
      await yeni.startSearch();
      repo.antrenmanHatasi = true;
      await yeni.switchToTraining();
      expect(yeni.stage, MatchmakingStage.searching);
      final sayi = repo.bulIstegi;
      await t.pump(GameRules.matchmakingPollInterval);
      expect(repo.bulIstegi, sayi + 1);
      yeni.dispose();
    });

    testWidgets('113: beş saniyeyi aşan eski cevap yeni aramayı etkilemez', (t) async {
      await vm.initialize();
      final yavas = repo.bulBekle = Completer<void>();
      unawaited(vm.startSearch());
      final iptal = vm.cancelSearch();
      await t.pump(const Duration(seconds: 5));
      await iptal;
      expect(vm.stage, MatchmakingStage.preparing);

      repo.bulBekle = null;
      await vm.startSearch();
      final ilk = repo.kimlikler.first, ikinci = repo.kimlikler.last;
      expect(ikinci, isNot(ilk));
      expect(repo.iptalKimlikleri, [ilk], reason: 'iptal, bırakılan aramanın kimliğini taşır');

      // Eski istek şimdi hatayla döner: yeni arama sürer, tek zamanlayıcı çalışır
      repo.bulHatasi = 'eski hata';
      yavas.complete();
      await t.pump();
      repo.bulHatasi = null;
      expect(vm.stage, MatchmakingStage.searching);
      expect(vm.errorMessage, isNull);
      final sayi = repo.bulIstegi;
      await t.pump(GameRules.matchmakingPollInterval);
      expect(repo.bulIstegi, sayi + 1);
      expect(repo.kimlikler.last, ikinci);
      await vm.cancelSearch();
    });

    testWidgets('113: iptal doğrulanamazsa yeniden gönderilir; kurulan maça dönülür', (t) async {
      await vm.initialize();
      await vm.startSearch();
      repo.iptalKopuk = 2;
      await vm.cancelSearch();
      expect(vm.stage, MatchmakingStage.preparing);
      expect(vm.errorMessage, isNotNull);
      repo.iptalSonucu = const MatchFindResult(status: MatchmakingStatus.matched, matchId: 'hayalet');
      await t.pump(const Duration(seconds: 5)); // ikinci deneme de kopar
      expect(vm.foundMatchId, isNull);
      await t.pump(const Duration(seconds: 5));
      expect(vm.foundMatchId, 'hayalet');
      expect(repo.iptalKimlikleri.toSet(), hasLength(1));
    });

    test('113: ekran arama sürerken kapanırsa kuyruktan çıkılır; geç cevap yönlendirmez', () async {
      final yeni = MatchmakingViewModel(repo, soket, oturum);
      await yeni.initialize();
      await yeni.startSearch();
      yeni.dispose();
      expect(repo.iptalKimlikleri, [repo.kimlikler.last]);
      soket.yayinla(const RealtimeEvent(type: RealtimeEventType.queueUpdated, matchId: 'gec'));
      await Future<void>.delayed(Duration.zero);
      expect(yeni.foundMatchId, isNull);
    });

    testWidgets('113: girilen maç geç cevapla ikinci kez açılmaz', (t) async {
      await vm.initialize();
      await vm.startSearch();
      final gec = repo.bulBekle = Completer<void>();
      await t.pump(GameRules.matchmakingPollInterval); // yoklama yolda
      soket.yayinla(const RealtimeEvent(type: RealtimeEventType.queueUpdated, matchId: 'm1'));
      await t.pump();
      vm.consumeFoundMatch();
      repo.bulSonucu = const MatchFindResult(status: MatchmakingStatus.matched, matchId: 'm1');
      gec.complete();
      await t.pump();
      expect(vm.foundMatchId, isNull);
    });

    testWidgets('113: uygulama öne gelince beklemeden sorulur, tek yoklama uçar', (t) async {
      await vm.initialize();
      await vm.startSearch();
      final sayi = repo.bulIstegi;
      repo.bulBekle = Completer<void>();
      vm.onResumed();
      vm.onResumed();
      expect(repo.bulIstegi, sayi + 1);
      repo.bulBekle!.complete();
      await t.pump();
      await vm.cancelSearch();
    });

    test('ilk cevap gelmeden uygulama küçültülürse arama hemen iptal edilir', () async {
      await vm.initialize();
      final yavas = repo.bulBekle = Completer<void>();
      final arama = vm.startSearch();
      await vm.onHidden();
      expect(repo.iptalKimlikleri, [repo.kimlikler.single], reason: 'cevap beklenmez');
      expect(vm.stage, MatchmakingStage.preparing);
      yavas.complete();
      await arama;
      vm.onResumed();
      await pumpEventQueue();
      expect(vm.stage, MatchmakingStage.preparing);
      expect(repo.bulIstegi, 1, reason: 'geç cevap aramayı yeniden başlatmaz');
    });

    test('küçültürken maç kurulmuşsa oyuncu dönünce maça girer', () async {
      await vm.initialize();
      await vm.startSearch();
      repo.iptalSonucu = const MatchFindResult(status: MatchmakingStatus.inMatch, matchId: 'kurulmus');
      await vm.onHidden();
      expect(vm.foundMatchId, 'kurulmus');
    });

    test('yirmi kez hızlı ara ve bırak: her arama kendi kimliğiyle iptal edilir', () async {
      await vm.initialize();
      for (var i = 0; i < 20; i++) {
        final arama = vm.startSearch();
        await vm.onHidden();
        await arama;
      }
      expect(repo.kimlikler.toSet(), hasLength(20));
      expect(repo.iptalKimlikleri, repo.kimlikler);
      expect(vm.stage, MatchmakingStage.preparing);
    });

    test('arama yokken uygulama küçültülürse iptal gönderilmez', () async {
      await vm.initialize();
      await vm.onHidden();
      expect(repo.iptalKimlikleri, isEmpty);
    });

    // Sunucu eşiği (11-18 sn, 32 sn) ekranda 4 sn'lik yoklamaya yuvarlanır
    for (final (esik, ekran) in [
      (11, 12), (12, 12), (13, 16), (14, 16), (15, 16), (16, 16), (17, 20), (18, 20), (32, 32),
    ]) {
      testWidgets('108: sunucu eşiği $esik sn ise oyuncu $ekran. saniyede maça girer', (t) async {
        await vm.initialize();
        await vm.startSearch();
        var gecen = 0;
        while (vm.foundMatchId == null && gecen < 60) {
          gecen++;
          if (gecen >= esik) {
            repo.bulSonucu = const MatchFindResult(status: MatchmakingStatus.matched, matchId: 'bot');
          }
          await t.pump(const Duration(seconds: 1));
        }
        expect(gecen, ekran);
      });
    }

    test('maça geçildikten sonra ekran sıfırlanır', () async {
      repo.bulSonucu = const MatchFindResult(
          status: MatchmakingStatus.matched, matchId: 'm1');
      await vm.initialize();
      await vm.startSearch();

      vm.consumeFoundMatch();
      expect(vm.foundMatchId, isNull);
      expect(vm.stage, MatchmakingStage.preparing);
      expect(vm.searchDuration, Duration.zero);
    });
  });
}

late List<InventoryCard> repoKartlari;

class _Repo implements MatchmakingRepository {
  String? aktifMac;
  bool gecerli = true;
  MatchFindResult bulSonucu =
      const MatchFindResult(status: MatchmakingStatus.queued);
  MatchFindResult iptalSonucu =
      const MatchFindResult(status: MatchmakingStatus.cancelled);
  String? bulHatasi;

  /// Dolu ise arama cevabı bu tamamlanana kadar bekler
  Completer<void>? bulBekle;
  final sira = <String>[];
  final kimlikler = <String?>[];
  final iptalKimlikleri = <String?>[];
  int iptalKopuk = 0;

  int desteIstegi = 0;
  int bulIstegi = 0;
  List<String>? gonderilenKoruma;

  @override
  Future<Result<String?>> activeMatchId() async => Success(aktifMac);

  @override
  Future<Result<List<DeckSummary>>> fetchDecks() async {
    desteIstegi++;
    return const Success([
      DeckSummary(id: 'd1', name: 'Yedek'),
      DeckSummary(id: 'd2', name: 'Ana kadro', isActive: true, cardCount: 11),
    ]);
  }

  @override
  Future<Result<List<InventoryCard>>> fetchDeckCards(String deckId) async =>
      Success(repoKartlari);

  @override
  Future<Result<DeckValidation>> validateDeck(String deckId) async =>
      Success(DeckValidation(isValid: gecerli));

  @override
  Future<Result<MatchFindResult>> findMatch({
    required String deckId,
    List<String> protectedCardIds = const [], String? searchId,
  }) async {
    bulIstegi++;
    kimlikler.add(searchId);
    gonderilenKoruma = protectedCardIds;
    await bulBekle?.future;
    sira.add('bul');
    if (bulHatasi != null) {
      return Failure(
          AppException(message: bulHatasi!, type: AppErrorType.gameRule));
    }
    return Success(bulSonucu);
  }

  @override
  Future<Result<MatchFindResult>> cancelMatchmaking({String? searchId}) async {
    sira.add('iptal');
    iptalKimlikleri.add(searchId);
    if (iptalKopuk > 0) {
      iptalKopuk--;
      return Failure(AppException.network());
    }
    return Success(iptalSonucu);
  }

  /// 042
  int ogreticiCagrisi = 0;
  @override
  Future<Result<MatchFindResult>> startTutorial({required String deckId}) async {
    ogreticiCagrisi++;
    return const Success(MatchFindResult(status: MatchmakingStatus.matched, matchId: 'ogretici-1'));
  }

  /// 041
  MatchFindResult antrenmanSonucu = const MatchFindResult(status: MatchmakingStatus.matched, matchId: 'antrenman-1');
  int antrenmanCagrisi = 0;
  bool antrenmanHatasi = false;
  @override
  Future<Result<MatchFindResult>> startTraining({required String deckId}) async {
    antrenmanCagrisi++;
    sira.add('antrenman');
    if (antrenmanHatasi) return const Failure(AppException(message: 'x', type: AppErrorType.server));
    return Success(antrenmanSonucu);
  }
}

class _Soket implements WebSocketService {
  final _akis = StreamController<RealtimeEvent>.broadcast();

  void yayinla(RealtimeEvent e) => _akis.add(e);
  Future<void> kapat() => _akis.close();

  @override
  Stream<RealtimeEvent> get events => _akis.stream;

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Depo extends TokenStorage {
  Map<String, dynamic>? k;
  @override
  Future<void> saveUser(Map<String, dynamic> u) async => k = u;
  @override
  Future<Map<String, dynamic>?> readUser() async => k;
  @override
  dynamic noSuchMethod(Invocation i) => null;
}
