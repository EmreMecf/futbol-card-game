import '../../../features/items/cosmetics/equipped_cosmetics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/auth/session_manager.dart';
import '../../../core/di/injection.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../features/auth/presentation/viewmodel/auth_view_model.dart';
import '../../../features/chests/presentation/viewmodel/chests_view_model.dart';
import '../../../features/chests/domain/chest_texts.dart';
import '../../../features/home/presentation/viewmodel/home_view_model.dart';
import '../../../features/hub/arena_hub.dart';
import '../../../features/hub/hub_play.dart';
import '../../../features/season/presentation/viewmodel/season_view_model.dart';
import '../../ui_v21.dart';
import 'v21_captain_strip.dart';
import 'v21_tournament_strip.dart';
import 'v21_cup_strip.dart';
import 'v21_daily_strip.dart';
import '../match/v21_match_energy.dart';
import 'v21_home_nav.dart';
import 'v21_hub_parts.dart';
import '../social/v21_hub_social.dart' show V21TopPlayers;
import '../../web/web_kit.dart';
import '../../web/web_screens.dart';
import '../../../core/l10n/app_language.dart';

/// V2.1 ANA SAYFA (referans `assets/v21/screens/home.png`, 390×844).
///
///   üst başlık   sezon kademesi · kullanıcı adı · altın
///   lig rozeti   M2 · MASTER 2 · 1.825 · ilerleme
///   kahraman     stadyum + maskot (dekoratif görsel)
///   MAÇA BAŞLA   eşleşmeye götürür (devam eden maç varsa MAÇA DÖN)
///   sandıklar    4 yuva: sayaç / süre / boş
///   alt menü     KARTLAR · KADRO · ARENA · MAĞAZA · SEZON
///
/// VERİ — tamamı sunucudan, mevcut ViewModel'lerle:
///   * kullanıcı adı, altın          SessionManager (oturum, /api/auth/me)
///   * lig, puan, ilerleme           HomeViewModel → /api/leaderboard/rank
///   * seviye dairesi + çubuk        SeasonViewModel → /api/season (kademe)
///   * sandık yuvaları ve sayaçlar   ChestsViewModel → /api/chests (sunucu saati)
///   * devam eden maç                AuthViewModel.activeMatchId
/// Bir kaynak yoksa (kapalı ekonomi, hata, test) o parça yer tutucu çizer
/// ya da gizlenir; hiçbir sayı uydurulmaz.
class V21HomeScreen extends StatelessWidget {
  const V21HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<HomeViewModel>(create: (_) => getIt<HomeViewModel>()..load()),
        if (getIt.isRegistered<ChestsViewModel>())
          ChangeNotifierProvider<ChestsViewModel>(create: (_) => getIt<ChestsViewModel>()..load()),
        if (getIt.isRegistered<SeasonViewModel>())
          ChangeNotifierProvider<SeasonViewModel>(create: (_) => getIt<SeasonViewModel>()..load()),
      ],
      child: Theme(data: V21Theme.data(context), child: const _HomeBody()),
    );
  }
}

/// Sağlayıcı yoksa (test, kapalı servis) null
T? _maybeWatch<T>(BuildContext context) {
  try {
    return context.watch<T>();
  } on ProviderNotFoundException {
    return null;
  }
}

T? _maybeRead<T>(BuildContext context) {
  try {
    return context.read<T>();
  } on ProviderNotFoundException {
    return null;
  }
}

class _HomeBody extends StatefulWidget {
  const _HomeBody();

  @override
  State<_HomeBody> createState() => _HomeBodyState();
}

class _HomeBodyState extends State<_HomeBody> {
  @override
  void initState() {
    super.initState();
    chestInventoryChanged.addListener(_refreshChests);
    // Altın ve devam eden maç bilgisi maç/mağaza sonrası değişmiş olabilir
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _maybeRead<AuthViewModel>(context)?.refreshProfile();
      EquippedCosmetics.current?.refresh();
      if (getIt.isRegistered<ApiClient>()) ArenaHub.refresh(getIt<ApiClient>());
    });
  }

  @override
  void dispose() {
    chestInventoryChanged.removeListener(_refreshChests);
    super.dispose();
  }

  void _refreshChests() {
    if (mounted) _maybeRead<ChestsViewModel>(context)?.refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (v21IsWeb(context)) return const WebHome();
    return ValueListenableBuilder(
      valueListenable: ArenaHub.enabled,
      builder: (context, hub, _) => V21ScreenLayout(
        wide: hub,
        body: (context, sc) => hub
            ? V21HubEvents(
                builder: (context, events) => _HomeContent(scale: sc.s, hub: events),
              )
            : _HomeContent(scale: sc.s),
        bottomNavigation: (context, sc) => V21HomeNav(currentRoute: AppRoutes.home, scale: sc.s),
      ),
    );
  }
}

