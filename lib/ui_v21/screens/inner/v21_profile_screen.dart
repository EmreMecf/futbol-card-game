import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/di/injection.dart';
import '../../../core/router/app_routes.dart';
import '../../../features/emotes/emote_api.dart';
import '../../../features/hub/arena_hub.dart';
import '../../../features/items/cosmetics/equipped_cosmetics.dart';
import '../../../features/items/domain/items_repository.dart';
import '../../../features/profile/domain/achievements.dart';
import '../../../features/profile/presentation/viewmodel/profile_view_model.dart';
import '../../../features/social/social_api.dart';
import '../../../ui_v21/components/v21_cosmetics.dart';
import '../../ui_v21.dart';
import '../albums/v21_showcase.dart';
import '../home/v21_hub_parts.dart';
import '../social/v21_social_screens.dart';
import 'v21_avatar_picker.dart';
import 'v21_leaderboard_screen.dart';
import '../../../features/items/presentation/viewmodel/items_view_model.dart';
import '../../../core/l10n/app_language.dart';

/// V2.1 PROFİL (referans `assets/v21/screens/profile.png`).
///
///   ‹ PROFİL
///   ┌ (avatar) testoyuncu  [MASTER 2]  24G · 9M · 2B  ▀▀▀▀░  %69 kazanma ┐
///   (35 MAÇ) (1.825 KUPA) (2.450 ALTIN)
///   BAŞARIMLAR 5/6 — 3 sütun yıldız rozeti (kilitliler soluk + ilerleme)
///   [ AYARLAR ]   + (referansta olmayan, oyunda gerçek) ENVANTER · SIRALAMA
///   SON MAÇLAR
///
/// VERİ: `ProfileViewModel` (mevcut) → oturum (ad, altın, G/M/B, kupa),
/// `/api/leaderboard/rank`, `/api/match/history`; başarımlar bu veriden
/// hesaplanır. Avatar çerçevesi giyilen kozmetikten (`EquippedCosmetics`).
class V21ProfileScreen extends StatelessWidget {
  const V21ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider<ProfileViewModel>(
    create: (_) => getIt<ProfileViewModel>()..initialize(),
    child: const _Body(),
  );
}

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ProfileViewModel>();
    return V21InnerPage(
      title: 'PROFİL'.tr,
      route: AppRoutes.profile,
      fallbackRoute: AppRoutes.home,
      onRefresh: vm.refresh,
      children: (context, k) {
        final u = vm.user;
        final achievements = vm.achievements;
        final hub = ArenaHub.enabled.value;
        return [
          _IdentityCard(vm: vm, scale: k),
          if (getIt.isRegistered<ItemsViewModel>()) ...[
            SizedBox(height: 8 * k),
            V21GameButton(
              key: const Key('avatar-picker'),
              label: 'AVATAR DEĞİŞTİR'.tr,
              tone: V21ButtonTone.purple,
              size: V21ButtonSize.small,
              scale: k * 1.1,
              onPressed: () => showAvatarPicker(context),
            ),
          ],
          SizedBox(height: 12 * k),
          if (hub) ...[
            // Lig ilerlemesi; dokununca lig yolu
            V21Tap(
              key: const Key('profil-lig-karti'),
              onTap: () => context.push(AppRoutes.leagueTiers),
              child: V21RankCard(rank: vm.rank, position: null, scale: k),
            ),
            SizedBox(height: 12 * k),
          ],
          Row(
            children: [
              Expanded(
                child: _StatTile(value: '${vm.totalMatches}', label: 'MAÇ'.tr, color: const Color(0xFF8FC8FF), scale: k),
              ),
              SizedBox(width: 8 * k),
              Expanded(
                child: _StatTile(
                  value: V21Format.thousands(u?.mmr ?? 0),
                  label: 'KUPA'.tr,
                  color: const Color(0xFFFFD45E),
                  scale: k,
                ),
              ),
              SizedBox(width: 8 * k),
              Expanded(
                child: _StatTile(
                  value: V21Format.thousands(u?.coins ?? 0),
                  label: 'ALTIN'.tr,
                  color: const Color(0xFFFFD45E),
                  scale: k,
                ),
              ),
            ],
          ),
          SizedBox(height: 16 * k),
          if (hub) ...[_ProfileShortcuts(scale: k), SizedBox(height: 14 * k), _Favorites(cards: vm.favoriteCards, scale: k)],
          // 101: profil vitrini (özellik kapalıyken yer kaplamaz)
          V21ShowcaseSection(scale: k),
          V21SectionTitle('BAŞARIMLAR {unlockedAchievementCount}/{length}'.trArgs({'unlockedAchievementCount': vm.unlockedAchievementCount, 'length': achievements.length}), scale: k),
          LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth / 3;
              return Wrap(
                runSpacing: 14 * k,
                children: [
                  for (final a in achievements)
                    SizedBox(
                      width: w,
                      child: _Achievement(a: a, scale: k),
                    ),
                ],
              );
            },
          ),
          SizedBox(height: 18 * k),
          if (!hub) ...[
          V21GameButton(
            label: 'AYARLAR'.tr,
            tone: V21ButtonTone.blue,
            size: V21ButtonSize.large,
            scale: k,
            onPressed: () => context.push(AppRoutes.settings),
          ),
          SizedBox(height: 10 * k),
          Row(
            children: [
              if (getIt.isRegistered<ItemsRepository>()) ...[
                Expanded(
                  child: V21GameButton(
                    label: 'ENVANTER'.tr,
                    tone: V21ButtonTone.purple,
                    size: V21ButtonSize.small,
                    scale: k * 1.1,
                    onPressed: () => context.push(AppRoutes.inventory),
                  ),
                ),
                SizedBox(width: 8 * k),
              ],
              Expanded(
                child: V21GameButton(
                  label: 'SIRALAMA'.tr,
                  tone: V21ButtonTone.purple,
                  size: V21ButtonSize.small,
                  scale: k * 1.1,
                  semanticsLabel: 'Lig sıralamasını gör'.tr,
                  onPressed: () => context.go(AppRoutes.leaderboard),
                ),
              ),
            ],
          ),
          // 070: emoji koleksiyonu ve maç destesi
          if (getIt.isRegistered<EmoteApi>()) ...[
            SizedBox(height: 8 * k),
            V21GameButton(
              key: const Key('emojiler-dugmesi'),
              label: 'EMOJİLER'.tr,
              tone: V21ButtonTone.purple,
              size: V21ButtonSize.small,
              scale: k * 1.1,
              onPressed: () => context.push(AppRoutes.emotes),
            ),
          ],
          // 056: arkadaşlar (liste, istekler, oyuncu arama)
          if (getIt.isRegistered<SocialApi>()) ...[
            SizedBox(height: 8 * k),
            V21GameButton(
              key: const Key('arkadaslar-dugmesi'),
              label: 'ARKADAŞLAR'.tr,
              tone: V21ButtonTone.green,
              size: V21ButtonSize.small,
              scale: k * 1.1,
              semanticsLabel: 'Arkadaşlar, istekler ve oyuncu ara'.tr,
              onPressed: () => context.push(AppRoutes.social),
            ),
          ],
          SizedBox(height: 16 * k),
          ],
          V21SectionTitle('SON MAÇLAR'.tr, trailing: '{length} MAÇ'.trArgs({'length': vm.history.length}), scale: k),
          if (vm.history.isNotEmpty && getIt.isRegistered<SocialApi>())
            Padding(
              padding: EdgeInsets.only(bottom: 6 * k),
              child: Text(
                'Rakibin kadrosunu görmek için maça dokun.'.tr,
                style: V21Type.label(11 * k, weight: FontWeight.w600, color: V21Colors.textDim),
              ),
            ),
          if (vm.history.isEmpty)
            Text(
              'Henüz bitmiş maçın yok. İlk maçını oyna; sonuçların burada görünür.'.tr,
              style: V21Type.label(12 * k, weight: FontWeight.w600, color: V21Colors.textMuted),
            )
          else
            for (final m in vm.history.take(10)) ...[_MatchRow(entry: m, scale: k), SizedBox(height: 8 * k)],
        ];
      },
    );
  }
}

