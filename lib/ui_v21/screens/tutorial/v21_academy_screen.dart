import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/auth/session_manager.dart';
import '../../../core/di/injection.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/l10n/app_language.dart';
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

class _V21AcademyScreenState extends State<V21AcademyScreen> {
  final _scroll = ScrollController();
  int? _step;
  bool _welcome = true;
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
    _restore();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final saved = widget.replay ? null : await AcademyProgress.read(_userId);
    if (!mounted) return;
    setState(() {
      _step = (saved == null || saved < 0 || saved > AcademyLesson.lessons.length) ? 0 : saved;
      _welcome = _step == 0;
    });
  }

  Future<void> _advance() async {
    if (_busy || !_correct) return;
    setState(() => _busy = true);
    final next = _step! + 1;
    if (!widget.replay) await AcademyProgress.save(_userId, next);
    if (!mounted) return;
    setState(() {
      _step = next;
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

  Future<void> _leave(String route) async {
    if (_busy) return;
    setState(() => _busy = true);
    if (!widget.replay) await AcademyProgress.save(_userId, AcademyProgress.done);
    if (!mounted) return;
    context.go(route);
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
    if (confirmed == true && mounted) await _leave(AppRoutes.home);
  }

  void _play(AcademyLesson lesson, int energy) {
    final card = _card;
    if (card == null || _result != null) return;
    if (AcademyLesson.cost(_tactic) > energy) return;
    setState(() {
      _result = lesson.resolve(card, _tactic);
      _correct = lesson.succeeds(card, _tactic);
      _hint = null;
    });
  }

  void _retry() => setState(() {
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
        V21MascotHead(size: 62),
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
        power: card.effectivePower,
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
      _coach('KADRON'.tr, 'Kadroda 1 kaleci, 4 defans, 4 orta saha ve 2 forvet bulunur. Aynı kulüp, lig veya uyruktaki oyuncular kimya bonusu sağlayabilir.'.tr),
      const SizedBox(height: 16),
      V21GameButton(label: 'BAŞLAYALIM'.tr, size: V21ButtonSize.large, onPressed: () => setState(() => _welcome = false)),
      TextButton(onPressed: _skip, child: Text('ATLA'.tr, style: V21Type.label(13, color: V21Colors.textMuted))),
    ],
  );

  Widget _lessonPage(int index) {
    final lesson = AcademyLesson.lessons[index];
    final energy = AcademyLesson.energyAt(index);
    final positionReady = !lesson.choosePosition || _position == lesson.position;
    final result = _result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('ALIŞTIRMA {n}/{total}'.trArgs({'n': index + 1, 'total': AcademyLesson.lessons.length}),
          textAlign: TextAlign.center, style: V21Type.title(20, color: V21Colors.goldTop)),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: index / AcademyLesson.lessons.length, color: V21Colors.goldTop, backgroundColor: const Color(0xFF3B2F66)),
        const SizedBox(height: 12),
        _coach(lesson.title.tr, lesson.instruction.tr),
        const SizedBox(height: 12),
        V21GamePanel(
          scale: 1, radius: 16, padding: const EdgeInsets.all(12),
          child: Column(children: [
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
            if (lesson.rivalTactic != MatchTactic.none)
              Text(lesson.rivalTactic.label, style: V21Type.label(13, color: V21Colors.goldTop)),
            if (index == AcademyLesson.lessons.length - 1 && result == null)
              Text('MASADA {pot}'.trArgs({'pot': 2}), style: V21Type.title(16, color: V21Colors.goldTop)),
            if (result != null && _card != null) ...[
              const SizedBox(height: 8),
              Text('${lesson.myPower(_card!, _tactic)}  :  ${lesson.opponentPower(_tactic)}',
                style: V21Type.title(26, color: V21Colors.goldTop)),
              Text('{base} + {chem} + {bonus} = {total}'.trArgs({'base': _card!.power, 'chem': _card!.chemistry, 'bonus': AcademyLesson.bonus(_tactic, lesson.rivalTactic, lesson.lead), 'total': lesson.myPower(_card!, _tactic)}),
                style: V21Type.label(13, color: V21Colors.goldTop)),
              Text(switch (result) {
                CardDuelResult.win => 'TURU KAZANDIN'.tr,
                CardDuelResult.lose => 'TURU KAYBETTİN'.tr,
                CardDuelResult.draw => 'BERABERLİK'.tr,
              }, style: V21Type.title(20, color: _correct ? V21Colors.successText : V21Colors.danger)),
              if (_correct && index == AcademyLesson.lessons.length - 1)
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
                if (c.chemistry > 0)
                  Text('${c.power} + ${c.chemistry}', style: V21Type.label(12, color: V21Colors.successText)),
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
                onSelected: result != null || AcademyLesson.cost(t) > energy ? null : (_) => setState(() => _tactic = t),
              ),
          ]),
          if (!_tactic.isNone) Text(_tactic.hint, style: V21Type.label(13, color: V21Colors.textMuted)),
          const SizedBox(height: 14),
          if (result == null)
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
            _coach('BİR DAHA DENE'.tr, 'Kartın mevkisini, toplam gücünü ve bu alıştırmadaki taktik hedefini kontrol et. Burada kart veya enerji kaybetmezsin.'.tr),
            const SizedBox(height: 8),
            V21GameButton(label: 'TEKRAR DENE'.tr, tone: V21ButtonTone.blue, onPressed: _retry),
          ],
        ],
        if (_hint != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_hint!, style: V21Type.label(13, color: V21Colors.goldTop))),
        TextButton(onPressed: _skip, child: Text('ATLA'.tr, style: V21Type.label(13, color: V21Colors.textMuted))),
      ],
    );
  }

  Widget _finishPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(height: 170, child: Image.asset(V21Assets.victoryMascot, fit: BoxFit.contain)),
      _coach('ANTRENMAN TAMAMLANDI!'.tr, 'Artık kart seçmeyi, kimyayı, enerji yönetimini ve taktikleri biliyorsun. Şimdi Maça Hazırlan ekranında hazır kadronla bot öğreticisine geçebilirsin; açıksa üç kısa maç seni bekliyor.'.tr),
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
              : ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  Text('KAPTAN AKADEMİSİ'.tr, textAlign: TextAlign.center, style: V21Type.title(30, color: V21Colors.goldTop)),
                  const SizedBox(height: 8),
                  Text('ALIŞTIRMA · KART KAYBI VE LİG PUANI YOK'.tr, textAlign: TextAlign.center, style: V21Type.label(12, color: V21Colors.textMuted)),
                  const SizedBox(height: 14),
                  if (_welcome) _welcomePage()
                  else if (_step! >= AcademyLesson.lessons.length) _finishPage()
                  else _lessonPage(_step!),
                ],
              ),
        ),
      ),
    ),
    ]),
  );
}
