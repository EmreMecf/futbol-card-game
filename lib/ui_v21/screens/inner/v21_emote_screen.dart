import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/router/app_routes.dart';
import '../../../features/emotes/emote_api.dart';
import '../../../features/emotes/emote_collection_controller.dart';
import '../../../features/monetization/cosmetics/cosmetic_shop.dart';
import '../../components/v21_emotes.dart';
import '../../ui_v21.dart';
import '../monetization/v21_cosmetic_shop.dart';

/// EMOJİ KOLEKSİYONU
///
///   ‹ EMOJİLER
///   AKTİF DESTE (en fazla N; dokun: çıkar)
///   [TÜMÜ] [SIRADAN] [NADİR] [EPİK]
///   SAHİP OLDUKLARIN · KİLİTLİ  (dokun: animasyonlu önizleme)
///
/// Izgarada yalnız duran önizlemeler çizilir; animasyon yalnız açılan
/// pencerede oynar. Satın alma mevcut kozmetik mağazası akışıyla; satışta
/// olmayan emoji yalnız "kilitli" görünür.
class V21EmoteScreen extends StatefulWidget {
  const V21EmoteScreen({super.key});

  @override
  State<V21EmoteScreen> createState() => _V21EmoteScreenState();
}

class _V21EmoteScreenState extends State<V21EmoteScreen> {
  late final EmoteCollectionController _c = EmoteCollectionController(getIt<EmoteApi>())..load();
  late final CosmeticShopController? _shop = getIt.isRegistered<CosmeticShopController>()
      ? (getIt<CosmeticShopController>()..load())
      : null;

  @override
  void dispose() {
    _c.dispose();
    _shop?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_c, ?_shop]),
    builder: (context, _) {
      final o = _c.overview;
      return V21InnerPage(
        title: 'EMOJİLER'.tr,
        route: AppRoutes.emotes,
        fallbackRoute: AppRoutes.profile,
        state: o == null ? (_c.loading ? V21PageState.loading : V21PageState.error) : V21PageState.ready,
        errorMessage: _c.error,
        onRetry: _c.load,
        onRefresh: () async {
          await _c.load();
          await _shop?.load();
        },
        children: (context, k) => _icerik(context, o!, k),
      );
    },
  );

  List<Widget> _icerik(BuildContext context, EmoteOverview o, double k) {
    final bilgi = V21Type.label(12 * k, weight: FontWeight.w700, color: V21Colors.textMuted);
    final deste = _c.deck;
    return [
      if (!o.enabled) ...[
        Text(
          'Maç içi emojiler şu an kapalı. Desteni şimdiden hazırlayabilirsin.'.tr,
          textAlign: TextAlign.center,
          style: bilgi,
        ),
        SizedBox(height: 10 * k),
      ],
      V21SectionTitle('AKTİF DESTE {n}/{max}'.trArgs({'n': deste.length, 'max': o.deckMax}), scale: k),
      Wrap(
        key: const Key('emoji-destesi'),
        spacing: 8 * k,
        runSpacing: 8 * k,
        children: [
          for (final s in deste)
            _Slot(
              key: Key('deste-$s'),
              scale: k,
              label: 'Desteden çıkar: {name}'.trArgs({'name': _c.info(s)?.name ?? s}),
              onTap: () => _c.remove(s),
              child: V21EmoteImage(slug: s, size: 62 * k),
            ),
          for (var i = deste.length; i < o.deckMax; i++)
            _Slot(
              scale: k,
              empty: true,
              child: Icon(Icons.add_rounded, size: 26 * k, color: V21Colors.textDim),
            ),
        ],
      ),
      SizedBox(height: 6 * k),
      Text('Çıkarmak için desteki emojiye dokun.'.tr, style: bilgi),
      if (_c.error != null) ...[
        SizedBox(height: 8 * k),
        Text(
          _c.error!,
          key: const Key('emoji-hata'),
          textAlign: TextAlign.center,
          style: V21Type.label(13 * k, weight: FontWeight.w800, color: V21Colors.danger),
        ),
      ],
      SizedBox(height: 14 * k),
      Wrap(
        spacing: 8 * k,
        runSpacing: 8 * k,
        children: [
          for (final (kod, ad) in [
            (null, 'TÜMÜ'.tr),
            ('common', 'SIRADAN'.tr),
            ('rare', 'NADİR'.tr),
            ('epic', 'EPİK'.tr),
          ])
            V21FilterPill(
              key: Key('nadirlik-${kod ?? 'hepsi'}'),
              label: ad,
              selected: _c.rarityFilter == kod,
              scale: k * 0.95,
              onTap: () => _c.filter(kod),
            ),
        ],
      ),
      SizedBox(height: 14 * k),
      V21SectionTitle('SAHİP OLDUKLARIN'.tr, scale: k),
      _izgara(context, _c.owned, k),
      if (_c.locked.isNotEmpty) ...[
        SizedBox(height: 16 * k),
        V21SectionTitle('KİLİTLİ'.tr, scale: k),
        _izgara(context, _c.locked, k),
      ],
    ];
  }

  Widget _izgara(BuildContext context, List<EmoteInfo> liste, double k) {
    if (liste.isEmpty) {
      return Padding(
        padding: EdgeInsets.all(16 * k),
        child: Text(
          'Bu bölümde emoji yok.'.tr,
          textAlign: TextAlign.center,
          style: V21Type.label(12 * k, weight: FontWeight.w700, color: V21Colors.textDim),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final adet = box.maxWidth > 520 ? 5 : 3;
        final bosluk = 8 * k;
        final w = (box.maxWidth - bosluk * (adet - 1)) / adet;
        return Wrap(
          spacing: bosluk,
          runSpacing: bosluk,
          children: [
            for (final e in liste)
              SizedBox(
                width: w,
                child: _Tile(
                  emote: e,
                  inDeck: _c.inDeck(e.slug),
                  price: _teklif(e.slug)?.priceGems,
                  scale: k,
                  onTap: () => _ac(context, e),
                ),
              ),
          ],
        );
      },
    );
  }

  /// Bu emojinin satıştaki teklifi (mağaza kapalıysa yok)
  CosmeticOffer? _teklif(String slug) => _shop?.offers.where((x) => x.itemSlug == slug).firstOrNull;

  /// Animasyonlu önizleme: desteye ekle / çıkar / satın al
  Future<void> _ac(BuildContext context, EmoteInfo e) async {
    final teklif = e.owned ? null : _teklif(e.slug);
    final yeter = teklif != null && (_shop?.canAfford(teklif) ?? false);
    final destede = _c.inDeck(e.slug);
    final secim = await V21GameDialog.show<String>(
      context,
      subtitle: v21RarityLabel(e.rarity),
      title: e.name.contains(': ') ? e.name.split(': ').last : e.name,
      message: e.owned
          ? e.description
          : '{d}\n{s}'.trArgs({
              'd': e.description,
              's': teklif == null ? 'Şu an satışta değil.'.tr : 'Yalnız görünüm: maç gücü vermez.'.tr,
            }),
      content: Center(
        child: V21EmoteImage(key: const Key('emoji-onizleme'), slug: e.slug, size: 150, animate: true),
      ),
      actions: [
        if (e.owned && !destede) V21DialogAction('DESTEYE EKLE'.tr, tone: V21ButtonTone.green, result: 'add'),
        if (e.owned && destede) V21DialogAction('DESTEDEN ÇIKAR'.tr, tone: V21ButtonTone.blue, result: 'remove'),
        if (teklif != null)
          V21DialogAction(
            yeter ? '{p} ELMAS'.trArgs({'p': teklif.priceGems}) : 'ELMAS YETMİYOR'.tr,
            tone: V21ButtonTone.green,
            result: yeter ? 'buy' : null,
          ),
        V21DialogAction('KAPAT'.tr, tone: V21ButtonTone.purple, result: null),
      ],
    );
    if (!context.mounted) return;
    if (secim == 'add') {
      await _c.add(e.slug);
    } else if (secim == 'remove') {
      await _c.remove(e.slug);
    } else if (secim == 'buy' && teklif != null) {
      await confirmCosmeticPurchase(context, teklif, _shop!);
      await _c.load();
    }
  }
}

