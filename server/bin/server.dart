import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:futbol_card_server/admin/admin_auth.dart';
import 'package:futbol_card_server/admin/admin_crypto.dart';
import 'package:futbol_card_server/admin/admin_web.dart';
import 'package:futbol_card_server/auth/auth_middleware.dart';
import 'package:futbol_card_server/auth/jwt_service.dart';
import 'package:futbol_card_server/config/env.dart';
import 'package:futbol_card_server/db/database.dart';
import 'package:futbol_card_server/realtime/notification_listener.dart';
import 'package:futbol_card_server/realtime/ws_hub.dart';
import 'package:futbol_card_server/routes/auth_routes.dart';
import 'package:futbol_card_server/routes/captain_routes.dart';
import 'package:futbol_card_server/routes/album_routes.dart';
import 'package:futbol_card_server/routes/club_routes.dart';
import 'package:futbol_card_server/routes/cup_routes.dart';
import 'package:futbol_card_server/routes/daily_match_routes.dart';
import 'package:futbol_card_server/routes/match_series_routes.dart';
import 'package:futbol_card_server/routes/character_routes.dart';
import 'package:futbol_card_server/routes/chest_routes.dart';
import 'package:futbol_card_server/routes/economy_routes.dart';
import 'package:futbol_card_server/routes/game_routes.dart';
import 'package:futbol_card_server/routes/item_routes.dart';
import 'package:futbol_card_server/routes/emote_routes.dart';
import 'package:futbol_card_server/routes/account_routes.dart';
import 'package:futbol_card_server/routes/account_web.dart';
import 'package:futbol_card_server/auth/revoked_accounts.dart';
import 'package:futbol_card_server/auth/social_token_verifier.dart';
import 'package:futbol_card_server/realtime/emote_socket.dart';
import 'package:futbol_card_server/utils/row_mappers.dart';
import 'package:futbol_card_server/routes/season_routes.dart';
import 'package:futbol_card_server/routes/match_routes.dart';
import 'package:futbol_card_server/routes/friend_routes.dart';
import 'package:futbol_card_server/routes/progress_routes.dart';
import 'package:futbol_card_server/routes/sbc_routes.dart';
import 'package:futbol_card_server/monetization/ad_ssv_verifier.dart';
import 'package:futbol_card_server/monetization/admin_routes.dart';
import 'package:futbol_card_server/monetization/cosmetic_shop_routes.dart';
import 'package:futbol_card_server/monetization/monetization_routes.dart';
import 'package:futbol_card_server/monetization/purchase_routes.dart';
import 'package:futbol_card_server/monetization/purchase_worker.dart';
import 'package:futbol_card_server/monetization/purchase_verifier.dart';
import 'package:futbol_card_server/routes/referral_routes.dart';
import 'package:futbol_card_server/routes/social_routes.dart';
import 'package:futbol_card_server/scheduler/timeout_sweeper.dart';
import 'package:futbol_card_server/utils/api_response.dart';
import 'package:futbol_card_server/utils/idempotency.dart';
import 'package:futbol_card_server/utils/middlewares.dart';
import 'package:futbol_card_server/utils/security.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:futbol_card_server/routes/leaderboard_routes.dart';
import 'package:futbol_card_server/routes/tournament_routes.dart';
import 'package:futbol_card_server/routes/web_session_routes.dart';