/// 106: üst üste düğmeler yerine iki sıra kare kısayol
class _ProfileShortcuts extends StatelessWidget {
  final double scale;
  const _ProfileShortcuts({required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final items = [
      if (getIt.isRegistered<ItemsRepository>())
        ('envanter', 'ENVANTER'.tr, Icons.backpack_rounded, const Color(0xFFFFB36B), const Color(0xFFB4521A), AppRoutes.inventory),
      if (getIt.isRegistered<EmoteApi>())
        ('emojiler', 'EMOJİLER'.tr, Icons.emoji_emotions_rounded, const Color(0xFFFFE27A), const Color(0xFFD06A00), AppRoutes.emotes),
      ('gelisim', 'GELİŞİM'.tr, Icons.trending_up_rounded, const Color(0xFFFF8A9B), const Color(0xFFC21F55), AppRoutes.progress),
      ('lig', 'LİG YOLU'.tr, Icons.route_rounded, const Color(0xFF6FE4FF), const Color(0xFF1F55D8), AppRoutes.leagueTiers),
      ('siralama', 'SIRALAMA'.tr, Icons.leaderboard_rounded, V21Colors.goldTop, const Color(0xFFD06A00), AppRoutes.leaderboard),
      ('takas', 'TAKAS'.tr, Icons.swap_horiz_rounded, const Color(0xFF8BE97B), const Color(0xFF1C8E45), AppRoutes.sbc),
      ('davet', 'DAVET ET'.tr, Icons.card_giftcard_rounded, const Color(0xFFC68BFF), const Color(0xFF6B35C9), AppRoutes.referral),
      ('ayarlar', 'AYARLAR'.tr, Icons.settings_rounded, const Color(0xFFB9C4E8), const Color(0xFF4A5690), AppRoutes.settings),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        const perRow = 4;
        final gap = 10 * k;
        // Geniş ekranda düğme dev gibi büyümesin; satır yine tam dolar
        final slot = (box.maxWidth - gap * (perRow - 1)) / perRow - 0.01;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (id, label, icon, top, bottom, route) in items)
              SizedBox(
                width: slot,
                child: Center(
                  child: V21HubSquareButton(
                    key: Key('profil-$id'),
                    label: label,
                    icon: icon,
                    top: top,
                    bottom: bottom,
                    scale: k,
                    size: (slot / k).clamp(54.0, 84.0),
                    onTap: () => context.push(route),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Koleksiyonda kalp verilen kartlar; favori yoksa çizilmez
class _Favorites extends StatelessWidget {
  final List<InventoryCard> cards;
  final double scale;
  const _Favorites({required this.cards, required this.scale});

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) return const SizedBox.shrink();
    final k = scale;
    return Column(
      key: const Key('profil-favoriler'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V21SectionTitle('FAVORİ KARTLARIM'.tr, scale: k),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (i, c) in cards.indexed) ...[
                if (i > 0) SizedBox(width: 8 * k),
                V21PlayerCard(name: c.fullName, artKey: c.slug, position: c.position, tier: c.tier, power: c.power, width: 84 * k),
              ],
            ],
          ),
        ),
        SizedBox(height: 14 * k),
      ],
    );
  }
}