String v21RarityLabel(String rarity) => switch (rarity) {
  'rare' => 'NADİR'.tr,
  'epic' => 'EPİK'.tr,
  'legendary' => 'EFSANE'.tr,
  _ => 'SIRADAN'.tr,
};

Color _nadirlikRengi(String rarity) => switch (rarity) {
  'rare' => const Color(0xFF4FB4FF),
  'epic' => const Color(0xFFD36BFF),
  'legendary' => const Color(0xFFFFC832),
  _ => const Color(0xFF8E7FBE),
};

class _Slot extends StatelessWidget {
  final double scale;
  final Widget child;
  final bool empty;
  final String? label;
  final VoidCallback? onTap;
  const _Slot({super.key, required this.scale, required this.child, this.empty = false, this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final kutu = Container(
      width: 74 * k,
      height: 74 * k,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: empty ? const Color(0x331B0F45) : const Color(0xFF3A2090),
        borderRadius: BorderRadius.circular(14 * k),
        border: Border.all(color: empty ? V21Colors.dash : V21Colors.goldTop, width: 2 * k),
      ),
      child: child,
    );
    if (onTap == null) return ExcludeSemantics(child: kutu);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(onTap: onTap, child: kutu),
    );
  }
}

class _Tile extends StatelessWidget {
  final EmoteInfo emote;
  final bool inDeck;
  final int? price;
  final double scale;
  final VoidCallback onTap;
  const _Tile({
    required this.emote,
    required this.inDeck,
    required this.price,
    required this.scale,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final e = emote;
    final ad = e.name.contains(': ') ? e.name.split(': ').last : e.name;
    final durum = e.owned
        ? (inDeck ? 'DESTEDE'.tr : '')
        : (price == null ? 'KİLİTLİ'.tr : '{p} elmas'.trArgs({'p': price!}));
    return Semantics(
      button: true,
      label: '{name}, {rarity}, {state}'.trArgs({'name': ad, 'rarity': v21RarityLabel(e.rarity), 'state': durum}),
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        key: Key('emoji-karo-${e.slug}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 4 * k, vertical: 6 * k),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16 * k),
            border: Border.all(color: _nadirlikRengi(e.rarity), width: 2.5 * k),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF4A2BA8), Color(0xFF2A1470)],
            ),
          ),
          child: Column(
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  Opacity(
                    opacity: e.owned ? 1 : 0.55,
                    child: V21EmoteImage(slug: e.slug, size: 76 * k),
                  ),
                  if (!e.owned) Icon(Icons.lock_rounded, size: 24 * k, color: const Color(0xFFFFE9A8)),
                ],
              ),
              Text(
                ad,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: V21Type.title(15 * k, shadows: V21Type.inkShadow(k * 0.6)),
              ),
              Text(
                durum.isEmpty ? v21RarityLabel(e.rarity) : durum,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: V21Type.label(
                  10 * k,
                  weight: FontWeight.w800,
                  color: inDeck ? V21Colors.successText : V21Colors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
