import 'dart:math' as math;
import 'package:shared_models/shared_models.dart';

/// Sabit alıştırmalar; gerçek PvP sonucunu veya ödüllerini asla belirlemez.
/// Taktik bonusları 021_tactics.sql, maliyetler öğretici sürüm 7 ile aynı.
class AcademyCard {
  final String name;
  final CardPosition position;
  final CardTier tier;
  final int power;
  final int chemistry;

  const AcademyCard(this.name, this.position, this.tier, this.power, [this.chemistry = 0]);
  int get effectivePower => power + chemistry;
}

class AcademyLesson {
  final String title;
  final String instruction;
  final CardPosition position;
  final AcademyCard rival;
  final List<AcademyCard> hand;
  final MatchTactic rivalTactic;
  final MatchTactic expectedTactic;
  final bool lead;
  final bool choosePosition;
  final CardDuelResult expectedResult;

  const AcademyLesson({
    required this.title,
    required this.instruction,
    required this.position,
    required this.rival,
    required this.hand,
    this.rivalTactic = MatchTactic.none,
    this.expectedTactic = MatchTactic.none,
    this.lead = true,
    this.choosePosition = false,
    this.expectedResult = CardDuelResult.win,
  });

  static int cost(MatchTactic tactic) =>
      tactic == MatchTactic.defensiveWall ? 2 : tactic.cost;

  static int bonus(MatchTactic mine, MatchTactic theirs, bool lead) => switch (mine) {
    MatchTactic.none => 0,
    MatchTactic.highPress => theirs == MatchTactic.counterAttack ? 0 : 9,
    MatchTactic.counterAttack => theirs == MatchTactic.defensiveWall ? 0 : theirs == MatchTactic.highPress ? 13 : 2,
    MatchTactic.defensiveWall => theirs == MatchTactic.highPress ? 0 : lead ? 2 : 6,
  };

  static int nextEnergy(int energy, MatchTactic tactic) {
    final price = cost(tactic);
    if (energy < price) throw ArgumentError('Insufficient practice energy');
    return math.min(5, energy - price + 1);
  }

  int myPower(AcademyCard card, MatchTactic tactic) =>
      card.effectivePower + bonus(tactic, rivalTactic, lead);

  int get rivalPower => rival.effectivePower + bonus(rivalTactic, expectedTactic, !lead);

  int opponentPower(MatchTactic tactic) =>
      rival.effectivePower + bonus(rivalTactic, tactic, !lead);

  CardDuelResult resolve(AcademyCard card, MatchTactic tactic) {
    if (card.position != position) throw ArgumentError('Wrong practice position');
    return compareCards(
      aTier: card.tier, aPower: myPower(card, tactic),
      bTier: rival.tier, bPower: opponentPower(tactic),
    );
  }

  bool succeeds(AcademyCard card, MatchTactic tactic) =>
      card.position == position && tactic == expectedTactic &&
      resolve(card, tactic) == expectedResult;

  static int energyAt(int index) {
    var energy = 2;
    for (var i = 0; i < index && i < lessons.length; i++) {
      energy = nextEnergy(energy, lessons[i].expectedTactic);
    }
    return energy;
  }

