import 'package:flutter_test/flutter_test.dart';
import 'package:futbol_card/features/onboarding/academy_lesson.dart';
import 'package:futbol_card/core/l10n/app_language.dart';
import 'package:futbol_card/core/l10n/academy_guide.dart';
import 'package:futbol_card/features/onboarding/academy_progress.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('every lesson has a valid, affordable answer and energy is conserved', () {
    var energy = 2;
    for (final lesson in AcademyLesson.lessons) {
      expect(AcademyLesson.cost(lesson.expectedTactic), lessThanOrEqualTo(energy));
      expect(lesson.hand.where((c) => lesson.succeeds(c, lesson.expectedTactic)), isNotEmpty);
      energy = AcademyLesson.nextEnergy(energy, lesson.expectedTactic);
      expect(energy, inInclusiveRange(0, 5));
    }
  });

  test('version 7 tactic counter and lead bonuses match SQL', () {
    expect(AcademyLesson.bonus(MatchTactic.highPress, MatchTactic.counterAttack, true), 0);
    expect(AcademyLesson.bonus(MatchTactic.counterAttack, MatchTactic.highPress, false), 13);
    expect(AcademyLesson.bonus(MatchTactic.defensiveWall, MatchTactic.counterAttack, false), 6);
    expect(AcademyLesson.bonus(MatchTactic.defensiveWall, MatchTactic.none, true), 2);
    expect(AcademyLesson.bonus(MatchTactic.defensiveWall, MatchTactic.highPress, false), 0);
    expect(AcademyLesson.cost(MatchTactic.defensiveWall), 2);
    expect(AcademyLesson.nextEnergy(5, MatchTactic.none), 5);
    expect(() => AcademyLesson.nextEnergy(1, MatchTactic.highPress), throwsArgumentError);
  });

  test('wrong position is rejected and draw is taught', () {
    final first = AcademyLesson.lessons.first;
    expect(first.succeeds(first.hand.last, MatchTactic.none), isFalse);
    expect(() => first.resolve(first.hand.last, MatchTactic.none), throwsArgumentError);
    final last = AcademyLesson.lessons[AcademyLesson.lessons.length - 2];
    expect(last.resolve(last.hand.first, MatchTactic.none), CardDuelResult.draw);
  });

  test('all scenario copy has translations; final move accepts own tactic', () {
    for (final lesson in AcademyLesson.lessons) {
      expect(hasEnglish(lesson.title), isTrue);
      expect(hasEnglish(lesson.instruction), isTrue);
    }
    final finalLesson = AcademyLesson.lessons.last;
    expect(finalLesson.succeeds(finalLesson.hand.first, MatchTactic.none), isTrue);
    expect(finalLesson.succeeds(finalLesson.hand.first, MatchTactic.counterAttack), isTrue);
  });

  test('all guide actions are localized and total checkpoints match SQL', () {
    expect(AcademyProgress.lastStep, 17);
    for (final guide in AcademyGuide.modules) {
      expect(guide.actions, hasLength(2));
      for (final text in [guide.title, guide.intro, guide.success, ...guide.actions]) {
        expect(hasEnglish(text), isTrue);
      }
    }
  });

  test('progress persists per account; old users are not enrolled', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await AcademyProgress.pending('old'), isFalse);
    await AcademyProgress.enroll('new');
    expect(await AcademyProgress.pending('new'), isTrue);
    await AcademyProgress.save('new', 3);
    await AcademyProgress.enroll('new');
    expect(await AcademyProgress.read('new'), 3);
    await AcademyProgress.save('new', 1);
    expect(await AcademyProgress.read('new'), 3);
    await AcademyProgress.save('new', AcademyProgress.lastStep);
    expect(await AcademyProgress.read('new'), 17);
    await AcademyProgress.save('new', AcademyProgress.done);
    await AcademyProgress.save('new', 5);
    expect(await AcademyProgress.pending('new'), isFalse);
    expect(await AcademyProgress.read('old'), isNull);
  });
}
