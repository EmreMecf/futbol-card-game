import 'dart:math';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/auth/session_manager.dart';
import '../../core/di/injection.dart';
import '../../core/l10n/academy_guide.dart';
import '../../core/network/api_client.dart';
import 'academy_lesson.dart';

/// Akademi olayları (095). Adlar sunucudaki `academy_events` ile aynıdır.
enum AcademyEvent {
  skipped('skipped'),
  paused('paused'),
  botMatch('bot_match'),
  coreCompleted('core_completed'),
  completed('completed'),
  replayed('replayed'),

  /// 117: serbest hamle gerçekten oynandı (çıkmak bunu kanıtlamaz)
  freeMove('free_move');

  final String code;
  const AcademyEvent(this.code);
}

class AcademyState {
  /// null: akademiye kayıtlı değil. -1: 1.0.1 biçiminde kapanmış kayıt.
  final int? step;

  /// Akademiden ilk çıkış nedeni; null ise oyuncu henüz çıkmadı.
  final String? exit;

  /// Kısa akademi (sunucu anahtarı `academy_v2`) açık mı?
  final bool short;

  /// Dört ders bitti, serbest hamle sayfası henüz geçilmedi (yalnız bu cihaz).
  final bool freeMove;

  const AcademyState({this.step, this.exit, this.short = false, this.freeMove = false});

  bool get pending => step != null && step! >= 0 && exit == null;
}

/// Server checkpoint is authoritative when reachable. Offline progress is
/// stored per account and synchronized monotonically on the next read.
class AcademyProgress {
  static const prefix = 'captain_academy_v1_';
  static const done = -1;
  static int get lastStep => AcademyLesson.lessons.length + AcademyGuide.modules.length;
  static String _dirty(String id) => '${prefix}dirty_$id';
  static String _exit(String id) => '${prefix}exit_$id';
  static String _short(String id) => '${prefix}short_$id';
  static String _free(String id) => '${prefix}free_$id';

  /// Gönderilmemiş olaylar: "kimlik|ad|adım|çıkış mı"
  static String _outbox(String id) => '${prefix}outbox_$id';

  static ApiClient? _api(String id) {
    if (!getIt.isRegistered<ApiClient>() || !getIt.isRegistered<SessionManager>()) return null;
    if (getIt<SessionManager>().userId != id) return null;
    return getIt<ApiClient>();
  }

  static AcademyState _local(SharedPreferences prefs, String id) => AcademyState(
    step: prefs.getInt('$prefix$id'),
    exit: prefs.getString(_exit(id)),
    short: prefs.getBool(_short(id)) ?? false,
    freeMove: prefs.getBool(_free(id)) ?? false,
  );

  static Future<AcademyState> load(String? userId) async {
    if (userId == null) return const AcademyState();
    try {
      final prefs = await SharedPreferences.getInstance();
      final api = _api(userId);
      if (api == null) return _local(prefs, userId);
      try {
        await _flush(prefs, api, userId);
        var response = await api.get('/match/academy');
        if (_api(userId) != api) return const AcademyState();
        final local = prefs.getInt('$prefix$userId');
        if (response['step'] != null && prefs.getBool(_dirty(userId)) == true && local != null) {
          response = await api.post('/match/academy', govde: {'step': local});
        }
        await _store(prefs, userId, response);
        await prefs.remove(_dirty(userId));
      } catch (_) {
        // Bağlantı yok: cihazdaki kayıtla sürer.
      }
      return _local(prefs, userId);
    } catch (_) {
      return const AcademyState();
    }
  }

  static Future<int?> read(String? userId) async => (await load(userId)).step;

  static Future<bool> pending(String? userId) async => (await load(userId)).pending;

  static Future<void> _store(SharedPreferences prefs, String id, Map<String, dynamic> response) async {
    final step = response['step'] as int?;
    if (step == null) {
      await prefs.remove('$prefix$id');
    } else {
      await prefs.setInt('$prefix$id', step);
    }
    // Eski sunucu bu alanları göndermez: neden silinmez, uzun akademi kullanılır.
    final exit = response['exit'] as String?;
    if (exit != null) await prefs.setString(_exit(id), exit);
    await prefs.setBool(_short(id), (response['version'] as int? ?? 1) >= 2);
  }

  static Future<void> _flush(SharedPreferences prefs, ApiClient api, String id) async {
    for (final row in [...?prefs.getStringList(_outbox(id))]) {
      final [eventId, name, step, exit] = row.split('|');
      try {
        await api.post('/match/academy', govde: {
          'event': {'id': eventId, 'name': name, 'step': int.parse(step), 'exit': exit == '1'},
        });
      } on DioException catch (e) {
        // Sunucu olayı tanımıyor (eski sürüm): sonsuza dek yeniden deneme.
        if (e.response?.statusCode != 400) rethrow;
      }
      await prefs.setStringList(_outbox(id), [...?prefs.getStringList(_outbox(id))]..remove(row));
    }
  }

  static Future<void> enroll(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!prefs.containsKey('$prefix$userId')) {
        await prefs.setInt('$prefix$userId', 0);
      }
    } catch (_) {}
  }

  static Future<void> save(String? userId, int step) async {
    if (userId == null) return;
    if (step != done && (step < 0 || step > lastStep)) throw ArgumentError('Invalid academy step');
    try {
      final prefs = await SharedPreferences.getInstance();
      final previous = prefs.getInt('$prefix$userId');
      final next = previous == done || step == done ? done : (previous != null && previous > step ? previous : step);
      await prefs.setInt('$prefix$userId', next);
      await prefs.setBool(_dirty(userId), true);
      final api = _api(userId);
      if (api == null) return;
      // Neden, adımdan önce gitmeli: -1 tek başına "bilinmiyor" sayılır.
      await _flush(prefs, api, userId);
      final response = await api.post('/match/academy', govde: {'step': next});
      if (_api(userId) != api) return;
      if (response['step'] != null) await _store(prefs, userId, response);
      await prefs.remove(_dirty(userId));
    } catch (_) {
      // Local checkpoint survives transient network failure.
    }
  }

  /// Olayı önce cihaza yazar, sonra gönderir; gönderilemezse sonraki okumada
  /// aynı kimlikle yeniden dener. [exit]: oyuncu bu olayla akademiden çıktı.
  static Future<void> record(String? userId, AcademyEvent event, int step, {bool exit = false}) async {
    if (userId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (exit && prefs.getString(_exit(userId)) == null) await prefs.setString(_exit(userId), event.code);
      await prefs.setStringList(_outbox(userId), [
        ...?prefs.getStringList(_outbox(userId)),
        '${_uuid()}|${event.code}|$step|${exit ? 1 : 0}',
      ]);
      final api = _api(userId);
      if (api != null) await _flush(prefs, api, userId);
    } catch (_) {
      // Olay cihazda bekler.
    }
  }

  static Future<void> setFreeMove(String? userId, bool value) async {
    if (userId == null) return;
    try {
      await (await SharedPreferences.getInstance()).setBool(_free(userId), value);
    } catch (_) {}
  }

  static String _uuid() {
    final r = Random.secure();
    final b = List.generate(16, (_) => r.nextInt(256));
    b[6] = b[6] & 0x0f | 0x40;
    b[8] = b[8] & 0x3f | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }
}
