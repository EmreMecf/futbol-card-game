import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/audio/game_audio.dart';
import '../../../core/router/app_routes.dart';
import '../../../features/hub/arena_hub.dart';
import '../../components/v21_bottom_navigation.dart';
import '../../components/v21_filters.dart';
import '../../components/v21_side_navigation.dart';
import '../../layouts/v21_screen_layout.dart';
import '../../../core/l10n/app_language.dart';

/// V2.1 alt menüsünün uygulama rotalarına bağlanmış hâli.
///
/// Referans: KARTLAR · KADRO · ARENA · MAĞAZA · SEZON. "ARENA" ana
/// sayfadır (maça başlama düğmesi orada).
class V21HomeNav extends StatelessWidget {
  final String currentRoute;
  final double scale;

  /// İç ekranlarda vurgulanacak üst sekme (ör. Gelişim → KARTLAR). Null ise
  /// [currentRoute] bir sekmeyse o vurgulanır, değilse hiçbiri.
  final String? highlightRoute;
  const V21HomeNav({super.key, required this.currentRoute, this.scale = 1, this.highlightRoute});

  /// Getter: etiketler her çizimde oyuncunun dilinde okunur
  /// 106: yeni düzende KADRO, KARTLAR sekmesinin içindedir; yerine SOSYAL gelir
  static List<V21NavItem> get items => ArenaHub.enabled.value
      ? V21BottomNavigation.hubItems(
          store: AppRoutes.store,
          cards: AppRoutes.collection,
          arena: AppRoutes.home,
          season: AppRoutes.season,
          social: AppRoutes.social,
        )
      : V21BottomNavigation.standardItems(
          cards: AppRoutes.collection,
          squad: AppRoutes.deck,
          arena: AppRoutes.home,
          store: AppRoutes.store,
          season: AppRoutes.season,
        );

  /// Geniş ekranda yan menüde görünen ek sayfalar
  static List<V21SideLink> get sideLinks => [
    V21SideLink(label: 'SANDIKLAR'.tr, icon: Icons.inventory_2_rounded, route: AppRoutes.chests),
    V21SideLink(label: 'SIRALAMA'.tr, icon: Icons.leaderboard_rounded, route: AppRoutes.leaderboard),
    V21SideLink(label: 'KART TAKASI'.tr, icon: Icons.swap_horiz_rounded, route: AppRoutes.sbc),
    if (ArenaHub.enabled.value)
      V21SideLink(label: 'KADRO'.tr, icon: Icons.groups_rounded, route: AppRoutes.deck)
    else
      V21SideLink(label: 'ARKADAŞLAR'.tr, icon: Icons.people_alt_rounded, route: AppRoutes.social),
    V21SideLink(label: 'ARKADAŞ MAÇI'.tr, icon: Icons.group_add_rounded, route: AppRoutes.friends),
    V21SideLink(label: 'PROFİL'.tr, icon: Icons.person_rounded, route: AppRoutes.profile),
    V21SideLink(label: 'AYARLAR'.tr, icon: Icons.settings_rounded, route: AppRoutes.settings),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([ArenaHub.enabled, ArenaHub.seasonBadge, ArenaHub.socialBadge]),
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final badges = {
      if (ArenaHub.enabled.value) ...{
        AppRoutes.season: ArenaHub.seasonBadge.value,
        AppRoutes.social: ArenaHub.socialBadge.value,
      },
    };
    final items = V21HomeNav.items;
    // Yeni düzende kadro, KARTLAR sekmesinin ikinci yüzüdür
    final target = highlightRoute ?? (ArenaHub.enabled.value && currentRoute == AppRoutes.deck ? AppRoutes.collection : currentRoute);
    final active = items.indexWhere((i) => i.route == target);
    void select(int i) {
      final route = items[i].route;
      if (route == currentRoute) return;
      GameAudio.sfx(Sfx.tab);
      context.go(route);
    }

    if (V21NavPlacement.isSide(context)) {
      return V21SideNavigation(
        items: items,
        activeIndex: active,
        badges: badges,
        onSelect: select,
        links: sideLinks,
        activeLink: currentRoute,
        onLink: (l) {
          if (l.route == currentRoute) return;
          GameAudio.sfx(Sfx.tab);
          context.go(l.route);
        },
      );
    }
    return V21BottomNavigation(items: items, activeIndex: active, scale: scale, onSelect: select, badges: badges);
  }
}

/// KARTLARIM | KADROM geçişi (yeni düzen). Eski düzende yer kaplamaz.
class V21CardsSwitch extends StatelessWidget {
  final String current;
  final double scale;

  /// Geçmeden önce sorulacak soru (ör. kaydedilmemiş kadro). false: kal.
  final Future<bool> Function()? confirm;
  const V21CardsSwitch({super.key, required this.current, required this.scale, this.confirm});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: ArenaHub.enabled,
    builder: (context, on, _) => !on
        ? const SizedBox.shrink()
        : Padding(
            padding: EdgeInsets.fromLTRB(12 * scale, 10 * scale, 12 * scale, 0),
            child: Row(
              children: [
                for (final (route, label) in [
                  (AppRoutes.collection, 'KARTLARIM'.tr),
                  (AppRoutes.deck, 'KADROM'.tr),
                ]) ...[
                  if (route != AppRoutes.collection) SizedBox(width: 8 * scale),
                  Expanded(
                    child: V21FilterPill(
                      key: Key('gecis-$route'),
                      label: label,
                      selected: route == current,
                      height: 40,
                      scale: scale,
                      onTap: () async {
                        if (route == current) return;
                        if (confirm != null && !await confirm!()) return;
                        if (!context.mounted) return;
                        GameAudio.sfx(Sfx.tab);
                        context.go(route);
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
  );
}
