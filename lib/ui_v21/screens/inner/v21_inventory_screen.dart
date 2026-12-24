import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/di/injection.dart';
import '../../../core/router/app_routes.dart';
import '../../../features/hub/arena_hub.dart';
import '../../../features/items/presentation/viewmodel/items_view_model.dart';
import '../../components/v21_emotes.dart';
import '../events/v21_event_card.dart';
import '../monetization/v21_cosmetic_shop.dart' show CosmeticOfferArt, cosmeticSlotLabel;
import '../../ui_v21.dart';
import '../../../core/l10n/app_language.dart';
import 'v21_card_skin_screen.dart' show v21AnimatedSkins;

/// V2.1 ENVANTER (referans `assets/v21/screens/inventory.png`).
///
///   ‹ ENVANTER
///   2 sütun karo: büyük renkli daire + simge, sağ üstte "×3", ad,
///   kullanılabilir eşyada KULLAN, kozmetikte GİY / ÇIKAR
///   "Eşyaya dokun → ne işe yaradığını gör"
///
/// VERİ: `ItemsViewModel` (mevcut) → `/api/items`, kullanma/giyme
/// idempotency anahtarlı. Hiçbir eşya dereceli maçta güç vermez.
class V21InventoryScreen extends StatelessWidget {
  const V21InventoryScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider<ItemsViewModel>(create: (_) => getIt<ItemsViewModel>()..load(), child: const _Body());
}

/// Kategori → (simge, daire rengi) — referans renkleri
(IconData, Color) v21ItemStyle(String category) => switch (category) {
  'chest_key' => (Icons.vpn_key_rounded, const Color(0xFFFFC832)),
  'chest_speedup' => (Icons.fast_forward_rounded, const Color(0xFF5FB4FF)),
  'energy_drink' => (Icons.bolt_rounded, const Color(0xFFFF9500)),
  'mastery_book' => (Icons.menu_book_rounded, const Color(0xFF3DD15A)),
  'joker' => (Icons.diamond_rounded, const Color(0xFFE3A9FA)),
  'level_discount' => (Icons.percent_rounded, const Color(0xFFFF5A6E)),
  'event_ticket' => (Icons.confirmation_number_rounded, const Color(0xFF5FB4FF)),
  'profile_frame' => (Icons.crop_square_rounded, const Color(0xFFFFC832)),
  'kit' => (Icons.checkroom_rounded, const Color(0xFF3DD15A)),
  'card_skin' => (Icons.style_rounded, const Color(0xFFE3A9FA)),
  'arena_skin' => (Icons.stadium_rounded, const Color(0xFF3DD15A)),
  'victory_anim' => (Icons.celebration_rounded, const Color(0xFFFFC832)),
  'character_cosmetic' => (Icons.face_rounded, const Color(0xFF5FB4FF)),
  'season_badge' => (Icons.military_tech_rounded, const Color(0xFFFFC832)),
  'emote' => (Icons.emoji_emotions_rounded, const Color(0xFFFFC832)),
  _ => (Icons.inventory_2_rounded, const Color(0xFF8E7FBE)),
};

