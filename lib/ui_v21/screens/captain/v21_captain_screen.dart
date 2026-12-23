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
import '../../../features/captain/captain_question.dart';
import '../../ui_v21.dart';

/// 098 — KAPTANIN HAMLESİ: günün taktik sorusu. Reklam ve ödül yoktur.
class V21CaptainScreen extends StatefulWidget {
  /// Yalnız testler
  @visibleForTesting
  final CaptainApi? debugApi;
  const V21CaptainScreen({super.key, this.debugApi});

  @override
  State<V21CaptainScreen> createState() => _V21CaptainScreenState();
}

class _V21CaptainScreenState extends State<V21CaptainScreen> {
  static const _names = ['Kaptan A', 'Kaptan B', 'Kaptan C'];

  late final CaptainApi _api = widget.debugApi ?? CaptainApi(getIt<ApiClient>());
  final _resultKey = GlobalKey();
  final _cardsKey = GlobalKey();

  /// Her yüklemede artar: yeni soru sayfanın başından açılır
  int _loadNo = 0;
  CaptainState? _s;
  String? _error;

  /// Ekrandaki soru ve denemenin yazılacağı gün. Gece yarısı geçilse de
  /// değişmez: deneme başladığı güne yazılır.
  CaptainQuestion? _q;
  String _day = '';

