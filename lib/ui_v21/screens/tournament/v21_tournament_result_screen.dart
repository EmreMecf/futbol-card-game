import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/result.dart';
import '../../../features/captain/captain_question.dart';
import '../../../features/tournament/tactic_tournament.dart';
import '../../ui_v21.dart';

/// 105 — biten haftanın sıralaması ve on sorunun çözümü.
class V21TournamentResultScreen extends StatefulWidget {
  /// Yalnız testler
  @visibleForTesting
  final TournamentApi? debugApi;
  const V21TournamentResultScreen({super.key, this.debugApi});

  @override
  State<V21TournamentResultScreen> createState() => _V21TournamentResultScreenState();
}

class _V21TournamentResultScreenState extends State<V21TournamentResultScreen> {
  late final TournamentApi _api = widget.debugApi ?? TournamentApi(getIt<ApiClient>());
  TournamentResult? _r;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    final r = await Result.guard(_api.result);
    if (!mounted) return;
    setState(() {
      _r = r.dataOrNull ?? _r;
      _error = r.errorOrNull?.message;
    });
  }

  TextStyle _text(double k, {Color color = Colors.white, double size = 13}) =>
      V21Type.label(size * k, weight: FontWeight.w700, color: color, height: 1.4);

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return V21InnerPage(
      title: 'TURNUVA SONUCU'.tr,
      route: AppRoutes.tournamentResult,
      fallbackRoute: AppRoutes.tournament,
      state: r == null
          ? (_error == null ? V21PageState.loading : V21PageState.error)
          : r.top.isEmpty
          ? V21PageState.disabled
          : V21PageState.ready,
      errorMessage: _error,
      onRetry: _load,
      onRefresh: _load,
      disabledTitle: 'SONUÇ YOK'.tr,
      disabledMessage: 'Geçen hafta turnuvaya katılan olmadı.'.tr,
      children: (context, k) => [
        Text(
          r!.myPlace == null ? 'Geçen hafta katılmadın.'.tr : '{n}. SIRA'.trArgs({'n': r.myPlace!}),
          key: const Key('turnuva-siram'),
          textAlign: TextAlign.center,
          style: V21Type.title(24 * k, color: V21Colors.goldTop),
        ),
        SizedBox(height: 4 * k),
        Text(
          r.myPlace == null
              ? '{n} oyuncu katıldı.'.trArgs({'n': r.players})
              : '{p} puan · {n} oyuncu katıldı'.trArgs({'p': r.myScore, 'n': r.players}),
          textAlign: TextAlign.center,
          style: _text(k, size: 14),
        ),
        SizedBox(height: 14 * k),
        V21SectionTitle('SIRALAMA'.tr, scale: k),
        for (final s in r.top) _row(s, k),
        SizedBox(height: 14 * k),
        V21SectionTitle('ÇÖZÜMLER'.tr, scale: k),
        for (final c in r.solutions) ...[_solution(c, k), SizedBox(height: 8 * k)],
        SizedBox(height: 16 * k),
      ],
    );
  }

  Widget _row(TournamentRow s, double k) => MergeSemantics(
    child: Container(
      margin: EdgeInsets.only(bottom: 6 * k),
      padding: EdgeInsets.symmetric(horizontal: 12 * k, vertical: 8 * k),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12 * k),
        border: Border.all(color: s.me ? V21Colors.goldTop : V21Colors.ink, width: 2 * k),
        color: const Color(0xFF2E1675),
      ),
      child: Row(
        children: [
          SizedBox(width: 40 * k, child: Text('${s.place}.', style: _text(k, size: 14, color: V21Colors.goldTop))),
          Expanded(
            child: Text(
              s.me ? '{ad} (sen)'.trArgs({'ad': s.username}) : s.username,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _text(k, size: 14),
            ),
          ),
          SizedBox(width: 8 * k),
          Text('{p} puan'.trArgs({'p': s.score}), style: _text(k, size: 14)),
        ],
      ),
    ),
  );

  Widget _solution(TournamentSolution c, double k) {
    final q = c.question;
    final mine = c.mine;
    final muted = _text(k, color: V21Colors.textMuted, size: 12);
    String move(CaptainAnswer a) =>
        '{kart} {guc} + {t}'.trArgs({'kart': q.hand[a.card].tier.label, 'guc': a.myPower, 't': a.tactic.label});
    return V21GamePanel(
      scale: k,
      radius: 14,
      padding: EdgeInsets.all(12 * k),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Soru {n}'.trArgs({'n': c.slot}), style: V21Type.label(15 * k, weight: FontWeight.w900, color: V21Colors.goldTop)),
              ),
              Text(
                mine == null
                    ? 'YANIT YOK'.tr
                    : mine.correct
                    ? 'DOĞRU · 100'.tr
                    : 'YANLIŞ · 0'.tr,
                style: _text(k, color: mine?.correct == true ? V21Colors.successText : V21Colors.textMuted),
              ),
            ],
          ),
          SizedBox(height: 4 * k),
          Text(
            'Rakip: {kart} {guc} + {t}'.trArgs({'kart': q.opponent.tier.label, 'guc': q.opponent.power, 't': q.opponentTactic.label}),
            style: _text(k),
          ),
          Text(
            '{tur} Elin: {el}. Enerjin: {n}'.trArgs({
              'tur': q.amLead ? 'Turu sen açıyorsun.'.tr : 'Turu rakip açtı, sen savunuyorsun.'.tr,
              'el': [for (final h in q.hand) '${h.tier.label} ${h.power}'].join(', '),
              'n': q.energy,
            }),
            style: muted,
          ),
          SizedBox(height: 6 * k),
          if (mine != null && !mine.correct) ...[
            Text('Senin hamlen: {h}'.trArgs({'h': move(mine)}), style: _text(k)),
            Text([q.explain(mine).$1, ?q.explain(mine).$2].join(' '), style: muted),
            SizedBox(height: 4 * k),
          ],
          Text('Çözüm: {h}'.trArgs({'h': move(c.best)}), style: _text(k, color: V21Colors.successText)),
          Text([q.explain(c.best).$1, ?q.explain(c.best).$2].join(' '), style: muted),
        ],
      ),
    );
  }
}