class _HomeContent extends StatelessWidget {
  final double scale;

  /// 106: yeni düzenin etkinlikleri; null: eski düzen
  final HubEvents? hub;
  const _HomeContent({required this.scale, this.hub});

  /// Yeni düzende [KADRO][MAÇA BAŞLA][MODLAR], eskide yalnız düğme
  Widget _play(double k) => switch (hub) {
    null => _PlayButton(scale: k),
    final h => V21HubPlayRow(play: _HubPlayButton(events: h, scale: k), events: h, scale: k),
  };

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final chests = _maybeWatch<ChestsViewModel>(context);
    final env = chests?.inventory;
    // Ekonomi kapalıysa ya da sandık servisi yoksa şerit hiç çizilmez
    final showChests = chests != null && (env == null ? chests.isLoading : env.enabled);

    // Yatay tablet ve masaüstü: solda kahraman ve düğme, sağda günlük + sandıklar
    final sc = V21Scale.of(context);
    if (sc.isExpanded) {
      // Yeni düzende geniş masaüstü: solda etkinlikler ve görevler, ortada
      // kahraman ve düğme, sağda sandıklar ve en iyi oyuncular
      final threeColumns = hub != null && sc.wideWidth >= V21Metrics.wideBreakpoint * k;
      final activities = [
        if (hub case final h?) ...[
          V21HubEventRow(events: h, scale: k, stacked: true),
          V21HubMissions(missions: _maybeWatch<SeasonViewModel>(context)?.missions?.period('daily') ?? const [], scale: k),
        ],
      ];
      return Padding(
        padding: EdgeInsets.fromLTRB(16 * k, 0, 16 * k, 16 * k),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Header(),
            SizedBox(height: 8 * k),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (threeColumns) ...[
                    SizedBox(
                      width: 310 * k,
                      child: SingleChildScrollView(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: activities),
                      ),
                    ),
                    SizedBox(width: 16 * k),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Align(alignment: Alignment.centerLeft, child: _League()),
                        SizedBox(height: 8 * k),
                        Expanded(
                          child: ClipRRect(borderRadius: BorderRadius.circular(16 * k), child: _HeroWithEnergy(scale: k, hub: hub != null)),
                        ),
                        SizedBox(height: 10 * k),
                        _play(k),
                      ],
                    ),
                  ),
                  SizedBox(width: 16 * k),
                  // Sağ sütun lig rozetinin hizasından başlar: başlıklı
                  // sandık paneli (2×2 büyük yuva) ve altında günlük şerit
                  SizedBox(
                    width: (threeColumns ? 310 : 350) * k,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (showChests) ...[
                            _ChestPanel(vm: chests, scale: k),
                            SizedBox(height: 12 * k),
                          ],
                          V21DailyStrip(scale: k, sidePadding: 0),
                          if (hub != null) ...[
                            SizedBox(height: 10 * k),
                            if (threeColumns) V21TopPlayers(scale: k, count: 3) else ...activities,
                          ] else ...[
                            V21CupStrip(scale: k, sidePadding: 0),
                            V21CaptainStrip(scale: k, sidePadding: 0, whenClosed: V21TournamentStrip(scale: k, sidePadding: 0)),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Header(),
        SizedBox(height: 14 * k),
        Padding(
          padding: EdgeInsets.only(left: (hub != null ? 12 : V21Metrics.leagueBadgeLeft) * k, right: 12 * k),
          child: Row(
            children: [
              const _League(),
              const Spacer(),
              // Yeni düzende kahramanın üstü kısayollara kalır
              if (hub != null) V21MatchEnergyPill(scale: k),
            ],
          ),
        ),
        SizedBox(height: 2 * k),
        Expanded(child: _HeroWithEnergy(scale: k, hub: hub != null, energy: hub == null)),
        // Düğmenin iki yanında stadyum zemini (referans x=5..35 sütunu)
        DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF2E4A2B), Color(0xFF4C497E), Color(0xFF292F3D), Color(0xFF1F1D44)],
              stops: [0, 0.48, 0.72, 1],
            ),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: (hub != null ? 12 : V21Metrics.primaryButtonSide) * k),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hub case final h?) V21HubEventRow(events: h, scale: k),
                _play(k),
              ],
            ),
          ),
        ),
        V21DailyStrip(scale: k),
        if (hub == null) ...[
          V21CupStrip(scale: k),
          V21CaptainStrip(scale: k, whenClosed: V21TournamentStrip(scale: k)),
        ],
        if (showChests) ...[
          SizedBox(height: 8 * k),
          _ChestRow(vm: chests, scale: k),
          SizedBox(height: 9 * k),
        ] else
          SizedBox(height: 16 * k),
      ],
    );
    return Stack(
      children: [
        // Gece göğü + projektörler (header ve lig rozetinin arkası)
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 172 * k,
          child: V21StadiumSky(scale: k, theme: EquippedCosmetics.current?.stadium),
        ),
        Positioned.fill(child: column),
      ],
    );
  }
}