class _IdentityCard extends StatelessWidget {
  final ProfileViewModel vm;
  final double scale;
  const _IdentityCard({required this.vm, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final u = vm.user;
    final r = vm.rank;
    final rate = vm.winRate;
    final avatar = V21PlayerAvatar(
      seed: 'oyuncu-${u?.id ?? u?.username ?? '?'}',
      semanticsLabel: 'Avatar'.tr,
      name: u?.username,
      size: 108 * k,
      // 068: giyilen forma renkleri (yoksa eski görünüm)
      ringColor: cosmeticKitColors(EquippedCosmetics.current?.kit)?.$2 ?? const Color(0xFFFFC832),
      background: cosmeticKitColors(EquippedCosmetics.current?.kit)?.$1 ?? const Color(0xFFFF9F5A),
    );
    return Container(
      padding: EdgeInsets.fromLTRB(14 * k, 16 * k, 14 * k, 16 * k),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18 * k),
        border: Border.all(color: V21Colors.ink, width: 3 * k),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF4A2BA8), Color(0xFF2E1675)],
        ),
      ),
      child: Row(
        children: [
          CosmeticFrame(slug: EquippedCosmetics.current?.frame, size: 108 * k, child: avatar),
          SizedBox(width: 14 * k),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(u?.username ?? 'Oyuncu'.tr, style: V21Type.title(28 * k, shadows: V21Type.inkShadow(k))),
                ),
                SizedBox(height: 6 * k),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 14 * k, vertical: 3 * k),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20 * k),
                    border: Border.all(color: V21Colors.ink, width: 2 * k),
                    gradient: const LinearGradient(colors: [Color(0xFFFFE27A), Color(0xFFE0A030)]),
                  ),
                  child: Text(
                    r == null ? 'LİG'.tr : V21Format.upper(r.label),
                    style: V21Type.title(16 * k, color: const Color(0xFF3A1E00)),
                  ),
                ),
                // Giyilen sezon rozeti
                if (EquippedCosmetics.current?.badge case final rozet?) ...[
                  SizedBox(height: 6 * k),
                  SeasonBadgeChip(rozet),
                ],
                SizedBox(height: 8 * k),
                Text(
                  u == null || u.totalMatches == 0 ? 'Henüz maç oynamadın'.tr : '{wins}G · {losses}M · {draws}B'.trArgs({'wins': u.wins, 'losses': u.losses, 'draws': u.draws}),
                  style: V21Type.title(17 * k, color: V21Colors.textMuted),
                ),
                SizedBox(height: 6 * k),
                V21ProgressBar(
                  value: rate,
                  height: 12 * k,
                  trackColor: const Color(0xFF201046),
                  fillColors: const [Color(0xFFFFD94E), Color(0xFFFF9307)],
                  semanticsLabel: 'Kazanma oranı'.tr,
                ),
                SizedBox(height: 4 * k),
                Text(
                  vm.totalMatches == 0 ? 'Kazanma oranı —'.tr : '%{p} kazanma'.trArgs({'p': (rate * 100).round()}),
                  style: V21Type.label(12 * k, weight: FontWeight.w800, color: const Color(0xFFFFE3A6)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String value;
  final String label;
  final Color color;
  final double scale;
  const _StatTile({required this.value, required this.label, required this.color, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return Semantics(
      label: '$label $value',
      excludeSemantics: true,
      child: V21GamePanel(
        scale: k,
        radius: 14,
        padding: EdgeInsets.symmetric(vertical: 12 * k, horizontal: 6 * k),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: V21Type.title(27 * k, color: color, shadows: V21Type.inkShadow(k)),
              ),
            ),
            SizedBox(height: 4 * k),
            Text(
              label,
              style: V21Type.label(12 * k, weight: FontWeight.w800, color: V21Colors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _Achievement extends StatelessWidget {
  final Achievement a;
  final double scale;
  const _Achievement({required this.a, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final on = a.isUnlocked;
    return Semantics(
      label: '${a.title}: ${a.description}. ${on ? 'Açıldı'.tr : 'İlerleme {progressText}'.trArgs({'progressText': a.progressText})}',
      excludeSemantics: true,
      child: Column(
        children: [
          Container(
            width: 70 * k,
            height: 70 * k,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: V21Colors.ink, width: 4 * k),
              gradient: on
                  ? RadialGradient(
                      center: const Alignment(-0.3, -0.4),
                      colors: [Color.lerp(a.color, Colors.white, 0.35)!, a.color],
                    )
                  : null,
              color: on ? null : const Color(0xFF3B2F66),
            ),
            child: Center(
              child: Icon(ArenaHub.enabled.value ? a.icon : Icons.star_border_rounded, size: (ArenaHub.enabled.value ? 34 : 40) * k, color: on ? V21Colors.ink : const Color(0xFF5E4F8E)),
            ),
          ),
          SizedBox(height: 6 * k),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              a.title,
              style: V21Type.label(13 * k, weight: FontWeight.w800, color: on ? Colors.white : const Color(0xFF8E7FBE)),
            ),
          ),
          if (!on)
            Text(
              a.progressText,
              style: V21Type.label(10 * k, weight: FontWeight.w700, color: V21Colors.textDim),
            ),
        ],
      ),
    );
  }
}

class _MatchRow extends StatelessWidget {
  final MatchHistoryEntry entry;
  final double scale;
  const _MatchRow({required this.entry, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final color = switch (entry.outcome) {
      MatchOutcome.win => V21Colors.success,
      MatchOutcome.loss => V21Colors.danger,
      MatchOutcome.draw => V21Colors.goldTop,
    };
    final transfer = entry.transferText;
    // Kazanan daha fazla kart toplamadıysa maç hükmen bitti (teslim / hamle yok)
    final hukmen = switch (entry.outcome) {
      MatchOutcome.win => entry.myScore <= entry.opponentScore,
      MatchOutcome.loss => entry.myScore >= entry.opponentScore,
      MatchOutcome.draw => false,
    };
    final etiket = hukmen ? 'Hükmen'.tr : entry.outcome.shortLabel;
    final kadroVar = getIt.isRegistered<SocialApi>();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: kadroVar ? () => V21OpponentSquadSheet.show(context, entry.matchId) : null,
      child: Semantics(
        button: kadroVar,
        label:
            '{opponentUsername} karşı {scoreText}, {p}{p2}'.trArgs({'opponentUsername': entry.opponentUsername, 'scoreText': entry.scoreText, 'p': hukmen ? '{shortLabel}, hükmen'.trArgs({'shortLabel': entry.outcome.shortLabel}) : entry.outcome.shortLabel, 'p2': transfer == null ? '' : ', $transfer'}),
        excludeSemantics: true,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 12 * k, vertical: 10 * k),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14 * k),
            border: Border.all(color: V21Colors.ink, width: 2 * k),
            color: const Color(0xFF2E1675),
          ),
          child: Row(
            children: [
              Container(
                width: 6 * k,
                height: 34 * k,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3 * k)),
              ),
              SizedBox(width: 10 * k),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.opponentUsername,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: V21Type.label(14 * k, weight: FontWeight.w800),
                    ),
                    if (transfer != null)
                      Text(
                        transfer,
                        style: V21Type.label(11 * k, weight: FontWeight.w600, color: V21Colors.textMuted),
                      ),
                  ],
                ),
              ),
              Text(entry.scoreText, style: V21Type.title(20 * k)),
              SizedBox(width: 10 * k),
              V21Tag(text: etiket, background: color, foreground: Colors.white, scale: k),
              if (kadroVar) ...[
                SizedBox(width: 4 * k),
                Icon(Icons.chevron_right_rounded, color: V21Colors.textMuted, size: 22 * k),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
