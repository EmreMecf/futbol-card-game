import 'package:shared_models/shared_models.dart';

import '../../core/di/injection.dart';
import '../../core/l10n/app_language.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/result.dart';

/// Kırılma anında elde bulunan bir kart
class TurningCard {
  final String id;
  final String name;
  final String? slug;
  final CardTier tier;
  final int power;
  const TurningCard({required this.id, required this.name, this.slug, required this.tier, required this.power});
}

/// Bir kart + taktik denemesinin sonucu. Hesabı sunucu yapar.
class TurningOption {
  final String cardId;
  final MatchTactic tactic;
  final int myTotal;
  final int opponentTotal;

  /// 1 kazanır, 0 berabere, -1 kaybeder
  final int result;
  const TurningOption(this.cardId, this.tactic, this.myTotal, this.opponentTotal, this.result);
}

/// MAÇIN KIRILMA ANI (097). Biten maçtan tek tur; yalnız okunur.
class TurningPoint {
  final int round;
  final int atStake;
  final int result;
  final int energy;
  final bool canWin;
  final CardPosition position;
  final String myCardId;
  final MatchTactic myTactic;
  final int myBonus;
  final TurningCard opponent;
  final MatchTactic opponentTactic;
  final List<TurningCard> cards;
  final List<TurningOption> options;

  const TurningPoint({
    required this.round,
    required this.atStake,
    required this.result,
    required this.energy,
    required this.canWin,
    required this.position,
    required this.myCardId,
    required this.myTactic,
    required this.myBonus,
    required this.opponent,
    required this.opponentTactic,
    required this.cards,
    required this.options,
  });

  factory TurningPoint.fromJson(Map<String, dynamic> j) {
    int n(Object? v) => (v as num).toInt();
    final mine = j['mine'] as Map<String, dynamic>;
    final opp = j['opponent'] as Map<String, dynamic>;
    TurningCard card(Map<String, dynamic> c, String id) => TurningCard(
      id: id,
      name: c['name'] as String,
      slug: c['slug'] as String?,
      tier: CardTier.fromCode(c['tier'] as String),
      power: n(c['power']),
    );
    return TurningPoint(
      round: n(j['round']),
      atStake: n(j['at_stake']),
      result: n(j['result']),
      energy: n(j['energy']),
      canWin: j['can_win'] == true,
      position: CardPosition.fromCode(j['position'] as String),
      myCardId: mine['card'] as String,
      myTactic: MatchTactic.fromCode(mine['tactic'] as String),
      myBonus: n(mine['bonus']),
      opponent: card(opp, ''),
      opponentTactic: MatchTactic.fromCode(opp['tactic'] as String),
      cards: [
        for (final c in (j['cards'] as List).cast<Map<String, dynamic>>()) card(c, c['id'] as String),
      ],
      options: [
        for (final o in (j['options'] as List).cast<Map<String, dynamic>>())
          TurningOption(
            o['card'] as String,
            MatchTactic.fromCode(o['tactic'] as String),
            n(o['my_total']),
            n(o['opponent_total']),
            n(o['result']),
          ),
      ],
    );
  }

  TurningCard get myCard => cards.firstWhere((c) => c.id == myCardId);

  TurningOption? option(String cardId, MatchTactic tactic) {
    for (final o in options) {
      if (o.cardId == cardId && o.tactic == tactic) return o;
    }
    return null;
  }

  /// Efsane, efsane olmayan kartı güce bakılmadan yener
  bool legendDecides(TurningCard mine) => (mine.tier == CardTier.legend) != (opponent.tier == CardTier.legend);

  /// Tam iki kısa cümle: ne oldu, neden.
  (String, String) get explanation {
    final args = {'n': round, 'k': atStake};
    final what = switch (result) {
      1 => '{n}. turda masadaki {k} kartı sen aldın.'.trArgs(args),
      0 => '{n}. tur berabere bitti; {k} kart masada kaldı.'.trArgs(args),
      _ => '{n}. turda masadaki {k} kartı rakibin aldı.'.trArgs(args),
    };
    final String why;
    if (result < 1) {
      why = canWin
          ? 'Elindeki başka bir hamle bu turu kazandırırdı.'.tr
          : 'Elindeki hiçbir hamle bu turu kazandırmazdı.'.tr;
    } else if (legendDecides(myCard)) {
      why = 'Efsane kartın güce bakılmadan kazandı.'.tr;
    } else if (myCard.power <= opponent.power) {
      why = 'Farkı {t} taktiğin yarattı.'.trArgs({'t': myTactic.label});
    } else {
      why = 'Kartın rakibin kartından daha güçlüydü.'.tr;
    }
    return (what, why);
  }
}

/// Kapalıysa, kayıt yetersizse, sunucu eskiyse ya da bağlantı yoksa null:
/// panel hiç çizilmez.
Future<TurningPoint?> fetchTurningPoint(String matchId) async {
  if (!getIt.isRegistered<ApiClient>()) return null;
  final r = await Result.guard(() async {
    final j = (await getIt<ApiClient>().get('/match/$matchId/turning-point'))['turning_point'];
    return j is Map<String, dynamic> ? TurningPoint.fromJson(j) : null;
  });
  return r.dataOrNull;
}

/// Oyuncu en az bir başka hamle denedi (oyuncuya bağlanmayan günlük sayaç)
Future<void> reportTurningPointTried(String matchId) async {
  if (!getIt.isRegistered<ApiClient>()) return;
  await Result.guard(() => getIt<ApiClient>().post('/match/$matchId/turning-point/tried'));
}