// ====================================================================
// Üst başlık: sezon kademesi + kullanıcı + altın
// ====================================================================
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final k = V21Scale.of(context).s;
    final user = _maybeWatch<SessionManager>(context)?.user;
    final season = _maybeWatch<SeasonViewModel>(context)?.overview;
    final hasSeason = season != null && season.enabled;
    return V21GameHeader(
      scale: k,
      username: user?.username ?? '',
      // Giyilen profil çerçevesi seviye dairesinin çevresinde
      userId: user?.id,
      level: hasSeason ? season.tier : null,
      levelProgress: hasSeason ? season.tierProgress.clamp(0.0, 1.0) : null,
      levelMeaning: 'Sezon kademesi'.tr,
      onProfileTap: () => context.push(AppRoutes.profile),
      trailing: [
        // 056: elmas — mağazadaki elmas bölümüne götürür
        V21ResourcePill.gems(scale: k, gems: user == null ? null : user.gems + user.paidGems, onTap: () => context.go(AppRoutes.store)),
        V21ResourcePill.coins(scale: k, coins: user?.coins, onTap: () => context.go(AppRoutes.store)),
      ],
    );
  }
}

// ====================================================================
// Lig rozeti (gerçek basamak)
// ====================================================================
class _League extends StatelessWidget {
  const _League();

  @override
  Widget build(BuildContext context) {
    final k = V21Scale.of(context).s;
    final PlayerRank? r = context.watch<HomeViewModel>().rank;
    String? detail;
    if (r != null) {
      detail = r.isTopTier || r.nextLabel == null ? 'En üst ligdesin'.tr : '{pointsToNext} puan sonra {nextLabel}'.trArgs({'pointsToNext': r.pointsToNext, 'nextLabel': r.nextLabel});
    }
    return V21LeagueBadge(
      scale: k,
      code: r == null ? null : V21LeagueBadge.shortCode(r.leagueCode, r.division),
      title: r == null ? null : V21Format.upper(r.label),
      points: r?.mmr,
      progress: r == null ? 0 : (r.isTopTier ? 1 : r.progress),
      detail: detail,
      onTap: () => context.push(AppRoutes.leagueTiers),
    );
  }
}

// ====================================================================
// Kahraman görseli (dekoratif; dokunma alanı YOK)
// ====================================================================
/// 092: maç enerjisi hapı kahraman görselinin sağ üst köşesinde
class _HeroWithEnergy extends StatelessWidget {
  final double scale;

  /// 106: iki yanda kısayol düğmeleri
  final bool hub;
  final bool energy;
  const _HeroWithEnergy({required this.scale, this.hub = false, this.energy = true});

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const _Hero(),
      if (hub) V21HubShortcuts(scale: scale),
      if (energy)
        // Geniş yerleşimde kısayolların arasında, ortada
        hub
            ? Align(alignment: Alignment.topCenter, child: Padding(padding: EdgeInsets.only(top: 8 * scale), child: V21MatchEnergyPill(scale: scale)))
            : Positioned(top: 8 * scale, right: 12 * scale, child: V21MatchEnergyPill(scale: scale)),
    ],
  );
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ShaderMask(
        // Üst kenar zeminle yumuşak birleşsin
        shaderCallback: (rect) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00FFFFFF), Color(0xFFFFFFFF)],
          stops: [0, 0.07],
        ).createShader(rect),
        blendMode: BlendMode.dstIn,
        child: Image.asset(
          V21Assets.homeHero,
          fit: BoxFit.cover,
          alignment: const Alignment(0, -0.35),
          filterQuality: FilterQuality.medium,
          width: double.infinity,
          height: double.infinity,
        ),
      ),
    );
  }
}