  int? _card;
  MatchTactic _tactic = MatchTactic.none;
  bool _hint = false;
  bool _busy = false;
  String? _sendError;
  CaptainAnswer? _answer;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loadNo++;
      _s = null;
      _error = null;
    });
    final r = await Result.guard(_api.start);
    if (!mounted) return;
    setState(() {
      _s = r.dataOrNull;
      _error = r.errorOrNull?.message;
      _q = _s?.question;
      _day = _s?.day ?? '';
      _hint = false;
      _reset();
    });
  }

  void _reset() {
    _card = null;
    _tactic = MatchTactic.none;
    _answer = null;
    _sendError = null;
  }

  Future<void> _play() async {
    final card = _card;
    if (card == null || _busy) return;
    setState(() {
      _busy = true;
      _sendError = null;
    });
    final r = await Result.guard(() => _api.answer(day: _day, card: card, tactic: _tactic, hint: _hint));
    if (!mounted) return;
    setState(() => _busy = false);
    final s = r.dataOrNull;
    if (s?.answer == null) {
      // Kural reddi (süre doldu, soru kapandı): güncel durumu yeniden al
      if (r.errorOrNull?.type == AppErrorType.gameRule) return _load();
      setState(() => _sendError = 'Yanıt gönderilemedi. Bağlantını kontrol edip yeniden dene.'.tr);
      return;
    }
    setState(() {
      _s = s;
      _answer = s!.answer;
    });
    _reveal(_resultKey, 1);
  }

  void _retry() {
    setState(_reset);
    _reveal(_cardsKey, 0);
  }

  void _reveal(GlobalKey key, double alignment) => WidgetsBinding.instance.addPostFrameCallback((_) {
    final target = key.currentContext;
    if (!mounted || target == null) return;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    unawaited(
      Scrollable.ensureVisible(target, alignment: alignment, duration: still ? Duration.zero : const Duration(milliseconds: 250)),
    );
  });

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final state = s == null
        ? (_error == null ? V21PageState.loading : V21PageState.error)
        : _q == null
        ? V21PageState.disabled
        : V21PageState.ready;
    return V21InnerPage(
      key: ValueKey(_loadNo),
      title: 'KAPTANIN HAMLESİ'.tr,
      route: AppRoutes.captainQuestion,
      fallbackRoute: AppRoutes.home,
      showNavigation: false,
      state: state,
      errorMessage: _error,
      onRetry: _load,
      disabledTitle: 'BUGÜN SORU YOK'.tr,
      disabledMessage: 'Günlük taktik soruları ilk maçından sonra açılır ve yedi soru sürer.'.tr,
      children: (context, k) => _content(s!, _q!, k),
    );
  }

  TextStyle _text(double k, {Color color = Colors.white, double size = 14}) =>
      V21Type.label(size * k, weight: FontWeight.w700, color: color, height: 1.4);

  Widget _title(String t, double k) => Padding(
    padding: EdgeInsets.only(top: 14 * k, bottom: 8 * k),
    child: Semantics(header: true, child: Text(t, style: V21Type.title(18 * k, color: V21Colors.goldTop))),
  );

  Widget _panel(double k, List<Widget> children) => V21GamePanel(
    scale: k,
    radius: 16,
    padding: EdgeInsets.all(12 * k),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
  );

  List<Widget> _content(CaptainState s, CaptainQuestion q, double k) {
    final muted = _text(k, color: V21Colors.textMuted, size: 12);
    final today = s.day == _day;
    // Gece yarısından sonra dönen durum yeni günündür; ekrandaki soru eski günün
    final answered = _answer != null || s.answered;
    final number = (answered ? s.played : s.played + 1).clamp(1, s.length);
    final a = _answer;
    return [
      Text(
        'SORU {n}/{t}'.trArgs({'n': number, 't': s.length}),
        textAlign: TextAlign.center,
        style: V21Type.title(22 * k, color: V21Colors.goldTop),
      ),
      SizedBox(height: 6 * k),
      ExcludeSemantics(child: V21ProgressBar(value: s.played / s.length, height: 10 * k)),
      SizedBox(height: 6 * k),
      Text('Her gün herkese aynı soru. Kaçırdığın gün ilerlemeni silmez.'.tr, textAlign: TextAlign.center, style: muted),
      SizedBox(height: 12 * k),
      _panel(k, [
        Text('En iyi sonucu veren hamleyi bul.'.tr, style: V21Type.label(16 * k, weight: FontWeight.w900, color: Colors.white)),
        SizedBox(height: 8 * k),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            V21PlayerCard(name: 'Rakip A'.tr, position: q.position, tier: q.opponent.tier, power: q.opponent.power, width: 84 * k),
            SizedBox(width: 12 * k),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Rakibin taktiği: {t}'.trArgs({'t': q.opponentTactic.label}), style: _text(k, color: V21Colors.goldTop)),
                  SizedBox(height: 4 * k),
                  Text(q.amLead ? 'Turu sen açıyorsun.'.tr : 'Turu rakip açtı, sen savunuyorsun.'.tr, style: _text(k)),
                  SizedBox(height: 4 * k),
                  Text('Enerjin: {n}'.trArgs({'n': q.energy}), style: _text(k)),
                ],
              ),
            ),
          ],
        ),
        if (a == null && s.answered && today) ...[
          SizedBox(height: 8 * k),
          Text(
            s.firstWasCorrect == true
                ? 'İlk yanıtın doğruydu. Yeniden denemek bunu değiştirmez.'.tr
                : 'İlk yanıtın yanlıştı. Dilediğin kadar yeniden deneyebilirsin.'.tr,
            style: muted,
          ),
        ],
      ]),
      KeyedSubtree(key: _cardsKey, child: _title('KARTINI SEÇ'.tr, k)),
      Wrap(
        spacing: 10 * k,
        runSpacing: 10 * k,
        alignment: WrapAlignment.center,
        children: [
          for (final (i, c) in q.hand.indexed)
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                V21PlayerCard(
                  key: Key('kaptan-kart-$i'),
                  name: _names[i % _names.length].tr,
                  position: q.position,
                  tier: c.tier,
                  power: c.power,
                  width: 90 * k,
                  selected: _card == i,
                  onTap: a != null || _busy ? null : () => setState(() => _card = i),
                ),
                // Seçim yalnız renkle anlatılmaz
                if (_card == i)
                  IgnorePointer(child: Icon(Icons.check_circle_rounded, size: 28 * k, color: V21Colors.successText)),
              ],
            ),
        ],
      ),
      _title('TAKTİĞİNİ SEÇ'.tr, k),
      Wrap(
        spacing: 8 * k,
        runSpacing: 8 * k,
        children: [
          for (final t in MatchTactic.values)
            V21Choice(
              key: Key('kaptan-taktik-${t.code}'),
              label: t.label,
              hint: q.affordable(t) ? '{n} enerji'.trArgs({'n': q.costs[t]!}) : 'Enerjin yetmiyor'.tr,
              selected: _tactic == t,
              scale: k,
              onTap: !q.affordable(t) || a != null || _busy ? null : () => setState(() => _tactic = t),
            ),
        ],
      ),
      if (!_tactic.isNone && a == null) ...[SizedBox(height: 6 * k), Text(_tactic.hint, style: muted)],
      SizedBox(height: 14 * k),
      if (a != null)
        _result(s, q, a, k, today)
      else ...[
        if (q.hint case final hint?)
          if (_hint)
            Semantics(
              liveRegion: true,
              child: Text(hint, key: const Key('kaptan-ipucu-metni'), textAlign: TextAlign.center, style: _text(k, color: V21Colors.goldTop)),
            )
          else
            V21GameButton(
              key: const Key('kaptan-ipucu'),
              label: 'İPUCU GÖSTER'.tr,
              tone: V21ButtonTone.purple,
              size: V21ButtonSize.small,
              scale: k,
              onPressed: () => setState(() => _hint = true),
            ),
        SizedBox(height: 10 * k),
        if (_sendError != null)
          Padding(
            padding: EdgeInsets.only(bottom: 8 * k),
            child: Semantics(
              liveRegion: true,
              child: Text(_sendError!, textAlign: TextAlign.center, style: _text(k, color: const Color(0xFFFF8A9B))),
            ),
          ),
        V21GameButton(
          key: const Key('kaptan-oyna'),
          label: 'HAMLEYİ YAP'.tr,
          scale: k,
          status: _busy
              ? V21ButtonStatus.loading
              : _card == null
              ? V21ButtonStatus.disabled
              : V21ButtonStatus.normal,
          onPressed: _play,
        ),
      ],
      SizedBox(height: 12 * k),
      Text(
        'Bu soruda rakibin hamlesi açık; gerçek maçta görünmez. Ödül, kart kaybı ve puan yok.'.tr,
        textAlign: TextAlign.center,
        style: muted,
      ),
      SizedBox(height: 16 * k),
    ];
  }

  /// Sonuç ve düğmesi tek parça: ikisi birlikte görünür alana kaydırılır
  Widget _result(CaptainState s, CaptainQuestion q, CaptainAnswer a, double k, bool today) {
    final (sum, why) = q.explain(a);
    return Column(key: _resultKey, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
        liveRegion: true,
        child: _panel(k, [
          Text(
            a.correct ? 'DOĞRU HAMLE!'.tr : 'BU HAMLE YETMEDİ'.tr,
            key: const Key('kaptan-sonuc'),
            style: V21Type.title(20 * k, color: a.correct ? V21Colors.successText : V21Colors.goldTop),
          ),
          SizedBox(height: 4 * k),
          Text(sum, style: _text(k)),
          if (why != null) Text(why, style: _text(k)),
          if (a.correct && s.finished) ...[
            SizedBox(height: 6 * k),
            Text(
              'Dizi bitti: {n}/{t} soruyu ilk denemede bildin.'.trArgs({'n': s.firstCorrect, 't': s.length}),
              style: _text(k, color: V21Colors.goldTop),
            ),
          ] else if (a.correct && today) ...[
            SizedBox(height: 6 * k),
            Text('Bugün çözdün. Yarın yeni soru var.'.tr, style: _text(k, color: V21Colors.goldTop)),
          ],
        ]),
      ),
      SizedBox(height: 10 * k),
      if (a.correct && !today && s.open)
        V21GameButton(label: 'BUGÜNÜN SORUSU'.tr, scale: k, onPressed: _load)
      else if (a.correct)
        V21GameButton(
          label: 'ANA SAYFAYA DÖN'.tr,
          scale: k,
          onPressed: () => context.canPop() ? context.pop() : context.go(AppRoutes.home),
        ),
      if (!a.correct)
        V21GameButton(
          key: const Key('kaptan-tekrar'),
          label: 'TEKRAR DENE'.tr,
          tone: V21ButtonTone.blue,
          scale: k,
          onPressed: _retry,
        ),
    ]);
  }
}