class _Body extends StatelessWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ItemsViewModel>();
    final e = vm.inventory;
    return V21InnerPage(
      title: 'ENVANTER'.tr,
      route: AppRoutes.inventory,
      fallbackRoute: AppRoutes.profile,
      state: e == null
          ? (vm.isLoading ? V21PageState.loading : V21PageState.error)
          : (e.enabled ? V21PageState.ready : V21PageState.disabled),
      errorMessage: vm.errorMessage,
      onRetry: vm.load,
      onRefresh: vm.load,
      disabledTitle: 'ENVANTER YAKINDA'.tr,
      disabledMessage: 'Envanter henüz açık değil.'.tr,
      children: (context, k) {
        final owned = e!.catalog.where((d) => e.quantity(d.slug) > 0).toList();
        return [
          if (vm.lastInfo != null || vm.actionError != null) ...[
            Text(
              vm.actionError ?? vm.lastInfo!,
              textAlign: TextAlign.center,
              style: V21Type.label(
                13 * k,
                weight: FontWeight.w800,
                color: vm.actionError != null ? V21Colors.danger : V21Colors.successText,
              ),
            ),
            SizedBox(height: 10 * k),
          ],
          // 103: özellik kapalıyken katalogda tema yok, düğme de yok
          if (v21AnimatedSkins(e).isNotEmpty) ...[
            V21GameButton(
              key: const Key('gorunumler-ac'),
              label: 'KART GÖRÜNÜMLERİ'.tr,
              tone: V21ButtonTone.purple,
              size: V21ButtonSize.medium,
              leadingIcon: Icons.style_rounded,
              scale: k,
              onPressed: () async {
                await context.push(AppRoutes.cardSkins);
                await vm.load();
              },
            ),
            SizedBox(height: 12 * k),
          ],
          if (ArenaHub.enabled.value)
            _HubInventory(owned: owned, inv: e, vm: vm, scale: k)
          else if (owned.isEmpty)
            V21EmptyState(
              icon: Icons.backpack_rounded,
              title: 'HENÜZ EŞYA YOK'.tr,
              message: 'Eşyalar sezon yolu, görev ve etkinlik ödüllerinden gelir.'.tr,
              scale: k,
            )
          else
            LayoutBuilder(
              builder: (context, c) {
                final gap = 12 * k;
                // Telefonda 2 sütun; genişledikçe sütun artar
                final columns = ((c.maxWidth + gap) / (178 * k + gap)).floor().clamp(2, 4);
                final w = (c.maxWidth - gap * (columns - 1)) / columns;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final d in owned)
                      SizedBox(
                        width: w,
                        child: _ItemTile(def: d, inv: e, vm: vm, scale: k),
                      ),
                  ],
                );
              },
            ),
          SizedBox(height: 14 * k),
          if (!ArenaHub.enabled.value) Container(
            padding: EdgeInsets.symmetric(horizontal: 12 * k, vertical: 10 * k),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1150),
              borderRadius: BorderRadius.circular(14 * k),
              border: Border.all(color: V21Colors.ink, width: 2 * k),
            ),
            child: Text(
              'Eşyaya dokun → ne işe yaradığını gör'.tr,
              textAlign: TextAlign.center,
              style: V21Type.label(13 * k, weight: FontWeight.w700, color: V21Colors.textMuted),
            ),
          ),
        ];
      },
    );
  }
}

/// 106: envanter bölümleri: giyilenler, eşyalar, gelişim, görünümler
class _HubInventory extends StatefulWidget {
  final List<ItemDefinition> owned;
  final ItemInventory inv;
  final ItemsViewModel vm;
  final double scale;
  const _HubInventory({required this.owned, required this.inv, required this.vm, required this.scale});

  @override
  State<_HubInventory> createState() => _HubInventoryState();
}

class _HubInventoryState extends State<_HubInventory> {
  static const _progress = {'mastery_book', 'joker', 'level_discount'};

  /// null: hepsi
  String? _filter;

