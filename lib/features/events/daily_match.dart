import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/l10n/app_language.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/time_left.dart';
import '../cup/weekend_cup.dart' show CupCard;

/// 106 — GÜNÜN MAÇI. Günü, kuralı, kartları ve sonucu sunucu belirler.
class DailyMatchApi {
  final ApiClient api;
  DailyMatchApi(this.api);

  Future<DailyMatchState> state() async => DailyMatchState.fromJson(await api.get('/daily-match'));

  /// Günün maçını arar; süren maç varsa onu döner. 120: önce gerçek rakip
  /// aranır, cevap `queued` ise aynı [searchId] ile yinelenir. 123: [day]
  /// ekrandaki gündür; sunucuda gün değiştiyse cevap `cancelled` olur.
  Future<MatchFindResult> start(String searchId, {String? day}) async =>
      MatchFindResult.fromJson(await api.post('/daily-match/start', govde: {'search_id': searchId, 'day': ?day}));

  /// Aramayı bitirir. Maç o arada kurulduysa cevapta kimliği vardır.
  Future<MatchFindResult> cancel(String searchId) async =>
      MatchFindResult.fromJson(await api.post('/daily-match/cancel', govde: {'search_id': searchId}));
}

/// Günün kuralı: adı, tek cümlelik açıklaması ve rengi. Kuralın kendisi sunucudadır.
enum DailyMode {
  lightning('lightning', Icons.flash_on_rounded, Color(0xFFFF9F2E), Color(0xFFD6362F)),
  fullEnergy('full_energy', Icons.battery_charging_full_rounded, Color(0xFF35D0FF), Color(0xFF1F55D8)),
  rawPower('raw_power', Icons.fitness_center_rounded, Color(0xFFFF6E7F), Color(0xFF8E1B55)),
  mixed('mixed', Icons.shuffle_rounded, Color(0xFF5BE08A), Color(0xFF0E7C6B)),
  frenzy('frenzy', Icons.local_fire_department_rounded, Color(0xFFFF5FA2), Color(0xFF7A1FC2)),
  legends('legends', Icons.auto_awesome_rounded, Color(0xFFC68BFF), Color(0xFF4B1D9C)),
  bronzeCup('bronze_cup', Icons.stadium_rounded, Color(0xFFE6A276), Color(0xFF7A3E1E));

  final String code;
  final IconData icon;
  final Color top;
  final Color bottom;
  const DailyMode(this.code, this.icon, this.top, this.bottom);

  /// Sunucunun yeni, bu sürümün tanımadığı kuralı: null (etkinlik gizlenir)
  static DailyMode? of(String? code) => values.where((m) => m.code == code).firstOrNull;

  String get title => switch (this) {
    lightning => 'ŞİMŞEK MAÇ'.tr,
    fullEnergy => 'ENERJİ YAĞMURU'.tr,
    rawPower => 'SAF GÜÇ'.tr,
    mixed => 'KARIŞIK KADRO'.tr,
    frenzy => 'ÇILGIN DÜELLO'.tr,
    legends => 'EFSANELER GECESİ'.tr,
    bronzeCup => 'MAHALLE MAÇI'.tr,
  };

  String get rule => switch (this) {
    lightning => '6 kart toplayan kazanır. Seçim süresi 10 saniye.'.tr,
    fullEnergy => 'İki taraf da 5 enerjiyle başlar.'.tr,
    rawPower => 'Taktik yok. Doğru kartı doğru anda oyna.'.tr,
    mixed => 'Bronzdan efsaneye her sınıftan kart elinde.'.tr,
    frenzy => '6 karta ulaşan kazanır, enerjiler dolu başlar.'.tr,
    legends => 'Herkesin elinde efsane ve elmas kartlar.'.tr,
    bronzeCup => 'Bronz kartlarla kısa maç. 6 karta ulaşan kazanır.'.tr,
  };
}

/// 115: ödülün sunucuda doğrulanmış durumu. Hak etmek ile ödenmek ayrıdır.
enum RewardStatus {
  /// Henüz hak edilmedi
  open,

  /// Hak edildi, altın hesaba geçmedi
  pending,

  /// Altın hesapta
  paid,

  /// 118: serinin on maçını da bıraktı; altın verilmez
  forfeited;

  /// [earned]: durum göndermeyen eski sunucuda hak edilmişse "işleniyor" denir;
  /// doğrulanmadan "aldın" gösterilmez.
  static RewardStatus of(Object? value, {required bool earned}) =>
      values.asNameMap()[value] ?? (earned ? pending : open);
}

class DailyMatchState {
  final bool open;

  /// Sunucunun günü (İstanbul saati), `YYYY-AA-GG`
  final String? day;
  final DailyMode? mode;
  final DateTime? endsAt;
  final DateTime? serverTime;
  final bool wonToday;

  /// Bu hafta kazanılan günler (1 = pazartesi)
  final Set<int> weekDays;

  /// Haftanın yedi kuralı, pazartesiden başlayarak
  final List<DailyMode?> week;

  /// Bugün (1 = pazartesi)
  final int weekday;

  /// Günün ilk galibiyetinin altını (sunucu belirler)
  final int rewardCoins;
  final RewardStatus rewardStatus;

  /// 120: önce gerçek rakip aranıyor mu? Eski sunucuda yok (yalnız bot)
  final bool liveRivals;

  /// Yarım kalan günün maçı
  final String? matchId;

  /// Bugünün hazır kadrosu (iki tarafta aynı)
  final List<CupCard> cards;

  final ServerClock? clock;

  const DailyMatchState({
    this.clock,
    this.open = false,
    this.day,
    this.mode,
    this.endsAt,
    this.serverTime,
    this.wonToday = false,
    this.weekDays = const {},
    this.week = const [],
    this.weekday = 1,
    this.rewardCoins = 0,
    this.rewardStatus = RewardStatus.open,
    this.liveRivals = false,
    this.matchId,
    this.cards = const [],
  });

  factory DailyMatchState.fromJson(Map<String, dynamic> j) {
    final mode = DailyMode.of(j['mode'] as String?);
    if (j['open'] != true || mode == null) return const DailyMatchState();
    return DailyMatchState(
      clock: ServerClock(DateTime.parse(j['server_time'] as String)),
      open: true,
      day: j['day'] as String?,
      mode: mode,
      endsAt: DateTime.parse(j['ends_at'] as String),
      serverTime: DateTime.parse(j['server_time'] as String),
      wonToday: j['won_today'] == true,
      weekDays: {for (final d in j['week_days'] as List? ?? const []) (d as num).toInt()},
      week: [for (final c in j['week'] as List? ?? const []) DailyMode.of(c as String?)],
      weekday: DateTime.parse(j['day'] as String).weekday,
      rewardCoins: (j['reward_coins'] as num?)?.toInt() ?? 0,
      rewardStatus: RewardStatus.of(j['reward_status'], earned: j['won_today'] == true),
      liveRivals: j['live_rivals'] == true,
      matchId: j['match_id'] as String?,
      cards: [for (final c in (j['cards'] as List? ?? const []).cast<Map<String, dynamic>>()) CupCard.fromJson(c)],
    );
  }

  Duration? get periodLeft => clock?.until(endsAt!);
  String get timeLeft => timeLeftText(periodLeft ?? Duration.zero);

  /// Afişte gösterilen en güçlü üç kart
  List<CupCard> get topCards => ([...cards]..sort((a, b) => b.power.compareTo(a.power))).take(3).toList();
}
