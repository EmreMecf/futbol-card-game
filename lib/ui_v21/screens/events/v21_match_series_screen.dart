import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/result.dart';
import '../../../features/events/daily_match.dart' show RewardStatus;
import '../../../features/events/match_series.dart';
import '../../ui_v21.dart';
import '../inner/v21_leaderboard_screen.dart' show V21RankRow;
import 'v21_event_card.dart';

/// Serinin afişi: ana sayfa, mod listesi ve sıralama sayfasında aynı
class V21SeriesCard extends StatelessWidget {
  final MatchSeriesState state;
  final double scale;
  final double height;
  final VoidCallback onTap;
  const V21SeriesCard({super.key, required this.state, required this.scale, required this.onTap, this.height = 74});

  @override
  Widget build(BuildContext context) => V21EventCard(
    title: 'MAÇ SERİSİ'.tr,
    tag: '{t} · {n}/{m}'.trArgs({'t': 'HAFTALIK'.tr, 'n': state.played, 'm': state.total}),
    line: state.line,
    icon: Icons.stairs_rounded,
    top: const Color(0xFF35D0FF),
    bottom: const Color(0xFF6B2FD0),
    cards: state.topCards,
    done: state.completed,
    scale: scale,
    height: height,
    onTap: onTap,
  );
}

/// 107 — HAFTALIK MAÇ SERİSİ: herkese aynı on maç, puan ve haftanın sırası.
class V21MatchSeriesScreen extends StatefulWidget {
  const V21MatchSeriesScreen({super.key});

  @override
  State<V21MatchSeriesScreen> createState() => _V21MatchSeriesScreenState();
}

class _V21MatchSeriesScreenState extends State<V21MatchSeriesScreen> with WidgetsBindingObserver {
  late final MatchSeriesApi _api = MatchSeriesApi(getIt<ApiClient>());
  MatchSeriesState? _s;
  String? _error;
  String? _startError;
  bool _busy = false;

