import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/period_ticker.dart';
import '../../../core/utils/result.dart';
import '../../../features/events/daily_match.dart';
import '../../ui_v21.dart';
import 'v21_event_card.dart';

/// 106 — GÜNÜN MAÇI: her gün başka kuralla, hazır kartlarla kısa maç.
class V21DailyMatchScreen extends StatefulWidget {
  /// Yalnız testler
  @visibleForTesting
  final DailyMatchApi? debugApi;
  const V21DailyMatchScreen({super.key, this.debugApi});

  @override
  State<V21DailyMatchScreen> createState() => _V21DailyMatchScreenState();
}

class _V21DailyMatchScreenState extends State<V21DailyMatchScreen> with PeriodTicker {
  late final DailyMatchApi _api = widget.debugApi ?? DailyMatchApi(getIt<ApiClient>());
  DailyMatchState? _s;
  String? _error;
  String? _startError;
  bool _busy = false;

  /// 120: süren aramanın kimliği; vazgeçince değişir, eski cevap yok sayılır
  String? _searchId;

  /// Sunucu "bekle" dedi: rakip aranıyor paneli görünür
  bool _searching = false;
  Timer? _poll;
  late final AppLifecycleListener _background;

  @override
  void initState() {
    super.initState();
    // Arka plana geçen oyuncu maça çekilmesin
    _background = AppLifecycleListener(onHide: () {
      if (_searching) unawaited(_cancel());
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _background.dispose();
    final id = _searchId;
    if (id != null && _searching) unawaited(Result.guard(() => _api.cancel(id)));
    super.dispose();
  }

  @override
  Duration? get periodLeft => _s?.periodLeft;

  @override
  Future<void> refreshPeriod() async {
    if (!_busy) await _load();
  }

  Future<void> _load() async {
    final r = await Result.guard(_api.state);
    if (!mounted) return;
    setState(() {
      _s = r.dataOrNull ?? _s;
      _error = r.errorOrNull?.message;
    });
  }

  Future<void> _play() async {
    if (_busy) return;
    final search = ApiClient.newIdempotencyKey();
    setState(() {
      _busy = true;
      _startError = null;
      _searchId = search;
    });
    await _ask(search);
  }

  /// Aramayı sorar; rakip bekleniyorsa 2 saniye sonra yineler.
  /// Bekleme süresini ve bota geçişi sunucu belirler.
  Future<void> _ask(String search, {int failures = 0}) async {
    final r = await Result.guard(() => _api.start(search));
    if (!mounted || _searchId != search) return;
    final found = r.dataOrNull;
    if (found?.matchId case final id?) return _enter(id);
    // Arama sırasında kısa bağlantı kopması aramayı bitirmez
    final retry = _searching && r.errorOrNull?.type != AppErrorType.gameRule && found == null && failures < 2;
    if (found?.isWaiting == true || retry) {
      setState(() => _searching = true);
      _poll = Timer(const Duration(seconds: 2), () => _ask(search, failures: retry ? failures + 1 : 0));
      return;
    }
    if (_searching) unawaited(Result.guard(() => _api.cancel(search)));
    _searchId = null;
    _searching = false;
    // Kural reddi (etkinlik kapandı): güncel durum gösterilir
    final rule = r.errorOrNull?.type == AppErrorType.gameRule;
    if (rule) await _load();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!rule) _startError = 'Maç başlatılamadı. Bağlantını kontrol edip yeniden dene.'.tr;
    });
  }

  void _enter(String matchId) {
    _searching = false;
    context.go(AppRoutes.matchWithId(matchId));
  }

  Future<void> _cancel() async {
    final id = _searchId;
    if (id == null) return;
    _poll?.cancel();
    setState(() {
      _searchId = null;
      _searching = false;
      _busy = false;
    });
    final r = await Result.guard(() => _api.cancel(id));
    // Vazgeçerken rakip bulunduysa maç başlamıştır
    if (r.dataOrNull?.matchId case final match? when mounted) _enter(match);
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return V21InnerPage(
      title: 'GÜNÜN MAÇI'.tr,
      route: AppRoutes.dailyMatch,
      highlightRoute: AppRoutes.home,
      fallbackRoute: AppRoutes.home,
      state: s == null
          ? (_error == null ? V21PageState.loading : V21PageState.error)
          : (s.open ? V21PageState.ready : V21PageState.disabled),
      errorMessage: _error,
      onRetry: () {
        setState(() => _error = null);
        _load();
      },
      onRefresh: _load,
      disabledTitle: 'ETKİNLİK KAPALI'.tr,
      disabledMessage: 'Günün maçı, ilk maçını oynadıktan sonra açılır.'.tr,
      children: (context, k) => _content(s!, k),
    );
  }

  List<Widget> _content(DailyMatchState s, double k) {
    final m = s.mode!;
    final small = V21Type.label(12 * k, weight: FontWeight.w700, color: V21Colors.textMuted, height: 1.4);
    return [
      V21EventCard(
        title: m.title,
        tag: 'BİTMESİNE {k}'.trArgs({'k': s.timeLeft}),
        line: m.rule,
        icon: m.icon,
        top: m.top,
        bottom: m.bottom,
        cards: s.topCards,
        done: s.wonToday,
        scale: k,
        height: 132,
        onTap: null,
      ),
      SizedBox(height: 14 * k),
      if (_searching) ...[
        Semantics(
          key: const Key('gunun-maci-araniyor'),
          liveRegion: true,
          child: Column(
            children: [
              SizedBox.square(
                dimension: 30 * k,
                child: CircularProgressIndicator(color: V21Colors.goldTop, strokeWidth: 3.5 * k),
              ),
              SizedBox(height: 8 * k),
              Text('RAKİP ARANIYOR'.tr, style: V21Type.title(22 * k, shadows: V21Type.inkShadow(k))),
              SizedBox(height: 4 * k),
              Text('Birkaç saniyede rakip çıkmazsa botla oynarsın.'.tr, textAlign: TextAlign.center, style: small),
            ],
          ),
        ),
        SizedBox(height: 10 * k),
        V21GameButton(
          key: const Key('gunun-maci-vazgec'),
          label: 'VAZGEÇ'.tr,
          tone: V21ButtonTone.red,
          scale: k,
          onPressed: _cancel,
        ),
      ] else
      V21GameButton(
        key: const Key('gunun-maci-oyna'),
        label: s.matchId != null ? 'MAÇA DÖN'.tr : (s.wonToday ? 'TEKRAR OYNA'.tr : 'OYNA'.tr),
        tone: s.matchId != null ? V21ButtonTone.green : V21ButtonTone.gold,
        size: V21ButtonSize.hero,
        scale: k,
        status: _busy ? V21ButtonStatus.loading : V21ButtonStatus.normal,
        onPressed: _play,
      ),
      if (s.rewardCoins > 0)
        Padding(
          padding: EdgeInsets.only(top: 8 * k),
          child: Row(
            key: const Key('gunun-maci-odul'),
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (s.rewardStatus == RewardStatus.paid)
                Icon(Icons.check_circle_rounded, size: 20 * k, color: V21Colors.successText)
              else
                V21CoinIcon(size: 20 * k),
              SizedBox(width: 6 * k),
              Flexible(
                child: Text(
                  switch (s.rewardStatus) {
                    RewardStatus.paid => '{n} altın hesabına eklendi'.trArgs({'n': s.rewardCoins}),
                    RewardStatus.pending => 'Ödülün işleniyor: {n} altın'.trArgs({'n': s.rewardCoins}),
                    RewardStatus.open || RewardStatus.forfeited => 'Bugünün ilk galibiyeti: {n} altın'.trArgs({'n': s.rewardCoins}),
                  },
                  style: V21Type.label(13 * k, weight: FontWeight.w900, color: V21Colors.goldTop),
                ),
              ),
            ],
          ),
        ),
      if (_startError != null)
        Padding(
          padding: EdgeInsets.only(top: 8 * k),
          child: Semantics(
            liveRegion: true,
            child: Text(_startError!, textAlign: TextAlign.center, style: small.copyWith(color: const Color(0xFFFF8A9B))),
          ),
        ),
      SizedBox(height: 14 * k),
      V21SectionTitle(
        'BU HAFTA'.tr,
        trailing: '{n}/7 gün kazanıldı'.trArgs({'n': s.weekDays.length}),
        scale: k,
      ),
      Row(
        children: [
          for (final (i, w) in s.week.indexed) ...[
            if (i > 0) SizedBox(width: 5 * k),
            Expanded(child: _Day(no: i + 1, mode: w, state: s, scale: k)),
          ],
        ],
      ),
      SizedBox(height: 14 * k),
      V21SectionTitle('HAZIR KADRON'.tr, trailing: 'Rakibinde de aynı kartlar var'.tr, scale: k),
      Wrap(
        spacing: 6 * k,
        runSpacing: 6 * k,
        alignment: WrapAlignment.center,
        children: [
          for (final c in s.cards)
            V21PlayerCard(name: c.name, artKey: c.slug, position: c.position, tier: c.tier, power: c.power, width: 84 * k),
        ],
      ),
      SizedBox(height: 14 * k),
      Text(
        s.liveRivals
            ? 'Önce gerçek rakip aranır; bulunamazsa bot gelir. Hazır kartlar yalnız bu maç içindir; koleksiyonun, puanın ve enerjin değişmez. İstediğin kadar oynayabilirsin.'.tr
            : 'Rakibin bot. Hazır kartlar yalnız bu maç içindir; koleksiyonun, puanın ve enerjin değişmez. İstediğin kadar oynayabilirsin.'.tr,
        textAlign: TextAlign.center,
        style: small,
      ),
    ];
  }
}

