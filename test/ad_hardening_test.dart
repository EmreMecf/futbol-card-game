import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/core/auth/session_manager.dart';
import 'package:futbol_card/core/network/api_client.dart';
import 'package:futbol_card/features/monetization/active_match_guard.dart';
import 'package:futbol_card/features/monetization/monetization_api.dart';
import 'package:futbol_card/features/monetization/monetization_models.dart';
import 'package:futbol_card/features/monetization/rewarded_ad_controller.dart';
import 'package:futbol_card/features/monetization/rewarded_ad_provider.dart';
import 'package:shared_models/shared_models.dart';

/// Görev 1: yükleme zaman aşımı, yaşam döngüsü (arka plan, kapanma), maç
/// başlarsa reklamın açılmaması ve kişiselleştirme tercihi.

class _NoApi implements ApiClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Api extends MonetizationApi {
  _Api() : super(_NoApi());
  final events = <String>[];
  Completer<void>? holdShown;
  Completer<void>? holdState;
  AdSessionState shownAnswer = const AdSessionState(status: 'reserved');
  bool shownFails = false;
  bool personalized = false;

  @override
  Future<AdStatus> status() async => const AdStatus();

  @override
  Future<AdSession> createSession(AdPlacement p, {String? targetId}) async => AdSession(
    sessionId: 's1',
    ssvUserId: 'u1',
    customData: 's1',
    reward: const AdReward(type: 'style_points', amount: 10),
    personalizedAds: personalized,
  );

  @override
  Future<AdSessionState> event(String id, String event) async {
    events.add(event);
    if (event == 'shown') {
      await holdShown?.future;
      if (shownFails) throw Exception('ağ');
      return shownAnswer;
    }
    return const AdSessionState(status: 'reserved');
  }

  @override
  Future<AdSessionState> sessionState(String id) async {
    await holdState?.future;
    return const AdSessionState(status: 'granted', stylePointsAfter: 25, coinsAfter: 9999);
  }
}

class _Provider implements RewardedAdProvider {
  @override
  int? lastLoadErrorCode;
  Completer<bool>? holdLoad;
  Completer<AdShowResult>? holdShow;
  bool? personalized;
  int shows = 0;
  int discards = 0;
  bool disposed = false;

  @override
  Future<bool> ensureConsent() async => true;
  bool izin = true;
  @override
  Future<bool> canShowAds() async => izin;
  @override
  Future<bool> load({required String ssvUserId, required String customData, bool personalized = false}) {
    this.personalized = personalized;
    return holdLoad?.future ?? Future.value(true);
  }

  @override
  Future<AdShowResult> show() {
    shows++;
    return holdShow?.future ?? Future.value(AdShowResult.earned);
  }

  @override
  void discard() => discards++;
  @override
  Future<bool> privacyOptionsRequired() async => false;
  @override
  Future<void> showPrivacyOptions() async {}
  @override
  void dispose() => disposed = true;
}

class _Oturum implements SessionManager {
  int no = 0;
  final yazilan = <UserModel>[];
  void degis() => no++;
  @override
  bool Function() captureSession() {
    final bas = no;
    return () => no == bas;
  }

  @override
  UserModel? get user => UserModel(id: 'u$no', username: 'x', coins: 10);
  @override
  Future<void> updateUser(UserModel u) async => yazilan.add(u);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Api api;
  late _Provider provider;
  late _Oturum oturum;
  var mac = false;
  var onPlanda = true;

  setUp(() {
    api = _Api();
    provider = _Provider();
    oturum = _Oturum();
    mac = false;
    onPlanda = true;
  });

  RewardedAdController ctrl({Duration load = const Duration(seconds: 1), Duration show = const Duration(seconds: 1)}) =>
      RewardedAdController(
        api,
        provider,
        pollEvery: const Duration(milliseconds: 1),
        loadTimeout: load,
        showTimeout: show,
        matchActive: () => mac,
        foreground: () => onPlanda,
        session: oturum,
      );

  /// Sunucunun "göster" cevabı beklenirken [olay] olur
  Future<RewardedAdController> cevapBeklerken(void Function(RewardedAdController c) olay) async {
    api.holdShown = Completer<void>();
    final c = ctrl();
    final is_ = c.watch(AdPlacement.dailyReward);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(api.events, ['shown']);
    olay(c);
    api.holdShown!.complete();
    await is_;
    expect(provider.shows, 0);
    expect(c.busy, isFalse);
    return c;
  }

  test('gösterimden hemen önce maç başlarsa reklam açılmaz, hak iade edilir', () async {
    final c = await cevapBeklerken((_) => mac = true);
    expect(api.events, ['shown', 'closed']);
    expect(c.message, contains('Maç başladı'));
  });

  test('gösterimden hemen önce arka plana geçilirse reklam açılmaz', () async {
    await cevapBeklerken((_) => onPlanda = false);
    expect(api.events, ['shown', 'closed']);
  });

  test('gösterimden hemen önce hesap değişirse reklam açılmaz, yeni hesap adına istek gitmez', () async {
    final c = await cevapBeklerken((_) => oturum.degis());
    expect(api.events, ['shown']);
    expect(c.state, AdLifecycleState.idle);
    expect(c.message, isNull);
  });

