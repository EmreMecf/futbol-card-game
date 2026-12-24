import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/auth/session_manager.dart';
import '../../../core/di/injection.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/l10n/academy_guide.dart';
import '../../../features/onboarding/academy_lesson.dart';
import '../../../features/onboarding/academy_progress.dart';
import '../../ui_v21.dart';

/// V21 Kaptan Akademisi: risksiz, deterministik kart alıştırmaları.
/// Gerçek bot maçları mevcut 042 öğretici üzerinden oynanır.
class V21AcademyScreen extends StatefulWidget {
  const V21AcademyScreen({super.key, this.replay = false});
  final bool replay;

  @override
  State<V21AcademyScreen> createState() => _V21AcademyScreenState();
}

class _V21AcademyScreenState extends State<V21AcademyScreen> with WidgetsBindingObserver {
  final _scroll = ScrollController();
  final _duel = GlobalKey();

  /// 095: kısa akademi (sunucu anahtarı). Kapalıyken 1.0.1 ekranı aynen çalışır.
  bool _short = false;

  /// Kısa akademi: dört dersten sonraki ipucusuz hamle sayfası
  bool _free = false;

  /// Ayarlar'dan açılıp kaldığı dersten sürdürülüyor: ilerleme kaydedilir.
  bool _resumed = false;
  int? _resumeStep;
  int? _pausedStep;
  bool get _saving => !widget.replay || _resumed;
  int? _step;
  bool _welcome = true;
  int _guideAction = 0;
  bool _busy = false;
  CardPosition? _position;
  AcademyCard? _card;
  MatchTactic _tactic = MatchTactic.none;
  CardDuelResult? _result;
  bool _correct = false;
  String? _hint;
  String? _userId;

  @override
  void initState() {
    super.initState();
    _userId = getIt<SessionManager>().userId;
    WidgetsBinding.instance.addObserver(this);
    _restore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    super.dispose();
  }

