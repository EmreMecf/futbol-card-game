import 'package:shared_models/shared_models.dart';

import '../../core/l10n/app_language.dart';
import '../../core/network/api_client.dart';

/// 098 — KAPTANIN HAMLESİ. Günü, soruyu ve sonucu sunucu belirler; bu dosya
/// yalnız taşır ve metne çevirir.
class CaptainApi {
  final ApiClient api;
  CaptainApi(this.api);

  Future<CaptainState> state() async => CaptainState.fromJson(await api.get('/captain'));

  Future<CaptainState> start() async => CaptainState.fromJson(await api.post('/captain/start'));

  Future<CaptainState> answer({required String day, required int card, required MatchTactic tactic, required bool hint}) async =>
      CaptainState.fromJson(
        await api.post('/captain/answer', govde: {'day': day, 'card': card, 'tactic': tactic.code, 'hint': hint}),
      );
}

int _int(Object? v) => (v as num).toInt();

class CaptainState {
  final bool open;

  /// Sunucunun bugünü (Türkiye saati), yıl-ay-gün
  final String day;
  final int played;
  final int length;
  final int firstCorrect;
  final bool answered;
  final bool solved;
  final bool? firstWasCorrect;
  final CaptainQuestion? question;
  final CaptainAnswer? answer;

  const CaptainState({
    this.open = false,
    this.day = '',
    this.played = 0,
    this.length = 7,
    this.firstCorrect = 0,
    this.answered = false,
    this.solved = false,
    this.firstWasCorrect,
    this.question,
    this.answer,
  });

  factory CaptainState.fromJson(Map<String, dynamic> j) {
    final q = j['question'];
    final a = j['answer'];
    // Kapalıyken sunucu yalnız {"open": false} gönderir
    if (j['day'] == null) return const CaptainState();
    return CaptainState(
      open: j['open'] == true,
      day: j['day'] as String,
      played: _int(j['played']),
      length: _int(j['length']),
      firstCorrect: _int(j['first_correct']),
      answered: j['answered'] == true,
      solved: j['solved'] == true,
      firstWasCorrect: j['first_was_correct'] as bool?,
      question: q is Map<String, dynamic> ? CaptainQuestion.fromJson(q) : null,
      answer: a is Map<String, dynamic> ? CaptainAnswer.fromJson(a) : null,
    );
  }

  bool get finished => played >= length;
}

class CaptainCard {
  final CardTier tier;
  final int power;
  const CaptainCard(this.tier, this.power);
  factory CaptainCard.fromJson(Map<String, dynamic> j) => CaptainCard(CardTier.fromCode(j['tier'] as String), _int(j['power']));
}

class CaptainQuestion {
  final String theme;
  final CardPosition position;
  final int energy;
  final bool amLead;
  final List<CaptainCard> hand;
  final CaptainCard opponent;
  final MatchTactic opponentTactic;
  final Map<MatchTactic, int> costs;

  const CaptainQuestion({
    required this.theme,
    required this.position,
    required this.energy,
    required this.amLead,
    required this.hand,
    required this.opponent,
    required this.opponentTactic,
    required this.costs,
  });

  factory CaptainQuestion.fromJson(Map<String, dynamic> j) {
    final o = j['opponent'] as Map<String, dynamic>;
    final c = j['costs'] as Map<String, dynamic>;
    return CaptainQuestion(
      // Turnuva sorusunda konu, hafta bitene kadar gönderilmez (105)
      theme: j['theme'] as String? ?? '',
      position: CardPosition.fromCode(j['position'] as String),
      energy: _int(j['energy']),
      amLead: j['am_lead'] == true,
      hand: [for (final h in (j['hand'] as List).cast<Map<String, dynamic>>()) CaptainCard.fromJson(h)],
      opponent: CaptainCard.fromJson(o),
      opponentTactic: MatchTactic.fromCode(o['tactic'] as String),
      costs: {for (final t in MatchTactic.values) t: _int(c[t.code] ?? t.cost)},
    );
  }

  bool affordable(MatchTactic t) => costs[t]! <= energy;