  bool _last = false;
  final Map<bool, SeriesRanking> _ranking = {};
  bool _rankingFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Uygulama yeni haftada arka plandan dönebilir: seri yenilenmiş olur.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) unawaited(_load());
  }

  Future<void> _load() async {
    final r = await Result.guard(_api.state);
    if (!mounted) return;
    setState(() {
      _s = r.dataOrNull ?? _s;
      _error = r.errorOrNull?.message;
    });
    if (_s?.open == true) await _loadRanking(_last);
  }

  Future<void> _loadRanking(bool last) async {
    setState(() => _rankingFailed = false);
    final r = (await Result.guard(() => _api.ranking(last: last))).dataOrNull;
    // Yanıt gelene kadar öteki haftaya geçilmiş olabilir
    if (!mounted) return;
    setState(() {
      if (r != null) _ranking[last] = r;
      if (last == _last) _rankingFailed = r == null;
    });
  }

  Future<void> _play() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _startError = null;
    });
    final r = await Result.guard(_api.start);
    if (!mounted) return;
    final id = r.dataOrNull?.matchId;
    if (id != null) return context.go(AppRoutes.matchWithId(id));
    // Kural reddi (hafta bitti, on maç oynandı): güncel durum gösterilir
    final rule = r.errorOrNull?.type == AppErrorType.gameRule;
    if (rule) await _load();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!rule) _startError = 'Maç başlatılamadı. Bağlantını kontrol edip yeniden dene.'.tr;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return V21InnerPage(
      title: 'MAÇ SERİSİ'.tr,
      route: AppRoutes.matchSeries,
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
      disabledMessage: 'Maç serisi, ilk maçını oynadıktan sonra açılır.'.tr,
      children: (context, k) => _content(s!, k),
    );
  }

  List<Widget> _content(MatchSeriesState s, double k) {
    final small = V21Type.label(12 * k, weight: FontWeight.w700, color: V21Colors.textMuted, height: 1.4);
    // Süren maç varsa afiş onu, yoksa sıradakini anlatır
    final running = s.matchId == null ? null : s.matches.where((m) => m.played && m.points == null).lastOrNull;
    final now = running ?? s.next;
    final mode = now?.mode;
    return [
      V21EventCard(
        title: s.completed ? 'HAFTA TAMAM'.tr : mode?.title ?? 'MAÇ'.tr,
        tag: s.completed
            ? 'YENİ SERİYE {k}'.trArgs({'k': s.timeLeft})
            : 'MAÇ {n}/{m} · {k}'.trArgs({'n': now?.slot ?? s.total, 'm': s.total, 'k': s.timeLeft}),
        line: s.completed ? 'On maçı da oynadın. Yeni seri pazartesi başlar.'.tr : mode?.rule ?? '',
        icon: s.completed ? Icons.emoji_events_rounded : mode?.icon ?? Icons.stairs_rounded,
        top: s.completed ? V21Colors.goldTop : mode?.top ?? const Color(0xFF35D0FF),
        bottom: s.completed ? const Color(0xFFD06A00) : mode?.bottom ?? const Color(0xFF6B2FD0),
        cards: running == null ? s.topCards : const [],
        done: s.completed,
        scale: k,
        height: 132,
        onTap: null,
      ),
      if (!s.completed) ...[
        SizedBox(height: 14 * k),
        V21GameButton(
          key: const Key('seri-oyna'),
          label: s.matchId != null ? 'MAÇA DÖN'.tr : '{n}. MAÇI OYNA'.trArgs({'n': s.next!.slot}),
          tone: s.matchId != null ? V21ButtonTone.green : V21ButtonTone.gold,
          size: V21ButtonSize.hero,
          scale: k,
          status: _busy ? V21ButtonStatus.loading : V21ButtonStatus.normal,
          onPressed: _play,
        ),
        SizedBox(height: 8 * k),
        Text(
          'Her maç bir kez oynanır. Yarıda bırakılan maç da sayılır.'.tr,
          textAlign: TextAlign.center,
          style: V21Type.label(12 * k, weight: FontWeight.w900, color: V21Colors.goldTop),
        ),
      ],
      if (_startError != null)
        Padding(
          padding: EdgeInsets.only(top: 8 * k),
          child: Semantics(
            liveRegion: true,
            child: Text(_startError!, textAlign: TextAlign.center, style: small.copyWith(color: const Color(0xFFFF8A9B))),
          ),
        ),
      SizedBox(height: 14 * k),
      V21SectionTitle('SERİN'.tr, trailing: '{p} puan'.trArgs({'p': s.score}), scale: k),
      LayoutBuilder(
        builder: (context, c) {
          final gap = 6 * k;
          final w = (c.maxWidth - gap * 4) / 5 - 0.01;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final m in s.matches)
                SizedBox(width: w, child: _Step(match: m, current: m.slot == now?.slot, scale: k)),
            ],
          );
        },
      ),
      if (s.rewardCoins > 0) ...[
        SizedBox(height: 10 * k),
        Row(
          key: const Key('seri-odul'),
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            V21CoinIcon(size: 22 * k),
            SizedBox(width: 6 * k),
            Flexible(
              child: Text(
                switch (s.rewardStatus) {
                  RewardStatus.paid => '{n} altın hesabına eklendi'.trArgs({'n': s.rewardCoins}),
                  RewardStatus.pending => 'Ödülün işleniyor: {n} altın'.trArgs({'n': s.rewardCoins}),
                  RewardStatus.open => 'On maçı da oynayana {n} altın'.trArgs({'n': s.rewardCoins}),
                },
                style: V21Type.label(13 * k, weight: FontWeight.w900, color: V21Colors.goldTop),
              ),
            ),
          ],
        ),
      ],
      SizedBox(height: 6 * k),
      Text('Galibiyet 100 · Beraberlik 50 · Yenilgi 0 puan'.tr, textAlign: TextAlign.center, style: small),
      if (s.cards.isNotEmpty && running == null) ...[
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
      ],
      SizedBox(height: 14 * k),
      ..._rankingSection(s, k, small),
      SizedBox(height: 14 * k),
      Text(
        'Rakibin bot; maçlar ve kartlar bu hafta herkeste aynı. Seri; kartlarını, kupanı ve enerjini değiştirmez.'.tr,
        textAlign: TextAlign.center,
        style: small,
      ),
    ];
  }

  List<Widget> _rankingSection(MatchSeriesState s, double k, TextStyle small) {
    final r = _ranking[_last];
    return [
      V21SectionTitle(
        'SIRALAMA'.tr,
        trailing: r == null || r.players == 0 ? null : '{n} oyuncu'.trArgs({'n': r.players}),
        scale: k,
      ),
      Row(
        children: [
          for (final (last, label) in [(false, 'BU HAFTA'.tr), (true, 'GEÇEN HAFTA'.tr)]) ...[
            if (last) SizedBox(width: 8 * k),
            Expanded(
              child: V21FilterPill(
                key: Key('seri-${last ? 'gecen' : 'bu'}-hafta'),
                label: label,
                selected: _last == last,
                height: 40,
                scale: k,
                onTap: () {
                  setState(() => _last = last);
                  unawaited(_loadRanking(last));
                },
              ),
            ),
          ],
        ],
      ),
      SizedBox(height: 10 * k),
      if (r == null && _rankingFailed)
        V21EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'BAĞLANTI SORUNU'.tr,
          message: 'Bilgi yüklenemedi. Bağlantını kontrol edip tekrar dene.'.tr,
          actionLabel: 'TEKRAR DENE'.tr,
          onAction: () => _loadRanking(_last),
          scale: k,
        )
      else if (r == null)
        const Padding(
          padding: EdgeInsets.all(30),
          child: Center(child: CircularProgressIndicator(color: V21Colors.goldTop)),
        )
      else if (r.top.isEmpty)
        V21EmptyState(
          icon: Icons.emoji_events_rounded,
          title: 'SIRALAMA BOŞ'.tr,
          message: _last ? 'Geçen hafta seriye katılan olmadı.'.tr : 'İlk maçı oyna, haftanın lideri sen ol!'.tr,
          scale: k,
        )
      else ...[
        for (final x in r.top) ...[
          V21Tap(
            onTap: x.me ? null : () => context.push(AppRoutes.playerFor(x.id)),
            child: _rankRow(x.place, x.me ? '{username} (sen)'.trArgs({'username': x.username}) : x.username, x.played, x.score, x.me, x.id, s, k),
          ),
          SizedBox(height: 8 * k),
        ],
        // Listede olmayan oyuncu kendi sırasını yine görür
        if (r.myPlace != null && !r.top.any((x) => x.me))
          _rankRow(r.myPlace!, 'Sen'.tr, r.myPlayed, r.myScore, true, 'ben', s, k),
      ],
    ];
  }

  Widget _rankRow(int place, String name, int played, int score, bool me, String id, MatchSeriesState s, double k) => V21RankRow(
    position: place,
    name: name,
    league: '{n}/{m} maç'.trArgs({'n': played, 'm': s.total}),
    points: score,
    me: me,
    seed: 'oyuncu-$id',
    scale: k,
    seriesPoints: true,
  );
}

