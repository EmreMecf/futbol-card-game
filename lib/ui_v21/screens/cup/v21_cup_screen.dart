import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/result.dart';
import '../../../features/cup/weekend_cup.dart';
import '../../ui_v21.dart';

/// 100 — BRONZ KUPASI: hafta sonu, eşit hazır kartlarla bota karşı üç bölüm.
class V21CupScreen extends StatefulWidget {
  /// Yalnız testler
  @visibleForTesting
  final CupApi? debugApi;
  const V21CupScreen({super.key, this.debugApi});

  @override
  State<V21CupScreen> createState() => _V21CupScreenState();
}

class _V21CupScreenState extends State<V21CupScreen> with WidgetsBindingObserver {
  late final CupApi _api = widget.debugApi ?? CupApi(getIt<ApiClient>());
  CupState? _s;
  String? _error;
  bool _busy = false;
  String? _startError;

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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) unawaited(_load());
  }

  Future<void> _load() async {
    final r = await Result.guard(_api.state);
    if (!mounted) return;
    setState(() {
      // Bağlantı koparsa eldeki durum ekranda kalır
      _s = r.dataOrNull ?? _s;
      _error = r.errorOrNull?.message;
    });
  }

  Future<void> _retry() async {
    setState(() => _error = null);
    await _load();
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
    // Kural reddi (süre bitti, etkinlik kapandı): güncel durum gösterilir
    if (r.errorOrNull?.type == AppErrorType.gameRule) await _load();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (r.errorOrNull?.type != AppErrorType.gameRule) {
        _startError = 'Maç başlatılamadı. Bağlantını kontrol edip yeniden dene.'.tr;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return V21InnerPage(
      title: 'BRONZ KUPASI'.tr,
      route: AppRoutes.weekendCup,
      fallbackRoute: AppRoutes.home,
      showNavigation: false,
      state: s == null
          ? (_error == null ? V21PageState.loading : V21PageState.error)
          : s.open
          ? V21PageState.ready
          : V21PageState.disabled,
      errorMessage: _error,
      onRetry: _retry,
      disabledTitle: 'ETKİNLİK KAPALI'.tr,
      disabledMessage: 'Hafta sonu etkinliği ilk maçından sonra açılır.'.tr,
      children: (context, k) => _content(s!, k),
    );
  }

  TextStyle _text(double k, {Color color = Colors.white, double size = 14}) =>
      V21Type.label(size * k, weight: FontWeight.w700, color: color, height: 1.4);

  List<Widget> _content(CupState s, double k) {
    final muted = _text(k, color: V21Colors.textMuted, size: 12);
    final playable = s.matchId != null || (s.live && !s.completed);
    return [
      Icon(Icons.emoji_events_rounded, size: 64 * k, color: const Color(0xFFD08A4E)),
      SizedBox(height: 4 * k),
      Text(
        s.live
            ? 'Bitmesine {k} var'.trArgs({'k': s.timeLeft})
            : 'Sıradaki etkinliğe {k} var'.trArgs({'k': s.timeLeft}),
        key: const Key('kupa-sure'),
        textAlign: TextAlign.center,
        style: V21Type.label(16 * k, weight: FontWeight.w900, color: V21Colors.goldTop),
      ),
      SizedBox(height: 4 * k),
      Text(
        'Her hafta sonu üç bölüm. Rakibin bot, iki tarafın kartları aynı.'.tr,
        textAlign: TextAlign.center,
        style: _text(k),
      ),
      if (s.badge) ...[
        SizedBox(height: 6 * k),
        Text('Bronz Kupası rozeti senin. Profilinde görünür.'.tr, textAlign: TextAlign.center, style: _text(k, color: V21Colors.successText)),
      ],
      SizedBox(height: 12 * k),
      if (s.live)
        for (var i = 1; i <= s.stages; i++) ...[_stage(s, i, k), SizedBox(height: 6 * k)],
      SizedBox(height: 8 * k),
      if (_startError != null)
        Padding(
          padding: EdgeInsets.only(bottom: 8 * k),
          child: Semantics(
            liveRegion: true,
            child: Text(_startError!, textAlign: TextAlign.center, style: _text(k, color: const Color(0xFFFF8A9B))),
          ),
        ),
      if (playable)
        V21GameButton(
          key: const Key('kupa-oyna'),
          label: s.matchId != null ? 'MAÇA DÖN'.tr : 'BÖLÜM {n} · OYNA'.trArgs({'n': s.stageWon + 1}),
          scale: k,
          status: _busy ? V21ButtonStatus.loading : V21ButtonStatus.normal,
          onPressed: _play,
        )
      else if (s.live)
        Text('Üç bölümü de kazandın. Yeni kupa gelecek hafta sonu.'.tr, textAlign: TextAlign.center, style: _text(k, color: V21Colors.goldTop)),
      if (s.live && s.cards.isNotEmpty) ...[
        SizedBox(height: 14 * k),
        Semantics(header: true, child: Text('HAZIR KADRON'.tr, style: V21Type.title(18 * k, color: V21Colors.goldTop))),
        SizedBox(height: 8 * k),
        Wrap(
          spacing: 6 * k,
          runSpacing: 6 * k,
          alignment: WrapAlignment.center,
          children: [
            for (final c in s.cards)
              V21PlayerCard(name: c.name, artKey: c.slug, position: c.position, tier: c.tier, power: c.power, width: 72 * k),
          ],
        ),
      ],
      SizedBox(height: 14 * k),
      Text(
        'Hazır kartlar yalnız bu maç içindir; koleksiyonuna eklenmez, kendi kartların kullanılmaz. Puan, enerji ve kart kaybı yok. Kaybedersen aynı bölümü ücretsiz yeniden oynarsın. Süre bitmeden başlattığın maç sayılır.'.tr,
        textAlign: TextAlign.center,
        style: muted,
      ),
      SizedBox(height: 16 * k),
    ];
  }

  Widget _stage(CupState s, int n, double k) {
    final won = n <= s.stageWon;
    final next = n == s.stageWon + 1;
    final name = switch (n) { 1 => 'Bronz kartlar'.tr, 2 => 'Gümüş kartlar'.tr, _ => 'Altın kartlar'.tr };
    return MergeSemantics(
      child: V21GamePanel(
        style: V21PanelStyle.slot,
        scale: k,
        padding: EdgeInsets.symmetric(horizontal: 12 * k, vertical: 9 * k),
        child: Row(
          children: [
            Icon(
              won ? Icons.check_circle_rounded : (next ? Icons.play_circle_fill_rounded : Icons.lock_rounded),
              size: 24 * k,
              color: won ? V21Colors.successText : (next ? V21Colors.goldTop : V21Colors.textMuted),
            ),
            SizedBox(width: 10 * k),
            Expanded(child: Text('${'BÖLÜM {n}'.trArgs({'n': n})} · $name', style: _text(k))),
            SizedBox(width: 6 * k),
            Text(
              won ? 'KAZANILDI'.tr : (next ? 'SIRADAKİ'.tr : 'KİLİTLİ'.tr),
              style: _text(k, size: 12, color: won ? V21Colors.successText : (next ? V21Colors.goldTop : V21Colors.textMuted)),
            ),
          ],
        ),
      ),
    );
  }
}
