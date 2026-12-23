import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/l10n/app_language.dart';
import '../../../features/match/turning_point.dart';
import '../../ui_v21.dart';

/// MAÇIN KIRILMA ANI: iki kısa cümle; istenirse aynı kartlarla başka hamle.
/// Sonuç ekranında "YENİ MAÇ" düğmesinin ALTINDA durur, onu aşağı itmez.
class V21TurningPointPanel extends StatefulWidget {
  final String matchId;

  /// Test ve önizleme için doğrudan veri
  final TurningPoint? preview;
  final double scale;
  const V21TurningPointPanel({super.key, required this.matchId, this.preview, this.scale = 1});

  @override
  State<V21TurningPointPanel> createState() => _V21TurningPointPanelState();
}

class _V21TurningPointPanelState extends State<V21TurningPointPanel> {
  TurningPoint? _data;
  bool _open = false;
  bool _tried = false;
  late String _card;
  late MatchTactic _tactic;

  @override
  void initState() {
    super.initState();
    final p = widget.preview;
    p != null ? _set(p) : unawaited(_load());
  }

  void _set(TurningPoint p) {
    _data = p;
    _card = p.myCardId;
    _tactic = p.myTactic;
  }

  Future<void> _load() async {
    final p = await fetchTurningPoint(widget.matchId);
    if (mounted && p != null) setState(() => _set(p));
  }

  void _choose({String? card, MatchTactic? tactic}) {
    setState(() {
      _card = card ?? _card;
      _tactic = tactic ?? _tactic;
    });
    if (_tried) return;
    _tried = true;
    unawaited(reportTurningPointTried(widget.matchId));
  }

  @override
  Widget build(BuildContext context) {
    final p = _data;
    if (p == null) return const SizedBox.shrink();
    final k = widget.scale;
    final (what, why) = p.explanation;
    return Padding(
      padding: EdgeInsets.only(top: 12 * k),
      child: V21GamePanel(
        scale: k,
        radius: 16,
        padding: EdgeInsets.all(12 * k),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'KIRILMA ANI'.tr,
                style: V21Type.label(12 * k, weight: FontWeight.w900, color: const Color(0xFFFEDB70), letterSpacing: 1),
              ),
            ),
            SizedBox(height: 4 * k),
            Text('$what $why', style: V21Type.label(14 * k, weight: FontWeight.w700, color: Colors.white)),
            SizedBox(height: 10 * k),
            if (!_open)
              V21GameButton(
                key: const Key('kirilma-dene'),
                label: 'BAŞKA HAMLE DENE'.tr,
                tone: V21ButtonTone.blue,
                size: V21ButtonSize.small,
                scale: k,
                onPressed: () => setState(() => _open = true),
              )
            else
              ..._lab(p, k),
          ],
        ),
      ),
    );
  }

  List<Widget> _lab(TurningPoint p, double k) {
    final muted = V21Type.label(12 * k, weight: FontWeight.w700, color: V21Colors.textMuted);
    final mine = p.cards.firstWhere((c) => c.id == _card);
    final o = p.option(_card, _tactic);
    final played = _card == p.myCardId && _tactic == p.myTactic;
    return [
      Text(
        'Rakip: {ad}, {guc} güç, {taktik}'.trArgs({'ad': p.opponent.name, 'guc': p.opponent.power, 'taktik': p.opponentTactic.label}),
        style: muted,
      ),
      Text('O anki enerjin: {n}'.trArgs({'n': p.energy}), style: muted),
      SizedBox(height: 8 * k),
      Wrap(
        spacing: 8 * k,
        runSpacing: 8 * k,
        children: [
          for (final c in p.cards)
            _Choice(
              key: Key('kirilma-kart-${c.id}'),
              label: '${c.name} · ${c.power}',
              hint: c.tier.label,
              selected: c.id == _card,
              scale: k,
              onTap: () => _choose(card: c.id),
            ),
        ],
      ),
      SizedBox(height: 10 * k),
      Wrap(
        spacing: 8 * k,
        runSpacing: 8 * k,
        children: [
          for (final t in MatchTactic.values)
            _Choice(
              key: Key('kirilma-taktik-${t.code}'),
              label: t.label,
              hint: p.option(_card, t) == null ? 'Enerjin yetmiyordu'.tr : null,
              selected: t == _tactic,
              scale: k,
              onTap: p.option(_card, t) == null ? null : () => _choose(tactic: t),
            ),
        ],
      ),
      SizedBox(height: 10 * k),
      if (o != null)
        Semantics(
          liveRegion: true,
          child: Text(
            '${played ? 'Oynadığın hamle'.tr : switch (o.result) {
                1 => 'Bu hamle turu kazanırdı'.tr,
                0 => 'Bu hamle berabere biterdi'.tr,
                _ => 'Bu hamle turu kaybederdi'.tr,
              }}: ${o.myTotal} - ${o.opponentTotal}',
            key: const Key('kirilma-sonuc'),
            style: V21Type.label(
              15 * k,
              weight: FontWeight.w900,
              color: switch (o.result) { 1 => V21Colors.successText, 0 => V21Colors.goldTop, _ => const Color(0xFFFF8A9B) },
            ),
          ),
        ),
      if (p.legendDecides(mine)) Text('Efsane kart, efsane olmayan kartı güce bakılmadan yener.'.tr, style: muted),
      SizedBox(height: 4 * k),
      Text('Bu yalnız bir deneme: maçın sonucu, puanın ve kartların değişmez.'.tr, style: muted),
    ];
  }
}

class _Choice extends StatelessWidget {
  final String label;
  final String? hint;
  final bool selected;
  final double scale;
  final VoidCallback? onTap;
  const _Choice({super.key, required this.label, this.hint, required this.selected, required this.scale, this.onTap});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final off = onTap == null;
    return Semantics(
      button: true,
      selected: selected,
      enabled: !off,
      label: [label, ?hint].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        animationDuration: Duration.zero,
        color: selected ? const Color(0xFF5B3FC4) : const Color(0xFF26135F),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12 * k),
          side: BorderSide(color: selected ? V21Colors.goldTop : const Color(0x66FFFFFF), width: selected ? 2.5 : 1),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12 * k),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 12 * k, vertical: 6 * k),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: V21Type.label(13 * k, weight: FontWeight.w800, color: off ? V21Colors.textMuted : Colors.white),
                  ),
                  if (hint != null)
                    Text(hint!, style: V21Type.label(11 * k, weight: FontWeight.w700, color: V21Colors.textMuted)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
