import '../../core/l10n/app_language.dart';

/// HATIRLATMA PLANI — oyuncu uygulamadan çıkınca telefona kurulacak bildirimler.
///
/// Kurallar (hepsi burada, tek yerde):
///   * Günde en fazla iki, aralarında en az üç saat.
///   * 22:00-10:00 arası sessizdir; o saate denk gelen 10:00'a kayar.
///   * Öncelik: sandık, enerji, günlük sandık, "seni özledik".
///   * Oyuncu yedi gün dönmezse bildirimler kendiliğinden biter.
///   * Metinler satış, ödül vaadi ya da kaybetme korkusu içermez.
class ReminderFacts {
  /// Açılmakta olan sandığın hazır olacağı an
  final DateTime? chestReadyAt;

  /// Maç enerjisinin dolacağı an
  final DateTime? energyFullAt;

  /// Günlük sandığın alınabileceği ilk an (özellik kapalıysa null)
  final DateTime? dailyFrom;

  const ReminderFacts({this.chestReadyAt, this.energyFullAt, this.dailyFrom});

  factory ReminderFacts.fromJson(Map<String, dynamic> j) {
    DateTime? an(String k) => DateTime.tryParse(j[k]?.toString() ?? '')?.toLocal();
    return ReminderFacts(chestReadyAt: an('chest'), energyFullAt: an('energy'), dailyFrom: an('daily'));
  }

  Map<String, dynamic> toJson() => {
    'chest': chestReadyAt?.toUtc().toIso8601String(),
    'energy': energyFullAt?.toUtc().toIso8601String(),
    'daily': dailyFrom?.toUtc().toIso8601String(),
  };
}

class Reminder {
  final DateTime at;
  final String title;
  final String body;
  const Reminder(this.at, this.title, this.body);
}

const kReminderDailyLimit = 2;
const kReminderGap = Duration(hours: 3);
const _quietFrom = 22;
const _quietTo = 10;
const _eveningHour = 19;

DateTime _outOfQuietHours(DateTime t) {
  if (t.hour >= _quietFrom) return DateTime(t.year, t.month, t.day + 1, _quietTo);
  if (t.hour < _quietTo) return DateTime(t.year, t.month, t.day, _quietTo);
  return t;
}

/// [now] cihazın yerel saatidir. [past]: bu oyuncuya zaten gösterilmiş
/// bildirimlerin anları; günlük sınıra ve üç saatlik araya onlar da sayılır.
/// Sonuç zamana göre sıralıdır.
List<Reminder> planReminders(ReminderFacts facts, DateTime now, {List<DateTime> past = const []}) {
  DateTime evening(int days) => DateTime(now.year, now.month, now.day + days, _eveningHour);

  final candidates = <Reminder>[
    if (facts.chestReadyAt case final t? when t.isAfter(now))
      Reminder(t, 'Sandığın hazır!'.tr, 'İçinden çıkan kartları görmek için dokun.'.tr),
    if (facts.energyFullAt case final t? when t.isAfter(now))
      Reminder(t, 'Enerjin doldu'.tr, 'Dereceli maça hazırsın.'.tr),
    if (facts.dailyFrom case final from?)
      Reminder(
        [for (var d = 0; d < 3; d++) evening(d)].firstWhere(
          // Oyundan yeni çıkan oyuncuya hemen yazılmaz
          (t) => !t.isBefore(from) && t.difference(now) >= const Duration(hours: 2),
          orElse: () => evening(3),
        ),
        'Günlük sandığın hazır'.tr,
        'Ana sayfadan alabilirsin.'.tr,
      ),
    Reminder(evening(3), 'Saha seni bekliyor'.tr, 'Kadron hazır. Bir maça ne dersin?'.tr),
    Reminder(evening(7), 'Takımın seni özledi'.tr, 'Kaldığın yerden devam edebilirsin.'.tr),
  ];

  final accepted = <Reminder>[];
  final taken = [for (final p in past) p.toLocal()];
  for (final c in candidates) {
    final at = _outOfQuietHours(c.at);
    final sameDay = taken.where((t) => t.year == at.year && t.month == at.month && t.day == at.day);
    if (sameDay.length >= kReminderDailyLimit) continue;
    if (taken.any((t) => t.difference(at).abs() < kReminderGap)) continue;
    taken.add(at);
    accepted.add(Reminder(at, c.title, c.body));
  }
  return accepted..sort((a, b) => a.at.compareTo(b.at));
}