  @override
  Widget build(BuildContext context) {
    final k = widget.scale;
    final owned = widget.owned;
    final sections = [
      ('esyalar', 'EŞYALAR'.tr, owned.where((d) => !d.isCosmetic && !_progress.contains(d.category)).toList()),
      ('gelisim', 'GELİŞİM'.tr, owned.where((d) => _progress.contains(d.category)).toList()),
      ('gorunum', 'GÖRÜNÜMLER'.tr, owned.where((d) => d.isCosmetic).toList()),
    ].where((s) => s.$3.isNotEmpty).toList();
    // Süzülen bölümün son eşyası harcandıysa hepsine dönülür
    final filter = sections.any((s) => s.$1 == _filter) ? _filter : null;
    // Geniş ekranda en kalabalık bölüm satırı doldursun, sağda boşluk kalmasın
    final most = sections.fold(3, (m, s) => s.$3.length > m ? s.$3.length : m).clamp(3, 6);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Wardrobe(inv: widget.inv, scale: k),
        SizedBox(height: 12 * k),
        if (sections.length > 1) ...[
          Row(
            children: [
              for (final (i, (id, label)) in [(null, 'TÜMÜ'.tr), for (final s in sections) (s.$1, s.$2)].indexed) ...[
                if (i > 0) SizedBox(width: 6 * k),
                Expanded(
                  child: V21FilterPill(
                    key: Key('envanter-${id ?? 'tumu'}'),
                    label: label,
                    selected: filter == id,
                    scale: k,
                    onTap: () => setState(() => _filter = id),
                  ),
                ),
              ],
            ],
          ),
          SizedBox(height: 8 * k),
        ],
        if (owned.isEmpty)
          V21EmptyState(
            icon: Icons.backpack_rounded,
            title: 'HENÜZ EŞYA YOK'.tr,
            message: 'Eşyalar sezon yolu, görev ve etkinlik ödüllerinden gelir.'.tr,
            scale: k,
          ),
        for (final (id, label, items) in sections)
          if (filter == null || filter == id) ...[
            V21SectionTitle(label, trailing: '${items.length}', scale: k),
            LayoutBuilder(
              builder: (context, c) {
                final gap = 8 * k;
                final columns = ((c.maxWidth + gap) / (112 * k + gap)).floor().clamp(3, most);
                final w = (c.maxWidth - gap * (columns - 1)) / columns - 0.01;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final d in items)
                      SizedBox(
                        width: w,
                        child: _ItemTile(def: d, inv: widget.inv, vm: widget.vm, scale: k, compact: true),
                      ),
                  ],
                );
              },
            ),
            SizedBox(height: 10 * k),
          ],
        SizedBox(height: 6 * k),
        Row(
          children: [
            Expanded(
              child: V21EventCard(
                key: const Key('envanter-sezon'),
                title: 'SEZON YOLU'.tr,
                tag: 'EŞYA KAZAN'.tr,
                line: 'Kademe atla, eşya ve görünüm kazan.'.tr,
                icon: Icons.star_rounded,
                top: V21Colors.goldTop,
                bottom: const Color(0xFFD06A00),
                scale: k,
                onTap: () => context.go(AppRoutes.season),
              ),
            ),
            SizedBox(width: 8 * k),
            Expanded(
              child: V21EventCard(
                key: const Key('envanter-magaza'),
                title: 'MAĞAZA'.tr,
                tag: 'YENİ GÖRÜNÜM'.tr,
                line: 'Çerçeve, forma ve kart arkalarına bak.'.tr,
                icon: Icons.storefront_rounded,
                top: const Color(0xFFC68BFF),
                bottom: const Color(0xFF6B35C9),
                scale: k,
                onTap: () => context.go(AppRoutes.store),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// ÜZERİMDEKİLER: altı görünüm yuvası; boş yuva sönük simgeyle durur
class _Wardrobe extends StatelessWidget {
  final ItemInventory inv;
  final double scale;
  const _Wardrobe({required this.inv, required this.scale});

  static const _slots = [
    ('frame', 'profile_frame', Icons.account_circle_rounded),
    ('kit', 'kit', Icons.checkroom_rounded),
    ('card_skin', 'card_skin', Icons.auto_awesome_rounded),
    ('card_back', 'card_back', Icons.style_rounded),
    ('stadium', 'stadium_theme', Icons.stadium_rounded),
    ('victory', 'victory_anim', Icons.celebration_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return Container(
      key: const Key('uzerimdekiler'),
      padding: EdgeInsets.fromLTRB(10 * k, 8 * k, 10 * k, 10 * k),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18 * k),
        border: Border.all(color: V21Colors.ink, width: 3 * k),
        gradient: const LinearGradient(colors: [Color(0xFF2B4FC4), Color(0xFF6B35C9)]),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('ÜZERİMDEKİLER'.tr, style: V21Type.title(20 * k, shadows: V21Type.inkShadow(k))),
          SizedBox(height: 6 * k),
          Row(
            children: [
              for (final (i, (slot, category, icon)) in _slots.indexed) ...[
                if (i > 0) SizedBox(width: 6 * k),
                Expanded(child: _slot(slot, category, icon, k)),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _slot(String slot, String category, IconData icon, double k) {
    final slug = inv.equipped[slot];
    final def = slug == null ? null : inv.catalog.where((d) => d.slug == slug).firstOrNull;
    final label = cosmeticSlotLabel(slot);
    return Semantics(
      label: '$label: ${def?.name ?? 'boş'.tr}',
      excludeSemantics: true,
      child: Column(
        children: [
          Container(
            height: 52 * k,
            width: double.infinity,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0x66120933),
              borderRadius: BorderRadius.circular(12 * k),
              border: Border.all(color: def == null ? const Color(0x55FFFFFF) : V21Colors.success, width: 2 * k),
            ),
            child: def == null
                ? Icon(icon, size: 26 * k, color: const Color(0x55FFFFFF))
                : FittedBox(
                    child: Padding(
                      padding: EdgeInsets.all(3 * k),
                      child:
                          _kozmetikOnizleme(def, 60 * k) ??
                          V21ItemArt(
                            category: def.category,
                            slug: def.slug,
                            size: 60 * k,
                            fallbackIcon: icon,
                            fallbackColor: v21ItemStyle(category).$2,
                          ),
                    ),
                  ),
          ),
          SizedBox(height: 3 * k),
          SizedBox(
            height: 22 * k,
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: V21Type.label(9 * k, weight: FontWeight.w800, height: 1.1),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  final ItemDefinition def;
  final ItemInventory inv;
  final ItemsViewModel vm;
  final double scale;

  /// 106: üç sütunlu küçük karo; envanterden kullanılmayan eşyada GİT
  final bool compact;
  const _ItemTile({required this.def, required this.inv, required this.vm, required this.scale, this.compact = false});

  /// Eşyanın harcandığı sayfa
  String? get _usedAt => switch (def.category) {
    'chest_key' || 'chest_speedup' => AppRoutes.chests,
    'mastery_book' || 'joker' || 'level_discount' => AppRoutes.progress,
    'emote' => AppRoutes.emotes,
    _ => null,
  };

  /// Karonun eylemi: (etiket, işlem) ya da null
  (String, Future<bool> Function())? get _action {
    if (def.usableFromInventory) return ('KULLAN'.tr, () => vm.use(def));
    if (def.isCosmetic) {
      // Emoji giyilmez: destesi emoji koleksiyonunda
      if (def.cosmeticSlot == 'emote') return null;
      return inv.isEquipped(def.slug) ? ('ÇIKAR'.tr, () => vm.unequip(def)) : ('GİY'.tr, () => vm.equip(def));
    }
    return null;
  }

  String? get _extra {
    if (def.isTimed) {
      final ends = inv.items
          .where((i) => i.slug == def.slug && i.expiresAt != null)
          .map((i) => i.expiresAt!)
          .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
      if (ends != null) return 'Bitiş: {p} sonra'.trArgs({'p': V21Format.shortDuration(ends.difference(inv.serverTime).inSeconds)});
    }
    if (def.category == 'energy_drink') {
      final limit = (def.params['daily_limit'] as num?)?.toInt() ?? 2;
      return 'Bugün {energyDrinksToday}/{limit} kullanıldı'.trArgs({'energyDrinksToday': inv.energyDrinksToday, 'limit': limit});
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final (icon, color) = v21ItemStyle(def.category);
    final qty = inv.quantity(def.slug);
    final equipped = inv.isEquipped(def.slug);
    final busy = vm.busySlug == def.slug;
    final action = _action;
    final art = (compact ? 74 : 112) * k;
    return Semantics(
      button: true,
      label: '{name}{p}. Ayrıntı için dokun'.trArgs({'name': def.name, 'p': def.isCosmetic ? (equipped ? ', giyili'.tr : '') : ', {qty} adet'.trArgs({'qty': qty})}),
      child: GestureDetector(
        onTap: () => _details(context),
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: (compact ? 184 : 232) * k,
          padding: EdgeInsets.fromLTRB(8 * k, 10 * k, 8 * k, 10 * k),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16 * k),
            border: Border.all(color: equipped ? V21Colors.success : V21Colors.ink, width: 3 * k),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF4A2BA8), Color(0xFF2E1675)],
            ),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                children: [
                  if (def.category == 'emote')
                    V21EmoteImage(slug: def.slug, size: art)
                  else if (_kozmetikOnizleme(def, art) case final onizleme?)
                    onizleme
                  else
                    V21ItemArt(
                      category: def.category,
                      slug: def.slug,
                      tier: v21ItemTier(def.slug),
                      size: art,
                      fallbackIcon: icon,
                      fallbackColor: color,
                    ),
                  SizedBox(height: (compact ? 5 : 8) * k),
                  if (compact)
                    Text(
                      // "Forma: Sezon 1" → tür zaten bölümde ve görselde belli
                      def.isCosmetic && def.name.contains(': ') ? def.name.split(': ').last : def.name,
                      maxLines: _extra == null ? 3 : 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: V21Type.label(12 * k, weight: FontWeight.w900, height: 1.15),
                    )
                  else FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      def.name,
                      maxLines: 1,
                      style: V21Type.title(17 * k, shadows: V21Type.inkShadow(k * 0.7)),
                    ),
                  ),
                  if (_extra != null)
                    Text(
                      _extra!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: V21Type.label((compact ? 9 : 10) * k, weight: FontWeight.w700, color: V21Colors.goldTop),
                    ),
                  const Spacer(),
                  if (action != null)
                    SizedBox(
                      width: compact ? double.infinity : 120 * k,
                      child: V21GameButton(
                        label: action.$1,
                        tone: action.$1 == 'ÇIKAR'.tr ? V21ButtonTone.purple : V21ButtonTone.green,
                        size: V21ButtonSize.small,
                        scale: k * 0.9,
                        status: busy ? V21ButtonStatus.loading : V21ButtonStatus.normal,
                        semanticsLabel: '${def.name}: ${action.$1}',
                        onPressed: action.$2,
                      ),
                    )
                  else if (compact && _usedAt != null)
                    V21GameButton(
                      key: Key('git-${def.slug}'),
                      label: 'GİT'.tr,
                      tone: V21ButtonTone.blue,
                      size: V21ButtonSize.small,
                      scale: k * 0.9,
                      semanticsLabel: '${def.name}: ${'GİT'.tr}',
                      onPressed: () async {
                        await context.push(_usedAt!);
                        await vm.load();
                      },
                    ),
                ],
              ),
              if (!def.isCosmetic)
                Positioned(
                  right: 0,
                  top: 0,
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 9 * k, vertical: 2 * k),
                    decoration: BoxDecoration(
                      color: V21Colors.ink,
                      borderRadius: BorderRadius.circular(14 * k),
                      border: Border.all(color: color, width: 2 * k),
                    ),
                    child: Text('×$qty', style: V21Type.title(15 * k, color: color)),
                  ),
                ),
              if (equipped)
                Positioned(
                  right: 0,
                  top: 0,
                  child: V21Tag(text: 'GİYİLİ'.tr, background: V21Colors.success, foreground: Colors.white, scale: k),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _details(BuildContext context) async {
    final (icon, color) = v21ItemStyle(def.category);
    final action = _action;
    final run = await V21GameDialog.show<bool>(
      context,
      subtitle: 'EŞYA'.tr,
      title: V21Format.upper(def.name),
      icon: def.category == 'emote'
          ? V21EmoteImage(slug: def.slug, size: 96, animate: true)
          : _kozmetikOnizleme(def, 120, animate: true) ??
                V21ItemArt(
              category: def.category,
              slug: def.slug,
              tier: v21ItemTier(def.slug),
              size: 84,
              fallbackIcon: icon,
              fallbackColor: color,
            ),
      message: [def.description, ?_extra].join('\n'),
      actions: [
        if (action != null) V21DialogAction(action.$1, tone: V21ButtonTone.green, result: true),
        V21DialogAction('KAPAT'.tr, tone: V21ButtonTone.blue, result: false),
      ],
    );
    if (run == true && action != null) await action.$2();
  }
}

/// Kozmetiğin OYUNDAKİ görünümüyle önizlemesi (mağazadaki bileşen):
/// çerçeve avatarın çevresinde, kart arkası / kart görünümü gerçek kartta,
/// stadyum / arena gökyüzünde, forma avatarda, efektler sahnede.
/// Önizlemesi olmayan yuvalarda (rozet, karakter) null: genel çizim kalır.
Widget? _kozmetikOnizleme(ItemDefinition def, double boyut, {bool animate = false}) {
  final yuva = def.cosmeticSlot;
  if (!def.isCosmetic || yuva == null || !_onizlemeliYuvalar.contains(yuva)) return null;
  // Çizilmiş tasarım (assets/v21/items) önceliklidir: forma, stadyum,
  // arena, karakter gibi türlerde tasarımın kendisi gösterilir (null →
  // V21ItemArt tasarımı çizer). Çerçeve ve kart arkasında tasarım zaten
  // kullanıldığı yerde (avatar çevresi, kart) çizilir.
  if (yuva != 'frame' && yuva != 'card_back' && v21ItemAsset(category: def.category, slug: def.slug) != null) {
    return null;
  }
  // Geniş (yatay) önizlemeler 1.4 kat enlidir: kutuya sığsın diye küçük;
  // çerçeve, forma ve kartlar kutuyu doldurur
  final oran = _genisYuvalar.contains(yuva) ? 0.7 : 0.9;
  return SizedBox.square(
    dimension: boyut,
    child: ClipRect(
      child: CosmeticOfferArt(slug: def.slug, slot: yuva, size: boyut * oran, animate: animate),
    ),
  );
}

const _genisYuvalar = {'stadium', 'arena', 'goal', 'intro', 'reveal', 'victory'};

const _onizlemeliYuvalar = {
  'frame', 'card_skin', 'card_back', 'stadium', 'arena', 'kit', 'goal', 'intro', 'reveal', 'victory',
};