/// Futbol Kart sunucusu.
///
/// ACILIS SIRASI:
///   1. Veritabanina baglan (hazir degilse tekrar dener)
///   2. NOTIFY dinleyicisini baslat (gercek zamanli bildirimler)
///   3. Zamanlayiciyi baslat (sure asimi taramasi)
///   4. HTTP + WebSocket sunucusunu ayaga kaldir
Future<void> main(List<String> args) async {
  _banner();

  // ---- 0. URETIM GUVENLIGI ----
  // Varsayilan (herkese acik) anahtarla yayina cikmayi ENGELLE.
  if (Env.isProduction) {
    final sorunlar = Env.productionProblems(Platform.environment);
    if (sorunlar.isNotEmpty) {
      stderr.writeln('SUNUCU BASLATILMADI - uretim ayarlari guvensiz:');
      for (final s in sorunlar) {
        stderr.writeln('  - $s');
      }
      exit(1);
    }
  }

  // ---- 1. VERITABANI ----
  final db = Database();
  await db.connect();

  // 073: test saglayicisi icin IKINCI anahtar veritabaninda. Ortam degiskeni
  // yanlis yazilmis bir sunucu gercek veritabaninda sahte satis kabul edemez.
  if (Env.monetizationTestProviders && await db.scalar('select test_providers_permitted()') != true) {
    // ignore: avoid_print
    print('HATA: MONETIZATION_TEST_PROVIDERS acik ama bu veritabani test veritabani degil.');
    // ignore: avoid_print
    print("      Yerel / staging ise bir kez: update app_environment set stage = 'staging';");
    await db.close();
    exit(1);
  }

  // ---- 2. SERVISLER ----
  final jwt = JwtService();
  final hub = WsHub();
  final listener = NotificationListener(db, hub);
  await listener.start();

  // ---- 3. ZAMANLAYICI ----
  final sweeper = TimeoutSweeper(db)..start();

  // ---- 4. ROTALAR ----
  final api = Router();

  // Sunucu ayakta mi kontrolu (jeton gerektirmez)
  api.get('/health', (Request request) async {
    try {
      await db.scalar('select 1');
      return jsonOk({
        'status': 'ok',
        'database': 'connected',
        'websocket_users': hub.connectedUserCount,
        'time': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      return jsonError('Veritabanina ulasilamiyor.', status: 503);
    }
  });

  // Kimlik dogrulama (jeton GEREKTIRMEZ)
  //
  // ISTEK SINIRI: sifre deneme ve bcrypt islemci saldirisina karsi
  // IP + uc nokta basina dakikada AUTH_RATE_LIMIT istek (varsayilan 20).
  final authSiniri = RateLimiter(
    maxRequests: Env.authRateLimitPerMinute,
    window: const Duration(minutes: 1),
  );
  // 072: hesap silme. Silinince erişim jetonu reddedilir, soketler kapanır.
  final silinenler = RevokedAccounts(ttl: Duration(minutes: Env.accessTokenMinutes + 5));
  final hesapSilme = AccountDeletion(
    row: db.queryOne,
    value: db.scalar,
    social: SocialTokenVerifier.fromEnv(),
    onDeleted: (userId) {
      silinenler.revoke(userId);
      hub.disconnect(userId);
    },
  );
  // Oturumsuz web silme: aynı sıkı sınır (şifre denemesi)
  api.post(
    '/auth/delete-account',
    Pipeline()
        .addMiddleware(rateLimit(authSiniri, trustProxy: Env.trustProxy, proxyHops: Env.trustProxyHops))
        .addHandler((Request r) async => hesapSilme.deleteWithPassword(await readJsonBody(r))),
  );
  final yenilemeSiniri = RateLimiter(
    maxRequests: Env.refreshRateLimitPerMinute,
    window: const Duration(minutes: 1),
  );
  final authUclari = authRoutes(db, jwt).call;
  Handler sinirli(RateLimiter sinir) =>
      rateLimit(sinir, trustProxy: Env.trustProxy, proxyHops: Env.trustProxyHops)(authUclari);
  final auth = sinirli(authSiniri);
  final yenileme = sinirli(yenilemeSiniri);
  // Site ile web oyununun ortak oturumu. '/auth'tan önce bağlanmalı.
  api.mount(
    '/auth/web',
    Pipeline()
        .addMiddleware(rateLimit(yenilemeSiniri, trustProxy: Env.trustProxy, proxyHops: Env.trustProxyHops))
        .addHandler(webSessionRoutes(db, jwt,
            allowOrigin: Env.corsOrigin,
            secureCookie: Env.deployStage != 'local',
            googleClientIds: Env.googleClientIds,
            appleClientIds: Env.appleClientIds).call),
  );
  api.mount('/auth', (Request r) => r.url.path == 'refresh' ? yenileme(r) : auth(r));

  // Korumali uc noktalar (jeton GEREKLI)
  final korumali = Pipeline().addMiddleware(requireAuth(jwt, revoked: silinenler));
  api.mount(
    '/me/account',
    korumali
        .addMiddleware(rateLimit(authSiniri, trustProxy: Env.trustProxy, proxyHops: Env.trustProxyHops))
        .addHandler(hesapSilme.routes().call),
  );

  api.mount('/me', korumali.addHandler(meRoutes(db).call));
  api.mount('/game', korumali.addHandler(gameRoutes(db).call));
  api.mount('/match', korumali.addHandler(matchRoutes(db).call));
  api.mount('/friends', korumali.addHandler(friendRoutes(db).call));
  api.mount('/sbc', korumali.addHandler(sbcRoutes(db).call));
  api.mount('/leaderboard', korumali.addHandler(leaderboardRoutes(db).call));
  api.mount('/characters', korumali.addHandler(characterRoutes(db).call));
  // 060: monetizasyon (oyuncu oturumu) + AdMob SSV geri çağrısı (imzalı, oturumsuz)
  api.mount('/monetization', korumali.addHandler(monetizationRoutes(db).call));
  final ssvSiniri = RateLimiter(maxRequests: 120, window: const Duration(minutes: 1));
  final ssvAnahtarlari = AdMobKeyStore(fetch: () => AdMobKeyStore.httpGet(Env.admobSsvKeysUrl));
  api.mount(
    '/ads',
    Pipeline()
        .addMiddleware(rateLimit(ssvSiniri, trustProxy: Env.trustProxy, proxyHops: Env.trustProxyHops))
        .addHandler(adSsvRoutes(db, AdSsvVerifier(ssvAnahtarlari)).call),
  );
  // 061: satın alma. Anahtarı olmayan mağaza için doğrulayıcı YOK (fail-closed);
  // test sağlayıcı yalnız DEPLOY_STAGE != production ve açıkça istenirse.
  final satinAlmaDogrulayicilari = PurchaseVerifiers([
    ?(Env.monetizationTestProviders ? null : GooglePlayPurchaseVerifier.fromServiceAccountJson(Env.googlePlayServiceAccountJson, Env.googlePlayPackageName)),
    ?(Env.monetizationTestProviders ? null : AppStorePurchaseVerifier.fromEnv(
      bundleId: Env.appleBundleId,
      keyId: Env.appleIapKeyId,
      issuerId: Env.appleIapIssuerId,
      privateKey: Env.appleIapPrivateKey,
    )),
    if (Env.monetizationTestProviders) TestPurchaseVerifier(),
  ]);
  // 066: başarısız mağaza onaylarını yeniden dener, iadeleri mutabakatla yakalar
  final satinAlmaIsci = PurchaseWorker(db.scalar, satinAlmaDogrulayicilari)..start();
  api.mount('/purchases', korumali.addHandler(purchaseRoutes(db, satinAlmaDogrulayicilari).call));
  api.mount(
    '/webhooks',
    Pipeline()
        .addMiddleware(rateLimit(ssvSiniri, trustProxy: Env.trustProxy, proxyHops: Env.trustProxyHops))
        .addHandler(purchaseWebhookRoutes(
          db,
          satinAlmaDogrulayicilari,
          pubsubTokenVerifier: Env.googleRtdnAudience.isEmpty
              ? null
              : SocialTokenVerifier(googleClientIds: {Env.googleRtdnAudience}, appleClientIds: const {}),
          pubsubServiceAccount: Env.googleRtdnServiceAccount,
        ).call),
  );
  // 064: monetizasyon yönetimi (rol veritabanında denetlenir; sıkı hız sınırı)
  final yonetimSiniri = RateLimiter(maxRequests: 240, window: const Duration(minutes: 1));
  // 069: ayrı yönetici girişi (parola + TOTP), çerez oturumu, CSRF
  final yonetici = AdminAuth(db.scalar,
      key: parseAdminKey(Env.adminSecretKey),
      secureCookie: Env.deployStage != 'local',
      trustProxy: Env.trustProxy, proxyHops: Env.trustProxyHops);
  final girisSiniri = RateLimiter(maxRequests: 10, window: const Duration(minutes: 1));
  api.mount(
    '/admin/auth',
    const Pipeline()
        .addMiddleware(rateLimit(girisSiniri, trustProxy: Env.trustProxy, proxyHops: Env.trustProxyHops))
        .addHandler(yonetici.routes().call),
  );
  api.mount(
    '/admin/monetization',
    const Pipeline()
        .addMiddleware(rateLimit(yonetimSiniri, trustProxy: Env.trustProxy, proxyHops: Env.trustProxyHops))
        .addMiddleware(yonetici.requireAdmin())
        .addMiddleware(requireRecentReauth())
        .addHandler(monetizationAdminRoutes(db.scalar).call),
  );
  // 062: elmasla kozmetik (kapı kapalıyken satış yok)
  api.mount('/shop', korumali.addHandler(cosmeticShopRoutes(db).call));
  // 070: emoji katalogu ve deste (gönderim WebSocket'ten)
  api.mount('/emotes', korumali.addHandler(emoteRoutes(db).call));
  // 056: arkadaşlık, oyuncu arama, açık profil
  api.mount('/social', korumali.addHandler(socialRoutes(db).call));
  // 091: arkadaşını davet et (kod ve ödül)
  api.mount('/referrals', korumali.addHandler(referralRoutes(db).call));
  // 098: günlük taktik sorusu
  api.mount('/captain', korumali.addHandler(captainRoutes(db).call));
  api.mount('/cup', korumali.addHandler(cupRoutes(db).call));
  api.mount('/daily-match', korumali.addHandler(dailyMatchRoutes(db).call));
  api.mount('/match-series', korumali.addHandler(matchSeriesRoutes(db).call));
  api.mount('/albums', korumali.addHandler(albumRoutes(db).call));
  api.mount('/clubs', korumali.addHandler(clubRoutes(db).call));
  api.mount('/tournament', korumali.addHandler(tournamentRoutes(db).call));

  // Ekonomi V2 (028+). Degistirici uclar Idempotency-Key ister; FAZ 0'da
  // yalniz okuma uclari var, ara katman simdiden bagli.
  final idempotent = korumali.addMiddleware(idempotency(DbIdempotencyStore(db)));
  api.mount('/economy', idempotent.addHandler(economyRoutes(db).call));
  // FAZ 1: sandiklar ve odul enerjisi (031)
  api.mount('/chests', idempotent.addHandler(chestRoutes(db).call));
  api.mount('/energy', idempotent.addHandler(energyRoutes(db).call));
  // 092: maç enerjisi (sandık hakkından ayrı)
  api.mount('/match-energy', idempotent.addHandler(matchEnergyRoutes(db).call));
  // FAZ 2: futbolcu seviyesi (033)
  api.mount('/progress', idempotent.addHandler(progressRoutes(db).call));
  // FAZ 3: item katalogu ve envanter (034)
  api.mount('/items', idempotent.addHandler(itemRoutes(db).call));
  // Ekonomi V2 (FAZ 4): Battle Pass + gorevler
  api.mount('/season', idempotent.addHandler(seasonRoutes(db).call));
  // 056: elmas
  api.mount('/gems', idempotent.addHandler(gemRoutes(db).call));

  // ---- 5. WEBSOCKET ----
  // Baglanti adresi: ws://localhost:8080/ws?token=<access_token>
  //
  // NOT: WebSocket el sikismasinda tarayici ozel baslik gonderemedigi
  // icin jeton sorgu parametresiyle aliniyor. Jeton kisa omurlu (15 dk)
  // oldugu icin bu kabul edilebilir bir risk; yine de uretimde wss://
  // (TLS) kullanmak sart, aksi halde jeton ag uzerinde acikta gider.

  // ---- 6. ANA YONLENDIRICI ----
  final root = Router();
  root.mount('/api', api.call);
  root.mount('/', accountWebRoutes().call);
  root.mount('/', adminWebRoutes().call);
  // 070: aynı soket üzerinden emoji gönderimi (kurallar send_emote içinde)
  final emoji = EmoteSocketHandler((userId, matchId, slug) async => RowMappers.asMap(await db.scalar(
        'select send_emote(@u::uuid, @m::uuid, @s)',
        params: {'u': userId, 'm': matchId, 's': slug},
      )));
  root.get('/ws', (Request request) => _wsGuard(request, jwt, hub, db, emoji, silinenler));

  root.get('/invite/<code>', (Request request, String code) {
    const allowed = '0123456789abcdef';
    if (code.length != 30 || code.split('').any((ch) => !allowed.contains(ch))) {
      return Response.notFound('Geçersiz davet.');
    }
    return Response.ok(inviteLandingPage(code), headers: {
      'content-type': 'text/html; charset=utf-8',
      'cache-control': 'no-store',
      'referrer-policy': 'no-referrer',
      'x-content-type-options': 'nosniff',
    });
  });


  root.all('/<ignored|.*>', (Request request) {
    return jsonError('Boyle bir uc nokta yok.', status: 404);
  });

  final handler = Pipeline()
      .addMiddleware(requestLogger())
      .addMiddleware(corsHeaders(allowOrigin: Env.corsOrigin))
      .addMiddleware(errorHandler())
      .addHandler(root.call);

  final server = await shelf_io.serve(handler, Env.host, Env.port);
  server.autoCompress = true;

  // ignore: avoid_print
  print('');
  // ignore: avoid_print
  print('  Sunucu hazir!');
  // ignore: avoid_print
  print('  HTTP      -> http://${Env.host}:${Env.port}/api');
  // ignore: avoid_print
  print('  WebSocket -> ws://${Env.host}:${Env.port}/ws?token=<access_token>');
  // ignore: avoid_print
  print('  Saglik    -> http://localhost:${Env.port}/api/health');
  // ignore: avoid_print
  print('');

  // ---- 7. DUZGUN KAPANIS ----
  // Ctrl+C'ye basildiginda ve barindirici yeni surume gecerken (SIGTERM)
  // baglantilari duzgunce kapat. Windows SIGTERM dinlemeyi desteklemez.
  var kapaniyor = false;
  Future<void> kapat(ProcessSignal _) async {
    if (kapaniyor) return;
    kapaniyor = true;
    // ignore: avoid_print
    print('\nKapaniyor...');
    sweeper.stop();
    satinAlmaIsci.stop();
    await listener.stop();
    await hub.closeAll();
    // Suren istekler (ornek: odeme) cevabini alsin; en cok 10 sn beklenir
    await server.close().timeout(const Duration(seconds: 10), onTimeout: () => server.close(force: true));
    await db.close();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(kapat);
  if (!Platform.isWindows) ProcessSignal.sigterm.watch().listen(kapat);
}

/// WebSocket baglantisini dogrular ve kurar.
///
/// ONEMLI TASARIM NOTU:
/// Baglanti geri cagrisi (onConnection), HTTP cevabi yazildiktan SONRA
/// calisir. Bu yuzden kullanici kimligini gecici bir degiskende tutmak
/// ISE YARAMAZ - geri cagri tetiklendiginde degisken coktan temizlenmis
/// olur. Cozum: her baglanti icin kimligi kapanis (closure) icinde
/// yakalayan yeni bir handler uretmek.
/// Son görülme (056 açık profil ve arkadaş listesindeki "çevrimiçi"):
/// oyuncu oyunu açık tuttukça tazelenir. Ping 25 sn'de bir gelir; her
/// birinde yazmamak için en fazla 2 dakikada bir yazılır.
const _sonGorulmeAraligi = Duration(minutes: 2);
final _sonGorulmeYazildi = <String, DateTime>{};

void _sonGorulmeTazele(Database db, String userId) {
  final simdi = DateTime.now();
  final onceki = _sonGorulmeYazildi[userId];
  if (onceki != null && simdi.difference(onceki) < _sonGorulmeAraligi) return;
  _sonGorulmeYazildi[userId] = simdi;
  unawaited(db
      .query('update users set last_seen_at = now() where id = @u::uuid', params: {'u': userId})
      .then((_) {}, onError: (Object _) => _sonGorulmeYazildi.remove(userId)));
}

Future<Response> _wsGuard(
    Request request, JwtService jwt, WsHub hub, Database db, EmoteSocketHandler emoji,
    RevokedAccounts silinenler) async {
  final token = request.url.queryParameters['token'];

  if (token == null || token.isEmpty) {
    return jsonError('WebSocket baglantisi icin jeton gerekli.', status: 401);
  }

  final userId = jwt.verifyAccessToken(token);
  if (userId == null || silinenler.isRevoked(userId)) {
    return jsonError('Jeton gecersiz veya suresi dolmus.', status: 401);
  }

  // userId burada kapanis icinde yakalaniyor -> geri cagri calistiginda hazir.
  final handler = webSocketHandler(
    (WebSocketChannel socket, String? subprotocol) {
      hub.add(userId, socket);
      _sonGorulmeTazele(db, userId);

      socket.sink.add(jsonEncode({
        'type': 'connected',
        'user_id': userId,
        'at': DateTime.now().toUtc().toIso8601String(),
      }));

      socket.stream.listen(
        (dynamic mesaj) {
          // Istemciden gelen mesajlar: baglantiyi canli tutan ping ve 070
          // emoji istegi. Beklenmez: ping gecikmez.
          if (mesaj == 'ping') {
            socket.sink.add(jsonEncode({'type': 'pong'}));
            _sonGorulmeTazele(db, userId);
            return;
          }
          unawaited(emoji.handle(userId, mesaj).then((yanit) {
            if (yanit == null) return;
            try {
              socket.sink.add(jsonEncode(yanit));
            } catch (_) {}
          }));
        },
        onDone: () {
          hub.remove(userId, socket);
          _sonGorulmeYazildi.remove(userId);
        },
        onError: (Object e) => hub.remove(userId, socket),
        cancelOnError: true,
      );
    },
    pingInterval: const Duration(seconds: 30),
  );

  return handler(request);
}

void _banner() {
  // ignore: avoid_print
  print('''
=====================================================
  FUTBOL KART - SUNUCU
  Ortam    : ${Env.isProduction ? 'URETIM' : 'GELISTIRME'}
  Veritabani: ${Env.dbHost}:${Env.dbPort}/${Env.dbName}
=====================================================''');

  if (!Env.isProduction && Env.jwtSecret == Env.devJwtSecret) {
    // ignore: avoid_print
    print('  UYARI: Varsayilan JWT anahtari kullaniliyor.');
    // ignore: avoid_print
    print('         Yayina cikmadan once JWT_SECRET ortam degiskenini ayarla.');
    // ignore: avoid_print
    print('');
  }
}