  static const lessons = [
    AcademyLesson(
      title: 'MEVKİ VE KİMYA',
      instruction: 'İlk mevkini sen seç: defans. 72 güce +4 kimya eklenen kart, 74 gücündeki rakibi geçebilir. Kartı seçip KARTI OYNA düğmesine bas.',
      position: CardPosition.defender, choosePosition: true,
      rival: AcademyCard('Rakip A', CardPosition.defender, CardTier.silver, 74),
      hand: [
        AcademyCard('Kaptan A', CardPosition.defender, CardTier.silver, 72, 4),
        AcademyCard('Kaptan B', CardPosition.defender, CardTier.bronze, 70),
        AcademyCard('Kaptan C', CardPosition.forward, CardTier.gold, 85),
      ],
    ),
    AcademyLesson(
      title: 'YÜKSEK PRES',
      instruction: 'İlk turdan sonra 3 enerjin var. Bu alıştırmada rakibin Duvar seçeceğini biliyorsun. Pres duvarı kırar ve sana +9 güç verir. Normal maçta rakibin taktiği gizlidir.',
      position: CardPosition.midfielder,
      rival: AcademyCard('Rakip B', CardPosition.midfielder, CardTier.gold, 80),
      rivalTactic: MatchTactic.defensiveWall, expectedTactic: MatchTactic.highPress,
      hand: [
        AcademyCard('Kaptan D', CardPosition.midfielder, CardTier.silver, 75),
        AcademyCard('Kaptan E', CardPosition.midfielder, CardTier.bronze, 65),
      ],
    ),
    AcademyLesson(
      title: 'ENERJİ BİRİKTİR',
      instruction: 'Pres için 3 enerji harcadın. Tur bitince +1 enerji geldi. Bu kez güçlü kartınla taktik kullanmadan kazan ve bir sonraki tur için enerji biriktir.',
      position: CardPosition.forward,
      rival: AcademyCard('Rakip C', CardPosition.forward, CardTier.silver, 74),
      hand: [
        AcademyCard('Kaptan F', CardPosition.forward, CardTier.gold, 79),
        AcademyCard('Kaptan G', CardPosition.forward, CardTier.bronze, 69),
      ],
    ),
    AcademyLesson(
      title: 'KONTRA ATAK',
      instruction: 'Rakip Pres uygulayacak. 2 enerjiye Kontra seç: Pres bonusu sıfırlanır, sen +13 güç alırsın. Rakip taktik kullanmazsa Kontra yalnızca +2 verir.',
      position: CardPosition.defender, lead: false,
      rival: AcademyCard('Rakip D', CardPosition.defender, CardTier.gold, 80),
      rivalTactic: MatchTactic.highPress, expectedTactic: MatchTactic.counterAttack,
      hand: [
        AcademyCard('Kaptan H', CardPosition.defender, CardTier.silver, 71),
        AcademyCard('Kaptan I', CardPosition.defender, CardTier.bronze, 65),
      ],
    ),
    AcademyLesson(
      title: 'KARTLARIN DEĞERİ',
      instruction: 'Her tur en nadir kartı harcamak zorunda değilsin. Efsane dışında güç belirleyicidir. Daha güçlü kartı taktik harcamadan kullan.',
      position: CardPosition.goalkeeper,
      rival: AcademyCard('Rakip E', CardPosition.goalkeeper, CardTier.gold, 75),
      hand: [
        AcademyCard('Kaptan J', CardPosition.goalkeeper, CardTier.silver, 78),
        AcademyCard('Kaptan K', CardPosition.goalkeeper, CardTier.gold, 73),
      ],
    ),
    AcademyLesson(
      title: 'SAVUNMA DUVARI',
      instruction: 'Rakip Kontra kullanacak. Duvar, Kontra bonusunu sıfırlar; turu rakip açtığı için sana +6 güç verir. Turu sen açarsan +2 verir. Pres duvarı kırar.',
      position: CardPosition.midfielder, lead: false,
      rival: AcademyCard('Rakip F', CardPosition.midfielder, CardTier.gold, 77),
      rivalTactic: MatchTactic.counterAttack, expectedTactic: MatchTactic.defensiveWall,
      hand: [
        AcademyCard('Kaptan L', CardPosition.midfielder, CardTier.silver, 73),
        AcademyCard('Kaptan M', CardPosition.midfielder, CardTier.bronze, 66),
      ],
    ),
    AcademyLesson(
      title: 'EFSANE KART',
      instruction: 'Efsane kartlar, Efsane olmayan kartları güç farkından bağımsız yener. İki Efsane karşılaşırsa toplam güç belirler. Bu özel kuralı şimdi dene.',
      position: CardPosition.forward,
      rival: AcademyCard('Rakip G', CardPosition.forward, CardTier.gold, 90),
      hand: [
        AcademyCard('Kaptan N', CardPosition.forward, CardTier.legend, 68),
        AcademyCard('Kaptan O', CardPosition.forward, CardTier.gold, 86),
      ],
    ),
    AcademyLesson(
      title: 'BERABERLİK',
      instruction: 'Bu tur eşit güçte kartı taktik kullanmadan oyna. Beraberlikte kartlar masada kalır; sonraki turu kazanan biriken kartları alır.',
      position: CardPosition.defender, expectedResult: CardDuelResult.draw,
      rival: AcademyCard('Rakip H', CardPosition.defender, CardTier.silver, 76),
      hand: [
        AcademyCard('Kaptan P', CardPosition.defender, CardTier.silver, 76),
        AcademyCard('Kaptan R', CardPosition.defender, CardTier.silver, 72),
      ],
    ),
  ];
}
