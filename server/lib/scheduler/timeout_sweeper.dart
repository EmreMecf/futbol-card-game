import 'dart:async';

import '../config/env.dart';
import '../db/database.dart';

/// Suresi dolmus maclari otomatik kapatan zamanlayici.
///
/// NEDEN GEREKLI?
/// Normalde bekleyen oyuncunun uygulamasi "rakibin suresi doldu" der ve
/// maci talep eder. Ama IKI oyuncunun da baglantisi koparsa bunu kimse
/// yapmaz; mac sonsuza kadar "aktif" kalir ve 22 kart kilitli kalirdi.
/// Bu zamanlayici o durumu engeller.
///
/// (Supabase'de bu isi pg_cron yapiyordu. Kendi sunucumuzda ayri bir
/// veritabani eklentisine gerek yok.)
class TimeoutSweeper {
  final Database _db;
  Timer? _macTimer;
  Timer? _tokenTimer;
  Timer? _esZamanliTimer;
  bool _esZamanliCalisiyor = false;

  TimeoutSweeper(this._db);

  void start() {
    // ---- Suresi dolmus maclar ----
    _macTimer = Timer.periodic(
      Duration(seconds: Env.sweepIntervalSeconds),
      (_) => _sweepMatches(),
    );

    // ---- 039: es zamanli maclarda (surum 4) mevki / secim suresi ----
    // Tur suresi 5-15 sn oldugu icin saniyede bir; sorgu kismi indeksle
    // yalniz suresi dolmus surum 4 maclarina bakar. Onceki tur bitmeden
    // yenisi baslamaz.
    _esZamanliTimer = Timer.periodic(const Duration(seconds: 1), (_) => _esZamanliIlerlet());

    // ---- Eski refresh token'lar (saatte bir) ----
    _tokenTimer = Timer.periodic(
      const Duration(hours: 1),
      (_) => _cleanupTokens(),
    );

    // ignore: avoid_print
    print('[ZAMANLAYICI] Her ${Env.sweepIntervalSeconds} saniyede bir mac taramasi yapilacak.');
  }

  Future<void> _esZamanliIlerlet() async {
    if (_esZamanliCalisiyor) return;
    _esZamanliCalisiyor = true;
    try {
      await _db.scalar('select advance_simultaneous_matches()');
      // 041: bot rakiplerin hamleleri (bot yoksa hicbir sey yapmaz)
      await _db.scalar('select bot_tick()');
    } catch (e) {
      // ignore: avoid_print
      print('[ZAMANLAYICI] Es zamanli mac ilerletme basarisiz: $e');
    } finally {
      _esZamanliCalisiyor = false;
    }
  }

  Future<void> _sweepMatches() async {
    try {
      final sayi = await _db.scalar('select sweep_timed_out_matches()');
      if (sayi is int && sayi > 0) {
        // ignore: avoid_print
        print('[ZAMANLAYICI] $sayi mac sure asimindan hukmen sonuclandirildi.');
      }
    } catch (e) {
      // ignore: avoid_print
      print('[ZAMANLAYICI] Mac taramasi basarisiz: $e');
    }
  }

  Future<void> _cleanupTokens() async {
    try {
      await _db.scalar('select cleanup_expired_tokens()');
      // Ekonomi V2 (028): 48 saatten eski idempotency anahtarlari
      await _db.scalar('select purge_idempotency_keys()');
      // Ekonomi V2 (031): omru dolan posta kutusu sandiklari -> guvenli
      // telafi; tetikleyicide hata alan mac sandiklarini yeniden dene
      await _db.scalar('select expire_mailbox_chests()');
      await _db.scalar('select repair_match_chests()');
      // Ekonomi V2 (035): biten sezonun alinmamis odullerini otomatik ver
      await _db.scalar('select close_due_seasons()');
      // Ekonomi V2 (036): kapanista hata alan odulleri tek sefer yeniden ver
      await _db.scalar('select repair_season_rewards()');
    } catch (e) {
      // ignore: avoid_print
      print('[ZAMANLAYICI] Jeton temizligi basarisiz: $e');
    }
    try {
      await _db.scalar('select repair_event_rewards()');
    } catch (e) {
      // ignore: avoid_print
      print('[ZAMANLAYICI] Etkinlik ödülü kontrol edilemedi: $e');
    }
    // 095/096: izinli kullanım olaylarının 180 günlük saklama süresi
    try {
      await _db.scalar('select purge_behaviour_events()');
    } catch (e) {
      // ignore: avoid_print
      print('[ZAMANLAYICI] Kullanim olayi temizligi basarisiz: $e');
    }
    // 064: monetizasyon olaylarının saklama süresi (ayrı: önceki adımlar
    // hata alsa da çalışsın; tablo yoksa sessizce geçer)
    try {
      await _db.scalar('select purge_monetization_events()');
    } catch (e) {
      // ignore: avoid_print
      print('[ZAMANLAYICI] Monetizasyon olay temizligi basarisiz: $e');
    }
  }

  void stop() {
    _macTimer?.cancel();
    _tokenTimer?.cancel();
    _esZamanliTimer?.cancel();
  }
}
