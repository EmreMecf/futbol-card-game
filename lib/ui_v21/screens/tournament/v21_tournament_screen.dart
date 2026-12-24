import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/di/injection.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/result.dart';
import '../../../features/tournament/tactic_tournament.dart';
import '../../ui_v21.dart';
import '../captain/v21_tactic_board.dart';

/// 105 — HAFTALIK TAKTİK TURNUVASI: herkese aynı on soru, soru başına tek
/// yanıt. Doğru olup olmadığı hafta bitene kadar söylenmez.
class V21TournamentScreen extends StatefulWidget {
  /// Yalnız testler
  @visibleForTesting
  final TournamentApi? debugApi;
  const V21TournamentScreen({super.key, this.debugApi});

  @override
  State<V21TournamentScreen> createState() => _V21TournamentScreenState();
}

class _V21TournamentScreenState extends State<V21TournamentScreen> {
  late final TournamentApi _api = widget.debugApi ?? TournamentApi(getIt<ApiClient>());
  TournamentState? _s;
  String? _error;
  int? _card;
  MatchTactic _tactic = MatchTactic.none;
  bool _busy = false;

  /// Düğmenin üstünde: bağlantı hatası (yanıt korunur)
  String? _sendError;

  /// Sayfanın başında: önceki sorunun akıbeti
  String? _notice;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _s = null;
      _error = null;
    });
    final r = await Result.guard(_api.start);
    if (!mounted) return;
    setState(() {
      _s = r.dataOrNull;
      _error = r.errorOrNull?.message;
      _reset();
    });
  }

  void _reset() {
    _card = null;
    _tactic = MatchTactic.none;
    _sendError = null;
  }

  Future<void> _send() async {
    final s = _s!;
    final card = _card;
    if (card == null || _busy) return;
    setState(() {
      _busy = true;
      _sendError = null;
    });
    final r = await Result.guard(() => _api.answer(week: s.week, slot: s.slot, card: card, tactic: _tactic));
    if (!mounted) return;
    final yeni = r.dataOrNull;
    if (yeni == null) {
      setState(() => _busy = false);
      // Hafta bitti ya da turnuva kapandı: güncel durum yeniden alınır
      if (r.errorOrNull?.type == AppErrorType.gameRule) {
        _notice = r.errorOrNull!.message;
        return _load();
      }
      setState(() => _sendError = 'Yanıt gönderilemedi. Bağlantını kontrol edip yeniden dene.'.tr);
      return;
    }
    setState(() {
      _busy = false;
      _s = yeni;
      _notice = yeni.recorded
          ? 'Soru {n} kaydedildi.'.trArgs({'n': s.slot})
          : 'Soru {n} daha önce yanıtlanmış. İlk yanıtın geçerli.'.trArgs({'n': s.slot});
      _reset();
    });
  }

  TextStyle _text(double k, {Color color = Colors.white, double size = 14}) =>
      V21Type.label(size * k, weight: FontWeight.w700, color: color, height: 1.4);

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return V21InnerPage(
      // Her soru sayfanın başından açılır
      key: ValueKey(s == null ? -1 : s.answered),
      title: 'TAKTİK TURNUVASI'.tr,
      route: AppRoutes.tournament,
      fallbackRoute: AppRoutes.home,
      showNavigation: false,
      state: s == null
          ? (_error == null ? V21PageState.loading : V21PageState.error)
          : s.open
          ? V21PageState.ready
          : V21PageState.disabled,
      errorMessage: _error,
      onRetry: _load,
      disabledTitle: 'TURNUVA KAPALI'.tr,
      disabledMessage: 'Haftalık taktik turnuvası ilk maçından sonra açılır.'.tr,
      children: (context, k) => _content(s!, k),
    );
  }

  List<Widget> _content(TournamentState s, double k) {
    final muted = _text(k, color: V21Colors.textMuted, size: 12);
    final q = s.question;
    return [
      if (_notice != null)
        Padding(
          padding: EdgeInsets.only(bottom: 8 * k),
          child: Semantics(
            liveRegion: true,
            child: Text(_notice!, key: const Key('turnuva-not'), textAlign: TextAlign.center, style: _text(k, color: V21Colors.successText)),
          ),
        ),
      Text(
        q == null ? 'YARIŞMAYI TAMAMLADIN'.tr : 'SORU {n}/{t}'.trArgs({'n': s.slot, 't': s.total}),
        textAlign: TextAlign.center,
        style: V21Type.title(22 * k, color: V21Colors.goldTop),
      ),
      SizedBox(height: 6 * k),
      ExcludeSemantics(child: V21ProgressBar(value: s.answered / s.total, height: 10 * k)),
      SizedBox(height: 6 * k),
      Text('Sonuçlara {k} var'.trArgs({'k': s.timeLeft}), textAlign: TextAlign.center, style: _text(k)),
      SizedBox(height: 12 * k),
      if (q == null)
        Text(
          'On yanıtın kaydedildi. Puanın, sıran ve çözümler hafta bitince açılır.'.tr,
          key: const Key('turnuva-bitti'),
          textAlign: TextAlign.center,
          style: _text(k),
        )
      else ...[
        V21TacticBoard(
          question: q,
          scale: k,
          card: _card,
          tactic: _tactic,
          locked: _busy,
          onCard: (i) => setState(() => _card = i),
          onTactic: (t) => setState(() => _tactic = t),
        ),
        SizedBox(height: 14 * k),
        Text('Yanıtın bir kez kaydedilir ve değişmez.'.tr, textAlign: TextAlign.center, style: _text(k, color: V21Colors.goldTop)),
        SizedBox(height: 8 * k),
        if (_sendError != null)
          Padding(
            padding: EdgeInsets.only(bottom: 8 * k),
            child: Semantics(
              liveRegion: true,
              child: Text(_sendError!, textAlign: TextAlign.center, style: _text(k, color: const Color(0xFFFF8A9B))),
            ),
          ),
        V21GameButton(
          key: const Key('turnuva-gonder'),
          label: 'YANITI KAYDET'.tr,
          scale: k,
          status: _busy
              ? V21ButtonStatus.loading
              : _card == null
              ? V21ButtonStatus.disabled
              : V21ButtonStatus.normal,
          onPressed: _send,
        ),
      ],
      SizedBox(height: 12 * k),
      if (s.hasResult) ...[
        V21GameButton(
          key: const Key('turnuva-sonuc'),
          label: 'GEÇEN HAFTANIN SONUCU'.tr,
          tone: V21ButtonTone.blue,
          size: V21ButtonSize.medium,
          scale: k,
          onPressed: () => context.push(AppRoutes.tournamentResult),
        ),
        SizedBox(height: 12 * k),
      ],
      Text(
        'Herkese aynı on soru. Doğru başına 100 puan; eşit puan aynı sırayı alır. Çıkarsan kaldığın sorudan sürersin. Doğru yanıt hafta bitince gösterilir.'.tr,
        textAlign: TextAlign.center,
        style: muted,
      ),
      SizedBox(height: 4 * k),
      Text(
        'Bu sorularda rakibin hamlesi açık; gerçek maçta görünmez. Ödül ve kupa puanı yok.'.tr,
        textAlign: TextAlign.center,
        style: muted,
      ),
      SizedBox(height: 16 * k),
    ];
  }
}