/// Serinin bir basamağı: kuralın simgesi; oynanan maçta aldığı puan
class _Step extends StatelessWidget {
  final SeriesMatch match;
  final bool current;
  final double scale;
  const _Step({required this.match, required this.current, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final m = match.mode;
    final p = match.points;
    final done = match.played && p != null;
    return Semantics(
      label: '{n}. maç. {k}. {d}'.trArgs({
        'n': match.slot,
        'k': m?.title ?? '',
        'd': done ? '{p} puan'.trArgs({'p': p}) : (current ? 'SIRADAKİ'.tr : ''),
      }),
      excludeSemantics: true,
      child: Container(
        height: 74 * k,
        padding: EdgeInsets.symmetric(horizontal: 4 * k),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12 * k),
          border: Border.all(color: current ? V21Colors.goldTop : V21Colors.ink, width: (current ? 3 : 2) * k),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: switch (p) {
              100 => const [V21Colors.progressGreen, V21Colors.progressGreenDark],
              50 => const [V21Colors.goldTop, Color(0xFFD06A00)],
              0 => const [Color(0xFF5A4A86), Color(0xFF2A1D4F)],
              _ => [m?.top ?? V21Colors.panelHigh, m?.bottom ?? V21Colors.panel],
            },
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              child: Text(
                '{n}. MAÇ'.trArgs({'n': match.slot}),
                style: V21Type.label(10 * k, weight: FontWeight.w900, shadows: V21Type.inkShadow(k * 0.5)),
              ),
            ),
            SizedBox(height: 3 * k),
            Icon(
              switch (p) { 100 => Icons.check_rounded, 50 => Icons.drag_handle_rounded, 0 => Icons.close_rounded, _ => m?.icon },
              size: 24 * k,
              color: Colors.white,
            ),
            if (done) Text('+$p', style: V21Type.title(14 * k, shadows: V21Type.inkShadow(k * 0.5))),
          ],
        ),
      ),
    );
  }
}

/// Sıralama sayfasındaki afiş (yeni düzen); seri kapalıyken yer kaplamaz
class V21SeriesStrip extends StatefulWidget {
  final double scale;
  const V21SeriesStrip({super.key, required this.scale});

  @override
  State<V21SeriesStrip> createState() => _V21SeriesStripState();
}

class _V21SeriesStripState extends State<V21SeriesStrip> {
  MatchSeriesState _s = const MatchSeriesState();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!getIt.isRegistered<ApiClient>()) return;
    final s = (await Result.guard(MatchSeriesApi(getIt<ApiClient>()).state)).dataOrNull;
    if (mounted && s != null) setState(() => _s = s);
  }

  @override
  Widget build(BuildContext context) => !_s.open
      ? const SizedBox.shrink()
      : Padding(
          padding: EdgeInsets.only(bottom: 12 * widget.scale),
          child: V21SeriesCard(
            key: const Key('siralama-seri'),
            state: _s,
            scale: widget.scale,
            onTap: () async {
              await context.push(AppRoutes.matchSeries);
              await _load();
            },
          ),
        );
}
