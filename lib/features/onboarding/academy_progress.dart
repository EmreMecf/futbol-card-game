import 'package:shared_preferences/shared_preferences.dart';

import 'academy_lesson.dart';

/// Cihazda hesap bazlı eğitim kaydı. Sunucudaki 042 öğretici ilerlemesi
/// bağımsızdır; bu kayıt hiçbir ödül veya oyun ekonomisi yetkisi vermez.
class AcademyProgress {
  static const prefix = 'captain_academy_v1_';
  static const done = -1;

  static Future<int?> read(String? userId) async {
    if (userId == null) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt('$prefix$userId');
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
    } catch (_) {
      // Yerel depolama hatası kayıt işlemini başarısız kılmaz.
    }
  }

  static Future<void> save(String? userId, int step) async {
    if (userId == null) return;
    if (step != done && (step < 0 || step > AcademyLesson.lessons.length)) {
      throw ArgumentError('Invalid academy step');
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('$prefix$userId', step);
    } catch (_) {
      // Eğitim oturum içinde devam edebilir.
    }
  }
}