  /// Uygulama ders ortasında arka plana alındı: "ara verdi" (atlama değildir).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused && state != AppLifecycleState.hidden) return;
    final step = _step;
    if (!_saving || _busy || _welcome || step == null || step >= AcademyProgress.lastStep || _pausedStep == step) return;
    _pausedStep = step;
    AcademyProgress.record(_userId, AcademyEvent.paused, step);
  }

  Future<void> _restore() async {
    final state = await AcademyProgress.load(_userId);
    final saved = widget.replay ? null : state.step;
    if (!mounted) return;
    setState(() {
      _short = state.short;
      final step = state.step ?? 0;
      _resumeStep = step > 0 && step < AcademyProgress.lastStep ? step : null;
      _free = _short && !widget.replay && step == AcademyLesson.coreCount && state.freeMove;
      _step = (saved == null || saved < 0 || saved > AcademyProgress.lastStep) ? 0 : saved;
      _welcome = _step == 0;
    });
  }

  Future<void> _advance() async {
    if (_busy || !_correct) return;
    setState(() => _busy = true);
    final next = _step! + 1;
    final free = _short && !_free && next == AcademyLesson.coreCount;
    if (_saving) {
      if (free) await AcademyProgress.setFreeMove(_userId, true);
      await AcademyProgress.save(_userId, next);
      if (next == AcademyProgress.lastStep) await AcademyProgress.record(_userId, AcademyEvent.completed, next);
    }
    if (!mounted) return;
    setState(() {
      _step = next;
      _free = free;
      _guideAction = 0;
      _position = null;
      _card = null;
      _tactic = MatchTactic.none;
      _result = null;
      _correct = false;
      _hint = null;
      _busy = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _leave(String route, {AcademyEvent reason = AcademyEvent.completed}) async {
    if (_busy) return;
    setState(() => _busy = true);
    if (_saving) {
      await AcademyProgress.record(_userId, reason, _step!, exit: true);
      // Kısa akademide adım korunur: kalan dersler Ayarlar'dan sürdürülür.
      if (!_short) await AcademyProgress.save(_userId, AcademyProgress.done);
    }
    if (!mounted) return;
    context.go(route);
  }

  /// Kısa akademi: dört dersi bitirmiş oyuncunun ayrılması atlama sayılmaz.
  Future<void> _exitShort() => widget.replay && context.canPop()
      ? Future.sync(context.pop)
      : _leave(AppRoutes.home, reason: AcademyEvent.coreCompleted);

  Widget _exitLink() {
    final past = _short && (widget.replay || _step! >= AcademyLesson.coreCount);
    return TextButton(
      onPressed: past ? _exitShort : _skip,
      child: Text(past ? 'AKADEMİDEN ÇIK'.tr : 'ATLA'.tr, style: V21Type.label(13, color: V21Colors.textMuted)),
    );
  }

  /// Bir sayfayı baştan açar (katalog, kaldığı ders, serbest hamleden sonrası).
  void _open(int step, {bool resume = false}) {
    if (widget.replay && !resume) AcademyProgress.record(_userId, AcademyEvent.replayed, step);
    setState(() {
      _resumed = resume;
      _step = step;
      _free = false;
      _welcome = false;
      _guideAction = 0;
      _position = null;
    });
    _retry();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _continueLessons() {
    AcademyProgress.setFreeMove(_userId, false);
    _open(AcademyLesson.coreCount, resume: _saving);
  }

  Future<void> _skip() async {
    final confirmed = await V21GameDialog.show<bool>(
      context,
      title: 'EĞİTİMİ ATLA?'.tr,
      subtitle: 'KAPTAN AKADEMİSİ'.tr,
      message: 'Akademiyi daha sonra Ayarlar ekranından tekrar açabilirsin.'.tr,
      actions: [
        V21DialogAction('VAZGEÇ'.tr, tone: V21ButtonTone.blue, result: false),
        V21DialogAction('ATLA'.tr, tone: V21ButtonTone.purple, result: true),
      ],
    );
    if (confirmed == true && mounted) await _leave(AppRoutes.home, reason: AcademyEvent.skipped);
  }

  void _play(AcademyLesson lesson, int energy) {
    final card = _card;
    if (card == null || _result != null) return;
    if (AcademyLesson.cost(_tactic) > energy) return;
    setState(() {
      _result = lesson.resolve(card, _tactic);
      _correct = _free || lesson.succeeds(card, _tactic);
      _hint = null;
    });
    if (!_short) return;
    if (_free && _saving) {
      AcademyProgress.record(_userId, AcademyEvent.freeMove, _step!);
      AcademyProgress.record(_userId, AcademyEvent.coreCompleted, _step!);
    }
    // Düğme altta sabit; sonuç satırları görünür alana getirilir.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _duel.currentContext;
      if (!mounted || target == null) return;
      final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      Scrollable.ensureVisible(target, alignment: 1, duration: still ? Duration.zero : const Duration(milliseconds: 250));
    });
  }

  /// Yanlış hamlenin NEDENİ (oyuncu genel bir uyarıyla takılıp kalıyordu):
  /// önce taktik hedefi, sonra güç karşılaştırması.
  String _whyFailed(AcademyLesson lesson) {
    final card = _card;
    if (card == null) return 'Bir kart seç ve KARTI OYNA düğmesine bas.'.tr;
    if (!lesson.freeTactic && _tactic != lesson.expectedTactic) {
      return lesson.expectedTactic.isNone
          ? 'Bu alıştırmada taktik seçme: taktiği kaldırıp yalnız kartı oyna. Kart veya enerji kaybetmezsin.'.tr
          // dart format off
          : 'Bu alıştırmada {t} taktiğini seç. Kart veya enerji kaybetmezsin.'.trArgs({'t': lesson.expectedTactic.label});
          // dart format on
    }
    final mine = lesson.myPower(card, _tactic);
    final theirs = lesson.opponentPower(_tactic);
    if (lesson.expectedResult == CardDuelResult.draw) {
      // dart format off
      return 'Kartının gücü {a}, rakibin {b}. Beraberlik için rakiple eşit güçte kartı seç.'.trArgs({'a': mine, 'b': theirs});
      // dart format on
    }
    // dart format off
    return 'Kartının gücü {a}, rakibin {b}: rakibi geçemedin. Elindeki daha güçlü kartı seç.'.trArgs({'a': mine, 'b': theirs});
    // dart format on
  }

  void _retry() => setState(() {
    _correct = false;
    _card = null;
    _tactic = MatchTactic.none;
    _result = null;
    _hint = null;
  });

  Widget _coach(String title, String message) => V21GamePanel(
    scale: 1,
    radius: 16,
    padding: const EdgeInsets.all(12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const V21MascotHead(size: 62),
        const SizedBox(width: 10),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: V21Type.title(22, color: V21Colors.goldTop)),
            const SizedBox(height: 4),
            Text(message, style: V21Type.label(14, color: Colors.white, weight: FontWeight.w700, height: 1.4)),
          ],
        )),
      ],
    ),
  );

  Widget _player(AcademyCard card, {bool selected = false, VoidCallback? onTap, double width = 90}) =>
      V21PlayerCard(
        name: card.name.tr,
        position: card.position,
        tier: card.tier,
        power: card.power,
        width: width,
        selected: selected,
        onTap: onTap,
      );

  Widget _welcomePage() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(height: 170, child: Image.asset(V21Assets.victoryMascot, fit: BoxFit.contain)),
      _coach('ARENA’YA HOŞ GELDİN!'.tr, 'Ben Efsane Kaptan. Başlangıç kadron hazır! Birkaç alıştırmada kartları, mevkileri, güçleri, enerjiyi ve taktikleri birlikte öğreneceğiz.'.tr),
      const SizedBox(height: 16),
      _coach('KADRON'.tr, 'Kadroda 1 kaleci, 4 defans, 4 orta saha ve 2 forvet bulunur. Aynı futbolcuyu iki kez kullanamazsın.'.tr),
      const SizedBox(height: 16),
      V21GameButton(label: 'BAŞLAYALIM'.tr, size: V21ButtonSize.large, onPressed: () {
        if (widget.replay) AcademyProgress.record(_userId, AcademyEvent.replayed, 0);
        setState(() => _welcome = false);
      }),
      _exitLink(),
    ],
  );

  /// Kısa akademi, Ayarlar'dan açılış: dokuz alıştırma ve sekiz rehber.
  Widget _cataloguePage() {
    Widget entry(String title, int step) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: V21GameButton(
        key: ValueKey('academy-entry-$step'),
        label: title,
        tone: V21ButtonTone.purple,
        size: V21ButtonSize.medium,
        onPressed: () => _open(step),
      ),
    );
    const lessons = AcademyLesson.lessons;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _coach('DERSLER VE REHBERLER'.tr, 'İstediğin alıştırmayı ya da rehberi aç. Tekrar oynamak ilerlemeni değiştirmez.'.tr),
        const SizedBox(height: 12),
        if (_resumeStep != null) ...[
          V21GameButton(label: 'KALDIĞIN YERDEN DEVAM ET'.tr, onPressed: () => _open(_resumeStep!, resume: true)),
          const SizedBox(height: 12),
        ],
        for (var i = 0; i < lessons.length; i++) entry('${i + 1}. ${lessons[i].title.tr}', i),
        const SizedBox(height: 8),
        for (var i = 0; i < AcademyGuide.modules.length; i++) entry(AcademyGuide.modules[i].title.tr, lessons.length + i),
        _exitLink(),
      ],
    );
  }

  AcademyLesson get _lesson => _free ? AcademyLesson.freeMove : AcademyLesson.lessons[_step!];
  int get _energy => _free ? AcademyLesson.freeMoveEnergy : AcademyLesson.energyAt(_step!);

  /// Dersin hedefi; turun sonucundan ayrı gösterilir.
  String _goal(AcademyLesson lesson) {
    if (_free) return 'Kendi hamleni dene'.tr;
    if (lesson.expectedResult == CardDuelResult.draw) return 'Taktik seçmeden berabere kal'.tr;
    if (lesson.freeTactic) return 'Turu kazan'.tr;
    if (lesson.expectedTactic.isNone) return 'Taktik seçmeden turu kazan'.tr;
    return '{t} taktiğiyle turu kazan'.trArgs({'t': lesson.expectedTactic.label});
  }

  Widget _outcomeRow(String label, String value, Color color) => MergeSemantics(
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: V21Type.label(13, color: Colors.white, weight: FontWeight.w700)),
        const SizedBox(width: 8),
        Flexible(child: Text(value, textAlign: TextAlign.end, style: V21Type.title(18, color: color))),
      ],
    ),
  );

  /// Kısa akademi: ana düğme listenin altında kaybolmasın diye sabit çubukta
  /// durur. Liste çubuğun üstünde biter, kartlar örtülmez.
  Widget _actionBar() {
    final lesson = _lesson;
    final result = _result;
    return Container(
      key: const Key('academy-action-bar'),
      color: V21Colors.inkDeep,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_hint != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Semantics(liveRegion: true, child: Text(_hint!, textAlign: TextAlign.center, style: V21Type.label(13, color: V21Colors.goldTop))),
            ),
          if (result == null)
            V21GameButton(
              label: 'KARTI OYNA'.tr,
              status: _card == null ? V21ButtonStatus.disabled : V21ButtonStatus.normal,
              onPressed: () => _play(lesson, _energy),
            )
          else if (_free) ...[
            V21GameButton(
              label: 'BOTLA DENE'.tr,
              size: V21ButtonSize.medium,
              onPressed: () => _leave('${AppRoutes.matchmaking}?academy=1', reason: AcademyEvent.botMatch),
            ),
            const SizedBox(height: 8),
            V21GameButton(label: 'DERSLERE DEVAM ET'.tr, tone: V21ButtonTone.blue, size: V21ButtonSize.medium, onPressed: _busy ? null : _continueLessons),
          ] else if (_correct)
            V21GameButton(label: 'SONRAKİ'.tr, onPressed: _advance, status: _busy ? V21ButtonStatus.loading : V21ButtonStatus.normal)
          else
            V21GameButton(label: 'TEKRAR DENE'.tr, tone: V21ButtonTone.blue, onPressed: _retry),
        ],
      ),
    );
  }

  Widget _lessonPage(int index) {
    final lesson = _lesson;
    final energy = _energy;
    final total = _short && index < AcademyLesson.coreCount ? AcademyLesson.coreCount : AcademyLesson.lessons.length;
    // İlk derste yalnız "Taktik Yok": oyuncu turu taktikle kazanıp dersi geçemiyordu.
    final tacticsLocked = _short && !_free && index == 0;
    final last = !_free && index == AcademyLesson.lessons.length - 1;
    final positionReady = !lesson.choosePosition || _position == lesson.position;
    final result = _result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_free) Text('ALIŞTIRMA {n}/{total}'.trArgs({'n': index + 1, 'total': total}),
          textAlign: TextAlign.center, style: V21Type.title(20, color: V21Colors.goldTop)),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: _free ? 1 : index / total, color: V21Colors.goldTop, backgroundColor: const Color(0xFF3B2F66)),
        const SizedBox(height: 12),
        _coach(lesson.title.tr, lesson.instruction.tr),
        const SizedBox(height: 12),
        V21GamePanel(
          scale: 1, radius: 16, padding: const EdgeInsets.all(12),
          child: Column(children: [
            if (_short) ...[
              _outcomeRow('DERS HEDEFİ'.tr, _goal(lesson), V21Colors.goldTop),
              const SizedBox(height: 8),
            ],
            Text('ENERJİ {n}/5'.trArgs({'n': energy}), style: V21Type.title(18, color: V21Colors.goldTop)),
            const SizedBox(height: 6),
            V21EnergyBar(value: energy, max: 5, scale: 1.1),
            const SizedBox(height: 8),
            Text('Her tur +1 enerji, en fazla 5. Duvarın maliyeti bu öğretici sürümde 2 enerjidir.'.tr,
              textAlign: TextAlign.center, style: V21Type.label(12, color: V21Colors.textMuted)),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                children: [
                  const Positioned.fill(child: V21StadiumScene()),
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        Expanded(child: Column(
                          children: [
                            Text('RAKİP'.tr, style: V21Type.title(16)),
                            const SizedBox(height: 5),
                            if (result == null) const V21CardBack(width: 80)
                            else _player(lesson.rival, width: 80),
                          ],
                        )),
                        Text('VS', style: V21Type.title(22, color: V21Colors.goldTop)),
                        Expanded(child: Column(
                          children: [
                            Text('SEN'.tr, style: V21Type.title(16)),
                            const SizedBox(height: 5),
                            if (_card != null) _player(_card!, selected: true, width: 80)
                            else const SizedBox(width: 80, height: 114, child: Icon(Icons.arrow_upward_rounded, color: V21Colors.goldTop)),
                          ],
                        )),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (lesson.rivalTactic != MatchTactic.none && (!_free || result != null))
              Text(lesson.rivalTactic.label, style: V21Type.label(13, color: V21Colors.goldTop)),
            if (last && result == null)
              Text('MASADA {pot}'.trArgs({'pot': 2}), style: V21Type.title(16, color: V21Colors.goldTop)),
            if (result != null && _card != null) ...[
              const SizedBox(height: 8),
              Text('${lesson.myPower(_card!, _tactic)}  :  ${lesson.opponentPower(_tactic)}',
                style: V21Type.title(26, color: V21Colors.goldTop)),
              Text('{base} + {bonus} = {total}'.trArgs({'base': _card!.power, 'bonus': AcademyLesson.bonus(_tactic, lesson.rivalTactic, lesson.lead), 'total': lesson.myPower(_card!, _tactic)}),
                style: V21Type.label(13, color: V21Colors.goldTop)),
              if (_short) Column(key: _duel, children: [
                _outcomeRow('TUR SONUCU'.tr, switch (result) {
                  CardDuelResult.win => 'TURU KAZANDIN'.tr,
                  CardDuelResult.lose => 'TURU KAYBETTİN'.tr,
                  CardDuelResult.draw => 'BERABERLİK'.tr,
                }, switch (result) {
                  CardDuelResult.win => V21Colors.successText,
                  CardDuelResult.lose => V21Colors.danger,
                  CardDuelResult.draw => V21Colors.goldTop,
                }),
                _outcomeRow('DERS'.tr, _correct ? 'TAMAMLANDI'.tr : 'BİR DAHA DENE'.tr, _correct ? V21Colors.successText : V21Colors.goldTop),
                const SizedBox(height: 6),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _free
                        ? 'Kartının gücü {a}, rakibin {b}. Kısa eğitimi tamamladın!'.trArgs({'a': lesson.myPower(_card!, _tactic), 'b': lesson.opponentPower(_tactic)})
                        : _correct
                        ? 'Doğru hamle! Sonraki tur enerjin: {n}/5.'.trArgs({'n': AcademyLesson.nextEnergy(energy, _tactic)})
                        : _whyFailed(lesson),
                    textAlign: TextAlign.center,
                    style: V21Type.label(14, color: Colors.white, weight: FontWeight.w700, height: 1.4),
                  ),
                ),
              ]) else
                Text(switch (result) {
                CardDuelResult.win => 'TURU KAZANDIN'.tr,
                CardDuelResult.lose => 'TURU KAYBETTİN'.tr,
                CardDuelResult.draw => 'BERABERLİK'.tr,
              }, style: V21Type.title(20, color: _correct ? V21Colors.successText : V21Colors.danger)),
              if (_correct && last)
                Text('4 KART TOPLADIN!'.tr, style: V21Type.title(18, color: V21Colors.goldTop)),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        if (lesson.choosePosition && !positionReady) ...[
          Text('MEVKİ SEÇ'.tr, style: V21Type.title(18, color: V21Colors.goldTop)),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final p in CardPosition.values)
              ChoiceChip(label: Text(p.label), selected: false, onSelected: (_) => setState(() {
                if (p == lesson.position) {
                  _position = p;
                  _hint = null;
                } else {
                  _hint = 'Bu alıştırmada önce defans mevkisini seç.'.tr;
                }
              })),
          ]),
        ] else ...[
          Text('{p} KARTINI SEÇ'.trArgs({'p': V21Format.upper(lesson.position.label)}),
            style: V21Type.title(18, color: V21Colors.goldTop)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            for (final c in lesson.hand)
              Column(mainAxisSize: MainAxisSize.min, children: [
                Opacity(opacity: c.position == lesson.position ? 1 : .4,
                  child: _player(c, selected: identical(c, _card), onTap: result != null ? null : () {
                    setState(() {
                      if (c.position == lesson.position) {
                        _card = c;
                        _hint = null;
                      } else {
                        _hint = 'Bu kart doğru mevkide değil. Aydınlık kartlardan birini seç.'.tr;
                      }
                    });
                  })),
              ]),
          ]),
          const SizedBox(height: 12),
          Text('Taktiğini seç'.tr, style: V21Type.title(18, color: V21Colors.goldTop)),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in MatchTactic.values)
              ChoiceChip(
                key: ValueKey('academy-${t.code}'),
                label: Text('${t.label} · ${AcademyLesson.cost(t)}'),
                selected: _tactic == t,
                onSelected: result != null || (tacticsLocked && !t.isNone) || AcademyLesson.cost(t) > energy ? null : (_) => setState(() => _tactic = t),
              ),
          ]),
          if (tacticsLocked) Text('Taktikler ikinci derste açılır.'.tr, style: V21Type.label(13, color: V21Colors.textMuted)),
          if (!_tactic.isNone) Text(_tactic.hint, style: V21Type.label(13, color: V21Colors.textMuted)),
          const SizedBox(height: 14),
          if (_short) ...[
            if (_free && result != null)
              TextButton(onPressed: _retry, child: Text('TEKRAR DENE'.tr, style: V21Type.label(13, color: V21Colors.goldTop))),
          ] else if (result == null)
            V21GameButton(
              label: 'KARTI OYNA'.tr,
              status: _card == null ? V21ButtonStatus.disabled : V21ButtonStatus.normal,
              onPressed: () => _play(lesson, energy),
            )
          else if (_correct) ...[
            _coach('HARİKA!'.tr, 'Doğru hamle! Sonraki tur enerjin: {n}/5.'.trArgs({'n': AcademyLesson.nextEnergy(energy, _tactic)})),
            const SizedBox(height: 8),
            V21GameButton(label: 'SONRAKİ'.tr, onPressed: _advance, status: _busy ? V21ButtonStatus.loading : V21ButtonStatus.normal),
          ] else ...[
            _coach('BİR DAHA DENE'.tr, _whyFailed(lesson)),
            const SizedBox(height: 8),
            V21GameButton(label: 'TEKRAR DENE'.tr, tone: V21ButtonTone.blue, onPressed: _retry),
          ],
        ],
        if (_hint != null && !_short) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_hint!, style: V21Type.label(13, color: V21Colors.goldTop))),
        _exitLink(),
      ],
    );
  }


  void _guideTap() {
    if (_guideAction >= 2) return;
    setState(() {
      _guideAction++;
      _correct = _guideAction == 2;
    });
  }

  Widget _guidePage(int index) {
    final guide = AcademyGuide.modules[index];
    final sample = AcademyLesson.lessons.first.hand.first;
    final done = _guideAction == 2;
    final visual = switch (index) {
      0 => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        if (_guideAction == 0) _player(sample, width: 78),
        if (_guideAction == 0) const SizedBox(width: 8),
        _player(AcademyLesson.lessons[2].hand.first, width: 90, selected: _guideAction > 0),
      ]),
      1 => Column(children: [
        Text(_guideAction == 0 ? '1 GK · 4 DEF · 4 MID · 1 FWD' : '1 GK · 4 DEF · 4 MID · 2 FWD',
          style: V21Type.title(18, color: V21Colors.goldTop)),
        const SizedBox(height: 12),
        _player(AcademyLesson.lessons[2].hand.first, selected: _guideAction > 0),
      ]),
      2 => done
        ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _player(sample, width: 82),
            const SizedBox(width: 10),
            _player(AcademyLesson.lessons[2].hand.first, width: 82),
          ])
        : SizedBox(width: 130, child: V21ChestSlot(
            state: _guideAction == 0 ? V21ChestSlotState.sealed : V21ChestSlotState.ready,
            tier: 'silver', semanticsLabel: 'SANDIK'.tr,
            footer: _guideAction == 0 ? 'KİLİDİ AÇ'.tr : 'AÇ!'.tr,
            scale: 1.3, onTap: _guideTap,
          )),
      3 => Column(children: [
        _player(sample, selected: done),
        const SizedBox(height: 8),
        Text('SEVİYE {level}'.trArgs({'level': done ? 2 : 1}), style: V21Type.title(23, color: V21Colors.goldTop)),
        const SizedBox(height: 6),
        V21ProgressBar(value: done ? 0 : 1, height: 12),
      ]),
      4 => Column(children: [
        Icon(done ? Icons.check_circle_rounded : Icons.emoji_events_rounded, size: 68, color: V21Colors.goldTop),
        const SizedBox(height: 8),
        V21ProgressBar(value: _guideAction == 0 ? .5 : 1, height: 12),
      ]),
      5 => V21PlayerAvatar(seed: 'academy-demo', semanticsLabel: 'Avatar'.tr, size: 100, ringColor: done ? V21Colors.goldTop : V21Colors.textMuted, background: const Color(0xFF4B23A8)),
      6 => Icon(_guideAction == 0 ? Icons.emoji_events_rounded : Icons.people_alt_rounded, size: 86, color: V21Colors.goldTop),
      _ => Icon(_guideAction == 0 ? Icons.emoji_emotions_outlined : Icons.sentiment_very_satisfied_rounded, size: 86, color: V21Colors.goldTop),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('ARENA REHBERİ {n}/{total}'.trArgs({'n': index + 1, 'total': AcademyGuide.modules.length}), textAlign: TextAlign.center, style: V21Type.title(23, color: V21Colors.goldTop)),
        const SizedBox(height: 8),
        V21ProgressBar(value: index / AcademyGuide.modules.length, height: 10),
        const SizedBox(height: 12),
        _coach(guide.title.tr, guide.intro.tr),
        const SizedBox(height: 14),
        V21GamePanel(scale: 1, radius: 16, padding: const EdgeInsets.all(16),
          child: Column(children: [
            Text('ÖRNEK · GERÇEK İŞLEM DEĞİL'.tr, style: V21Type.label(12, color: V21Colors.textMuted)),
            const SizedBox(height: 16),
            AnimatedSwitcher(duration: const Duration(milliseconds: 200),
              child: KeyedSubtree(key: ValueKey('$index-$_guideAction'), child: visual)),
          ]),
        ),
        const SizedBox(height: 16),
        if (!done)
          V21GameButton(key: const Key('academy-guide-action'), label: guide.actions[_guideAction].tr, onPressed: _guideTap)
        else ...[
          _coach('HARİKA!'.tr, guide.success.tr),
          const SizedBox(height: 10),
          V21GameButton(label: 'GERÇEK EKRANI AÇ'.tr, tone: V21ButtonTone.blue, onPressed: () => context.push(guide.route)),
          const SizedBox(height: 8),
          V21GameButton(label: 'SONRAKİ'.tr, onPressed: _advance, status: _busy ? V21ButtonStatus.loading : V21ButtonStatus.normal),
        ],
        _exitLink(),
      ],
    );
  }

  Widget _finishPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(height: 170, child: Image.asset(V21Assets.victoryMascot, fit: BoxFit.contain)),
      _coach('ANTRENMAN TAMAMLANDI!'.tr, 'Kart seçme, güç, enerji, taktik ve arena rehberini tamamladın. Şimdi hazır kadronla gerçek bot öğreticisine geçebilirsin; sunucuda açıksa üç kısa maç seni bekliyor.'.tr),
      const SizedBox(height: 12),
      _coach('ARENA REHBERİ'.tr, 'Koleksiyon: kartlarını incele. Kadro: 11 futbolcunu düzenle. Sandıklar: ödülleri aç. Gelişim: kopyalarla kartlarını geliştir. Sezon: görevler ve geçit ödülleri. Mağaza ve envanter: kozmetiklerini yönet.'.tr),
      const SizedBox(height: 16),
      V21GameButton(label: 'BOTLA EĞİTİME DEVAM'.tr, size: V21ButtonSize.large, onPressed: () => _leave('${AppRoutes.matchmaking}?academy=1')),
      const SizedBox(height: 10),
      V21GameButton(label: 'ANA SAYFAYA DÖN'.tr, tone: V21ButtonTone.blue, onPressed: () => _leave(AppRoutes.home)),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: V21Colors.inkDeep,
    body: Stack(children: [
      const Positioned.fill(child: V21Background()),
      SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: _step == null ? const CircularProgressIndicator(color: V21Colors.goldTop)
              : Column(children: [Expanded(child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  Text('KAPTAN AKADEMİSİ'.tr, textAlign: TextAlign.center, style: V21Type.title(30, color: V21Colors.goldTop)),
                  const SizedBox(height: 8),
                  Text('ALIŞTIRMA · KART KAYBI VE LİG PUANI YOK'.tr, textAlign: TextAlign.center, style: V21Type.label(12, color: V21Colors.textMuted)),
                  const SizedBox(height: 14),
                  if (_welcome) (_short && widget.replay ? _cataloguePage() : _welcomePage())
                  else if (_step! < AcademyLesson.lessons.length) _lessonPage(_step!)
                  else if (_step! < AcademyProgress.lastStep) _guidePage(_step! - AcademyLesson.lessons.length)
                  else _finishPage(),
                ],
              )),
              if (_short && !_welcome && _step! < AcademyLesson.lessons.length) _actionBar(),
              ]),
        ),
      ),
    ),
    ]),
  );
}