  test('gösterimden hemen önce ekran kapanırsa reklam açılmaz', () async {
    await cevapBeklerken((c) => c.dispose());
    expect(api.events, ['shown', 'closed']);
  });

  test('izin yükleme sürerken geri alınırsa reklam açılmaz', () async {
    provider.holdLoad = Completer<bool>();
    final c = ctrl();
    final is_ = c.watch(AdPlacement.dailyReward);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    provider.izin = false;
    provider.holdLoad!.complete(true);
    expect(await is_, AdLifecycleState.cancelled);
    expect(provider.shows, 0);
    expect(api.events, ['closed']);
  });

  test('doğrulama sürerken hesap değişirse ödül yeni hesabın bakiyesine yazılmaz', () async {
    api.holdState = Completer<void>();
    final c = ctrl();
    final is_ = c.watch(AdPlacement.dailyReward);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(c.state, AdLifecycleState.awaitingVerification);
    oturum.degis();
    api.holdState!.complete();
    expect(await is_, AdLifecycleState.idle);
    expect(oturum.yazilan, isEmpty);
    expect(c.lastReward, isNull);
  });

  test('maç sürerken reklam hiç istenmez', () async {
    mac = true;
    final c = ctrl();
    expect(await c.watch(AdPlacement.dailyReward), AdLifecycleState.failed);
    expect(api.events, isEmpty);
    expect(provider.shows, 0);
  });

  test('reklam yüklenirken maç başlarsa açılmaz, hak iade edilir', () async {
    provider.holdLoad = Completer<bool>();
    final c = ctrl();
    final is_ = c.watch(AdPlacement.dailyReward);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    mac = true;
    provider.holdLoad!.complete(true);
    expect(await is_, AdLifecycleState.cancelled);
    expect(provider.shows, 0);
    expect(provider.discards, greaterThan(0));
    expect(api.events, ['closed']);
    expect(c.message, contains('hakkın düşmedi'));
  });

  test('yüklenirken arka plana geçilirse reklam açılmaz', () async {
    provider.holdLoad = Completer<bool>();
    final c = ctrl();
    final is_ = c.watch(AdPlacement.dailyReward);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    onPlanda = false;
    provider.holdLoad!.complete(true);
    expect(await is_, AdLifecycleState.cancelled);
    expect(provider.shows, 0);
    expect(api.events, ['closed']);
  });

  test('sunucu "gösterme" derse (maç) reklam açılmaz', () async {
    api.shownAnswer = const AdSessionState(status: 'cancelled', canShow: false, blockReason: 'in_match');
    final c = ctrl();
    expect(await c.watch(AdPlacement.dailyReward), AdLifecycleState.cancelled);
    expect(provider.shows, 0);
    expect(c.message, contains('Maç başladı'));
  });

  test('sunucuya ulaşılamazsa reklam açılmaz (güvenli taraf)', () async {
    api.shownFails = true;
    expect(await ctrl().watch(AdPlacement.dailyReward), AdLifecycleState.cancelled);
    expect(provider.shows, 0);
  });

  test('yükleme zaman aşımı: denetleyici kilitlenmez, hak düşmez', () async {
    provider.holdLoad = Completer<bool>();
    final c = ctrl(load: const Duration(milliseconds: 20));
    expect(await c.watch(AdPlacement.dailyReward), AdLifecycleState.failed);
    expect(c.busy, isFalse);
    expect(provider.discards, greaterThan(0));
    expect(api.events, ['failed']);
  });

  test('gösterim geri çağrısı gelmezse denetleyici kilitlenmez', () async {
    provider.holdShow = Completer<AdShowResult>();
    final c = ctrl(show: const Duration(milliseconds: 20));
    expect(await c.watch(AdPlacement.dailyReward), AdLifecycleState.failed);
    expect(c.busy, isFalse);
  });

  test('yüklenirken ekran kapanırsa reklam açılmaz, rezervasyon bırakılır', () async {
    provider.holdLoad = Completer<bool>();
    final c = ctrl();
    final is_ = c.watch(AdPlacement.dailyReward);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    c.dispose();
    provider.holdLoad!.complete(true);
    await is_;
    expect(provider.shows, 0);
    expect(provider.disposed, isTrue);
    expect(api.events, ['closed']);
    expect(c.state, AdLifecycleState.disposed);
  });

  test('kişiselleştirme yalnız sunucudaki açık rızayla', () async {
    await ctrl().watch(AdPlacement.dailyReward);
    expect(provider.personalized, isFalse);
    api.personalized = true;
    final c = ctrl();
    await c.watch(AdPlacement.dailyReward);
    expect(provider.personalized, isTrue);
    expect(c.stylePoints, 25);
  });

  test('maç koruması: canlı maç modeli bildirince etkin, bırakınca değil', () {
    final a = Object();
    ActiveMatchGuard.set(a, true);
    expect(ActiveMatchGuard.active, isTrue);
    ActiveMatchGuard.set(a, false);
    expect(ActiveMatchGuard.active, isFalse);
  });
}