  /// İsteğe bağlı ipucu; uygulamanın tanımadığı yeni konuda null
  String? get hint => switch (theme) {
    'press_breaks_wall' => 'Rakibin bonusunu silen taktiği düşün.'.tr,
    'counter_catches_press' => 'Pres yapan rakibin arkasında boşluk kalır.'.tr,
    'wall_stops_counter' => 'Kontrayı durduran taktiği düşün.'.tr,
    'legend_beats_power' => 'En güçlü kart her zaman kazanmaz. Kart türlerine bak.'.tr,
    'wall_when_defending' => 'Savunurken güçlenen taktiği düşün.'.tr,
    'press_raw_power' => 'Fark büyük. En yüksek bonusu veren taktiği düşün.'.tr,
    'save_the_draw' => 'Bu turu kazanamazsın. Kartları rakibe bırakmamayı dene.'.tr,
    'legend_duel' => 'Efsaneye karşı yalnız efsane yarışır; sonra toplam güce bakılır.'.tr,
    _ => null,
  };

  /// Doğru yanıttan sonra öğretilen kural
  String? get lesson => switch (theme) {
    'press_breaks_wall' => 'Yüksek Pres duvarı kırar: rakibin bonusu silinir, sen +9 alırsın.'.tr,
    'counter_catches_press' => 'Kontra Atak presi yakalar: rakibin bonusu silinir, sen +13 alırsın.'.tr,
    'wall_stops_counter' => 'Savunma Duvarı kontrayı durdurur: rakibin bonusu silinir. Savunurken +6, turu açarken +2 alırsın.'.tr,
    'legend_beats_power' => 'Efsane kart, efsane olmayan kartı güce bakılmadan yener.'.tr,
    'wall_when_defending' => 'Savunma Duvarı savunurken +6 verir; turu sen açarsan yalnız +2.'.tr,
    'press_raw_power' => 'Rakip taktik kullanmayınca en yüksek bonusu Yüksek Pres verir: +9.'.tr,
    'save_the_draw' => 'Beraberlikte kartlar masada kalır; sonraki turu kazanan hepsini alır.'.tr,
    'legend_duel' => 'İki efsane karşılaşınca toplam güç belirler.'.tr,
    _ => null,
  };

  /// Sonucun nedeni: hesap, ardından kural ya da eksik kalan şey.
  (String, String?) explain(CaptainAnswer a) {
    final sum = 'Sen {a} + {b} = {x}. Rakip {c} + {d} = {y}.'.trArgs({
      'a': a.myPower, 'b': a.myBonus, 'x': a.myPower + a.myBonus,
      'c': a.opponentPower, 'd': a.opponentBonus, 'y': a.opponentPower + a.opponentBonus,
    });
    if (a.correct) return (sum, lesson);
    if (opponent.tier == CardTier.legend && hand[a.card].tier != CardTier.legend) {
      return (sum, 'Efsane kart, efsane olmayan kartı güce bakılmadan yener.'.tr);
    }
    if (a.result == 0) return (sum, 'Berabere kaldın, ama kazandıran bir hamle var.'.tr);
    if (!a.tactic.isNone && a.myBonus == 0) {
      return (sum, 'Rakibin {r} taktiği, {t} bonusunu sildi.'.trArgs({'r': opponentTactic.label, 't': a.tactic.label}));
    }
    return (sum, 'Toplam gücün rakibi geçemedi.'.tr);
  }
}

class CaptainAnswer {
  final int card;
  final MatchTactic tactic;
  final bool correct;

  /// Bu yanıt günün İLK yanıtı olarak kaydedildi
  final bool first;

  /// 1 kazandı, 0 berabere, -1 kaybetti
  final int result;
  final int myPower;
  final int myBonus;
  final int opponentPower;
  final int opponentBonus;

  const CaptainAnswer({
    required this.card,
    required this.tactic,
    required this.correct,
    required this.first,
    required this.result,
    required this.myPower,
    required this.myBonus,
    required this.opponentPower,
    required this.opponentBonus,
  });

  factory CaptainAnswer.fromJson(Map<String, dynamic> j) => CaptainAnswer(
    card: _int(j['card']),
    tactic: MatchTactic.fromCode(j['tactic'] as String),
    correct: j['correct'] == true,
    first: j['first'] == true,
    result: _int(j['result']),
    myPower: _int(j['my_power']),
    myBonus: _int(j['my_bonus']),
    opponentPower: _int(j['opp_power']),
    opponentBonus: _int(j['opp_bonus']),
  );
}
