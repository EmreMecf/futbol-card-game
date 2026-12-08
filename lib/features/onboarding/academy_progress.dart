import 'package:shared_preferences/shared_preferences.dart';

import '../../core/auth/session_manager.dart';
import '../../core/di/injection.dart';
import '../../core/l10n/academy_guide.dart';
import '../../core/network/api_client.dart';
import 'academy_lesson.dart';

/// Server checkpoint is authoritative when reachable. Offline progress is
/// stored per account and synchronized monotonically on the next read.
class AcademyProgress {
  static const prefix = 'captain_academy_v1_';
  static const done = -1;
  static int get lastStep => AcademyLesson.lessons.length + AcademyGuide.modules.length;
  static String _dirty(String id) => '${prefix}dirty_$id';

  static ApiClient? _api(String id) {
    if (!getIt.isRegistered<ApiClient>() || !getIt.isRegistered<SessionManager>()) return null;
    if (getIt<SessionManager>().userId != id) return null;
    return getIt<ApiClient>();
  }

  static Future<int?> read(String? userId) async {
    if (userId == null) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final local = prefs.getInt('$prefix$userId');
      final api = _api(userId);
      if (api == null) return local;
      try {
        final response = await api.get('/match/academy');
        if (_api(userId) != api) return null;
        var remote = response['step'] as int?;
        if (remote != null && prefs.getBool(_dirty(userId)) == true && local != null) {
          final saved = await api.post('/match/academy', govde: {'step': local});
          remote = saved['step'] as int?;
        }
        if (remote == null) {
          await prefs.remove('$prefix$userId');
        } else {
          await prefs.setInt('$prefix$userId', remote);
        }
        await prefs.remove(_dirty(userId));
        return remote;
      } catch (_) {
        return local;
      }
    } catch (_) {
      return null;
    }
  }

  static Future<bool> pending(String? userId) async {
    final value = await read(userId);
    return value != null && value >= 0;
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
      final response = await api.post('/match/academy', govde: {'step': next});
      if (_api(userId) != api) return;
      final remote = response['step'] as int?;
      if (remote != null) await prefs.setInt('$prefix$userId', remote);
      await prefs.remove(_dirty(userId));
    } catch (_) {
      // Local checkpoint survives transient network failure.
    }
  }
}