// ====================================================================
// MAÇA BAŞLA / MAÇA DÖN
// ====================================================================
class _PlayButton extends StatelessWidget {
  final double scale;
  const _PlayButton({required this.scale});

  @override
  Widget build(BuildContext context) {
    final activeMatch = _maybeWatch<AuthViewModel>(context)?.activeMatchId;
    if (activeMatch != null) {
      return V21GameButton(
        label: 'MAÇA DÖN'.tr,
        size: V21ButtonSize.hero,
        tone: V21ButtonTone.green,
        scale: scale,
        semanticsLabel: 'Maça dön: devam eden maçın var'.tr,
        onPressed: () => context.push(AppRoutes.matchWithId(activeMatch)),
      );
    }
    return V21GameButton(
      label: 'MAÇA BAŞLA'.tr,
      size: V21ButtonSize.hero,
      scale: scale,
      onPressed: () => context.go(AppRoutes.matchmaking),
    );
  }
}

/// Yeni düzen: düğme oyuncunun durumuna göre tek bir iş önerir; nedeni üstünde
/// yazar. Dereceli maç MODLAR listesinde her zaman durur.
class _HubPlayButton extends StatelessWidget {
  final HubEvents events;
  final double scale;
  const _HubPlayButton({required this.events, required this.scale});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: matchEnergyController() ?? kAlwaysDismissedAnimation,
    builder: (context, _) {
      final k = scale;
      if (_maybeWatch<AuthViewModel>(context)?.activeMatchId != null) return _PlayButton(scale: k);
      final home = context.watch<HomeViewModel>();
      final play = HubPlay.of(
        hasMatches: events.loading ? null : home.hasMatches,
        lastMatchAt: home.lastMatchAt,
        energyEmpty: matchEnergyController()?.value?.isEmpty,
        daily: events.daily,
        series: events.series,
        now: DateTime.now(),
      );
      final daily = events.daily.open;
      final (label, hint, route) = switch (play) {
        HubPlay.ranked => ('MAÇA BAŞLA'.tr, null, AppRoutes.matchmaking),
        HubPlay.firstMatch => ('İLK MAÇINA BAŞLA'.tr, null, AppRoutes.matchmaking),
        HubPlay.returning => ('GÜNÜN MAÇI'.tr, 'Tekrar hoş geldin! Hazır kartlarla ısın, puanın değişmez.'.tr, AppRoutes.dailyMatch),
        HubPlay.freeEvent => (
          daily ? 'GÜNÜN MAÇI'.tr : 'MAÇ SERİSİ'.tr,
          'Enerjin bitti. Bu maç enerji istemez.'.tr,
          daily ? AppRoutes.dailyMatch : AppRoutes.matchSeries,
        ),
        HubPlay.noEnergy => ('MAÇA BAŞLA'.tr, 'Enerjin bitti. Antrenman ve arkadaş maçı enerji istemez.'.tr, AppRoutes.matchmaking),
      };
      final button = V21GameButton(
        label: label,
        size: V21ButtonSize.hero,
        scale: k,
        semanticsLabel: hint == null ? null : '$label. $hint',
        onPressed: () async {
          if (route == AppRoutes.matchmaking) return context.go(route);
          await context.push(route);
          await events.reload();
        },
      );
      if (hint == null) return button;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Text(
              hint,
              key: const Key('ana-dugme-neden'),
              textAlign: TextAlign.center,
              maxLines: 2,
              style: V21Type.label(12 * k, weight: FontWeight.w800, shadows: V21Type.inkShadow(k * 0.5)),
            ),
          ),
          SizedBox(height: 4 * k),
          button,
        ],
      );
    },
  );
}