/// Haftanın bir günü: kuralın simgesi; kazanılan gün onaylı, bugün çerçeveli
class _Day extends StatelessWidget {
  final int no;
  final DailyMode? mode;
  final DailyMatchState state;
  final double scale;
  const _Day({required this.no, required this.mode, required this.state, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final won = state.weekDays.contains(no);
    final today = no == state.weekday;
    final name = ['PZT'.tr, 'SAL'.tr, 'ÇAR'.tr, 'PER'.tr, 'CUM'.tr, 'CMT'.tr, 'PAZ'.tr][no - 1];
    return Semantics(
      label: '$name. ${mode?.title ?? ''}. ${won ? 'KAZANILDI'.tr : (today ? 'BUGÜN'.tr : '')}',
      excludeSemantics: true,
      child: Opacity(
        opacity: no < state.weekday && !won ? 0.45 : 1,
        child: Container(
          height: 66 * k,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12 * k),
            border: Border.all(color: today ? V21Colors.goldTop : V21Colors.ink, width: (today ? 2.5 : 2) * k),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: won
                  ? const [V21Colors.progressGreen, V21Colors.progressGreenDark]
                  : [mode?.top ?? V21Colors.panelHigh, mode?.bottom ?? V21Colors.panel],
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(won ? Icons.check_rounded : mode?.icon, size: 24 * k, color: Colors.white),
              SizedBox(height: 3 * k),
              FittedBox(
                child: Text(name, style: V21Type.label(11 * k, weight: FontWeight.w900, shadows: V21Type.inkShadow(k * 0.5))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