// ====================================================================
// Sandık yuvaları (sunucu saatine göre sayaç)
// ====================================================================
/// Geniş yerleşim: başlıklı panelde 2×2 büyük sandık yuvası
class _ChestPanel extends StatelessWidget {
  final ChestsViewModel vm;
  final double scale;
  const _ChestPanel({required this.vm, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return V21GamePanel(
      scale: k,
      padding: EdgeInsets.fromLTRB(12 * k, 12 * k, 12 * k, 14 * k),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.inventory_2_rounded, size: 20 * k, color: V21Colors.goldTop),
              SizedBox(width: 8 * k),
              Expanded(
                child: Text('SANDIKLAR'.tr, style: V21Type.title(20 * k, shadows: V21Type.inkShadow(k * 0.6))),
              ),
              V21Tap(
                onTap: () => context.push(AppRoutes.chests).then((_) => vm.refresh()),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4 * k, vertical: 4 * k),
                  child: Text(
                    '${'TÜMÜ'.tr} ›',
                    style: V21Type.label(13 * k, weight: FontWeight.w900, color: V21Colors.goldTop),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 6 * k),
          _ChestRow(vm: vm, scale: k * 1.25, perRow: 2, side: 0),
        ],
      ),
    );
  }
}

class _ChestRow extends StatelessWidget {
  final ChestsViewModel vm;
  final double scale;

  /// Satır başına yuva (null: hepsi tek satırda)
  final int? perRow;

  /// Yan boşluk (null: telefon ölçüsü)
  final double? side;
  const _ChestRow({required this.vm, required this.scale, this.perRow, this.side});

  static Color accentFor(String type) => switch (type) {
    ChestTypes.legend => V21Colors.rarityLegend,
    ChestTypes.gold => V21Colors.rarityGold,
    ChestTypes.silver => V21Colors.raritySilver,
    _ => V21Colors.rarityBronze,
  };

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final env = vm.inventory;
    final count = env?.slotCount ?? 4;
    void open() => context.push(AppRoutes.chests).then((_) => vm.refresh());

    Widget slot(int no) {
      if (env == null) {
        return V21ChestSlot(state: V21ChestSlotState.loading, semanticsLabel: 'Sandık yuvası {no} yükleniyor'.trArgs({'no': no}), scale: k);
      }
      final c = env.slot(no);
      if (c == null) {
        return V21ChestSlot(
          state: V21ChestSlotState.empty,
          semanticsLabel: 'Sandık yuvası {no} boş'.trArgs({'no': no}),
          onTap: open,
          scale: k,
        );
      }
      final type = V21Format.upper(c.typeName);
      if (c.isUnlocking) {
        final left = V21Format.countdown(vm.remaining(c) ?? Duration.zero);
        return V21ChestSlot(
          state: V21ChestSlotState.unlocking,
          label: 'AÇILIYOR'.tr,
          footer: left,
          accent: V21Colors.success,
          tier: c.chestType,
          semanticsLabel: '{typeName} sandık açılıyor, kalan {left}'.trArgs({'typeName': c.typeName, 'left': left}),
          onTap: open,
          scale: k,
        );
      }
      if (c.isReady) {
        return V21ChestSlot(
          state: V21ChestSlotState.ready,
          label: 'HAZIR'.tr,
          footer: 'AÇ!'.tr,
          accent: accentFor(c.chestType),
          tier: c.chestType,
          semanticsLabel: '{typeName} sandık açılmaya hazır'.trArgs({'typeName': c.typeName}),
          onTap: open,
          scale: k,
        );
      }
      final sure = V21Format.shortDuration(c.unlockSeconds);
      return V21ChestSlot(
        state: V21ChestSlotState.sealed,
        label: type,
        footer: sure,
        accent: accentFor(c.chestType),
        tier: c.chestType,
        semanticsLabel: '{typeName} sandık, açılma süresi {sure}'.trArgs({'typeName': c.typeName, 'sure': sure}),
        onTap: open,
        scale: k,
      );
    }

    final n = perRow ?? count;
    final gap = V21Metrics.chestSlotGap * k;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: side ?? V21Metrics.chestRowSide * k),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var start = 1; start <= count; start += n) ...[
            if (start > 1) SizedBox(height: gap),
            Row(
              children: [
                for (var i = start; i < start + n; i++) ...[
                  if (i > start) SizedBox(width: gap),
                  // Son satır eksikse boş yer tutucu, yuvalar aynı genişlikte kalır
                  Expanded(child: i <= count ? slot(i) : const SizedBox.shrink()),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}
