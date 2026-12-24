import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/auth/session_manager.dart';
import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../features/items/cosmetics/item_art.dart';
import '../../../features/items/cosmetics/avatar_art.dart';
import '../../../features/monetization/cosmetics/cosmetic_shop.dart';
import '../../../core/router/app_routes.dart';
import '../../components/v21_cosmetics.dart';
import '../../components/v21_emotes.dart';
import '../../ui_v21.dart';

/// 062 — KOZMETİK MAĞAZA bölümü (mağazanın KOZMETİK sekmesi).
///
/// Her teklif sabit içerik ve sabit elmas fiyatı; dokununca ÖNİZLEME
/// açılır (çerçeve oyuncunun kendi avatarında, zafer animasyonu döngüde).
/// Satın almadan önce açık onay; önce ücretsiz elmas harcanır.
/// Kozmetikler yalnız görseldir, maç gücü vermez.
class V21CosmeticShopSection extends StatelessWidget {
  final CosmeticShopController controller;
  final double scale;

  /// 106: her tür kendi yatay rafında (yeni düzen); değilse ikişerli ızgara
  final bool shelves;
  const V21CosmeticShopSection({super.key, required this.controller, this.scale = 1, this.shelves = false});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final c = controller;
      final k = scale;
      return Column(
        key: const Key('kozmetik-magaza'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                // Rafların başlığını bölüm şeridi yazar
                child: shelves
                    ? const SizedBox.shrink()
                    : Text('KOZMETİK'.tr, style: V21Type.title(26 * k, shadows: V21Type.inkShadow(k))),
              ),
              _StyleBalance(points: c.stylePoints, scale: k),
              SizedBox(width: 6 * k),
              _GemBalance(total: c.totalGems, scale: k),
            ],
          ),
          SizedBox(height: 4 * k),
          Text(
            'Yalnız görünüm: kozmetikler maç gücü vermez.'.tr,
            style: V21Type.label(12 * k, weight: FontWeight.w600, color: V21Colors.textMuted),
          ),
          SizedBox(height: 4 * k),
          Text('Stil puanı reklam ve Sezon Yolu ödüllerinden kazanılır.'.tr,
            style: V21Type.label(12 * k, color: V21Colors.textMuted)),
          SizedBox(height: 12 * k),
          // Uygulamada çizimi olmayan ürün listelenmez (satılamaz)
          if (c.loading)
            const Center(child: CircularProgressIndicator())
          else if (!c.enabled)
            Column(
              children: [
                Text('Kozmetik mağazası şu an kapalı.'.tr, textAlign: TextAlign.center,
                  style: V21Type.label(13 * k, color: V21Colors.textMuted)),
                TextButton(onPressed: c.load, child: Text('TEKRAR DENE'.tr)),
              ],
            )
          else if (!c.offers.any((o) => cosmeticDrawable(o.slot, o.itemSlug)))
            Padding(
              padding: EdgeInsets.all(24 * k),
              child: Text(
                'Şu an satışta kozmetik yok.'.tr,
                textAlign: TextAlign.center,
                style: V21Type.label(13 * k, weight: FontWeight.w700, color: V21Colors.textDim),
              ),
            )
          else if (shelves)
            _Shelves(c: c, scale: k)
          else
            LayoutBuilder(
              builder: (context, box) {
                const perRow = 2;
                final gap = 10 * k;
                final w = (box.maxWidth - gap * (perRow - 1)) / perRow;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final o in c.offers.where((o) => cosmeticDrawable(o.slot, o.itemSlug)))
                      SizedBox(
                        width: w,
                        child: _OfferCard(o: o, c: c, scale: k),
                      ),
                  ],
                );
              },
            ),
          if (c.error != null) ...[
            SizedBox(height: 10 * k),
            Text(
              c.error!,
              key: const Key('kozmetik-hata'),
              textAlign: TextAlign.center,
              style: V21Type.label(13 * k, weight: FontWeight.w800, color: V21Colors.danger),
            ),
          ],
        ],
      );
    },
  );
}

/// Türlere ayrılmış yatay raflar: öne çıkanlar ve en kalabalık türler üstte
class _Shelves extends StatelessWidget {
  final CosmeticShopController c;
  final double scale;
  const _Shelves({required this.c, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final shown = c.offers.where((o) => cosmeticDrawable(o.slot, o.itemSlug)).toList();
    final bySlot = <String, List<CosmeticOffer>>{};
    for (final o in shown) {
      (bySlot[o.slot] ??= []).add(o);
    }
    final featured = shown.where((o) => o.featured && !o.owned).toList();
    final slots = bySlot.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length));
    // Tek ürünlü türler ayrı raf açmaz, sonda birleşir
    final single = [for (final e in slots) if (e.value.length == 1) ...e.value];
    final shelves = [
      if (featured.length > 1) ('ÖNE ÇIKANLAR'.tr, featured),
      for (final e in slots)
        if (e.value.length > 1) (V21Format.upper(cosmeticSlotLabel(e.key)), e.value),
      if (single.isNotEmpty) ('DİĞER'.tr, single),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (title, offers) in shelves) ...[
          Text(title, style: V21Type.title(18 * k, color: V21Colors.goldTop, shadows: V21Type.inkShadow(k * 0.7))),
          SizedBox(height: 6 * k),
          SingleChildScrollView(
            key: Key('raf-$title'),
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, o) in offers.indexed) ...[
                    if (i > 0) SizedBox(width: 8 * k),
                    SizedBox(width: 138 * k, child: _OfferCard(o: o, c: c, scale: k * 0.9)),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(height: 14 * k),
        ],
      ],
    );
  }
}

class _GemBalance extends StatelessWidget {
  final int total;
  final double scale;
  const _GemBalance({required this.total, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return Semantics(
      label: '{n} elmas'.trArgs({'n': total}),
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.fromLTRB(6 * k, 4 * k, 12 * k, 4 * k),
        decoration: BoxDecoration(
          color: V21Colors.panel,
          borderRadius: BorderRadius.circular(20 * k),
          border: Border.all(color: V21Colors.ink, width: 2 * k),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            V21GemIcon(size: 22 * k),
            SizedBox(width: 4 * k),
            Text(V21Format.thousands(total), style: V21Type.title(16 * k)),
          ],
        ),
      ),
    );
  }
}

class _StyleBalance extends StatelessWidget {
  final int points;
  final double scale;
  const _StyleBalance({required this.points, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return Semantics(
      label: '{n} stil puanı'.trArgs({'n': points}),
      excludeSemantics: true,
      child: Container(
        key: const Key('stil-puani'),
        padding: EdgeInsets.fromLTRB(8 * k, 4 * k, 10 * k, 4 * k),
        decoration: BoxDecoration(
          color: V21Colors.panel,
          borderRadius: BorderRadius.circular(20 * k),
          border: Border.all(color: V21Colors.ink, width: 2 * k),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome_rounded, size: 18 * k, color: const Color(0xFFFFD84A)),
            SizedBox(width: 4 * k),
            Text(V21Format.thousands(points), style: V21Type.title(16 * k)),
          ],
        ),
      ),
    );
  }
}

/// Yuva adı (mağaza ve önizleme)
String cosmeticSlotLabel(String slot) => switch (slot) {
  'avatar' => 'Avatar'.tr,
  'frame' => 'Profil çerçevesi'.tr,
  'victory' => 'Zafer animasyonu'.tr,
  'card_skin' => 'Kart görünümü'.tr,
  'card_back' => 'Kart arkası'.tr,
  'stadium' => 'Stadyum teması'.tr,
  'arena' => 'Arena görünümü'.tr,
  'kit' => 'Forma'.tr,
  'goal' => 'Gol kutlaması'.tr,
  'intro' => 'Maç girişi'.tr,
  'reveal' => 'Açılış efekti'.tr,
  'emote' => 'Emoji'.tr,
  _ => 'Kozmetik'.tr,
};
/// Teklifin küçük görseli (çerçeve: örnek avatar; zafer: yıldız)
class CosmeticOfferArt extends StatelessWidget {
  final String slug;
  final String slot;
  final double size;
  final bool animate;
  const CosmeticOfferArt({super.key, required this.slug, required this.slot, required this.size, this.animate = false});

  @override
  Widget build(BuildContext context) {
    if (slot == 'avatar' && avatarAsset(slug) != null) {
      return Image.asset(avatarAsset(slug)!, width: size, height: size, fit: BoxFit.contain);
    }
    if (slot == 'frame') {
      // Görselli çerçeve avatardan geniştir: kutuya sığsın
      final boy = kFrameArt.containsKey(slug) ? size * 0.62 : size * 0.78;
      final u = getIt.isRegistered<SessionManager>() ? getIt<SessionManager>().user : null;
      return Center(
        child: CosmeticFrame(
          slug: slug,
          size: boy,
          child: V21PlayerAvatar(
            seed: 'oyuncu-${u?.id ?? u?.username ?? 'onizleme'}',
            semanticsLabel: '',
            name: u?.username,
            size: boy,
            ringColor: Colors.transparent,
            background: const Color(0xFFFF9F5A),
          ),
        ),
      );
    }
    // Mağaza kartında tasarım görseli varsa o gösterilir (kart arkası oyundaki
    // bileşenle çizilir); ayrıntıdaki canlı önizleme oyundaki görünümdür
    final tasarim = itemArtAsset(slug);
    if (!animate && tasarim != null && slot != 'card_back') {
      return Center(child: Image.asset(tasarim, width: size, height: size, fit: BoxFit.contain));
    }
    // 068: her tür, oyunda kullanıldığı bileşenle önizlenir
    final yuvaOnizleme = _slotPreview();
    if (yuvaOnizleme != null) return Center(child: yuvaOnizleme);
    // Zafer animasyonu
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.12),
      child: SizedBox(
        width: size * 1.4,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF8A3FD8), Color(0xFF3A1680)],
                ),
              ),
            ),
            if (animate)
              slug == 'victory_star_rain'
                  ? const StarRainOverlay(active: true, loop: true)
                  : cosmeticVictoryOverlay(slug, active: true),
            Center(
              child: Text('ZAFER!'.tr, style: V21Type.title(size * 0.2, shadows: V21Type.inkShadow(size / 120))),
            ),
            if (!animate)
              Positioned(
                right: size * 0.08,
                top: size * 0.08,
                child: V21StarIcon(size: size * 0.22, color: V21Colors.goldTop),
              ),
          ],
        ),
      ),
    );
  }

  Widget? _slotPreview() {
    switch (slot) {
      case 'emote':
        return V21EmoteImage(slug: slug, size: size, animate: animate);
      case 'card_skin':
        return V21PlayerCard(
          name: 'ÖRNEK'.tr,
          position: CardPosition.forward,
          tier: CardTier.gold,
          power: 84,
          width: size * V21PlayerCard.baseWidth / V21PlayerCard.baseHeight * 0.9,
          skin: slug,
        );
      case 'card_back':
        return V21CardBack(
          width: size * V21PlayerCard.baseWidth / V21PlayerCard.baseHeight * 0.95,
          skin: slug,
          semanticsLabel: '',
        );
      case 'stadium':
      case 'arena':
        return ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.12),
          child: SizedBox(
            width: size * 1.4,
            height: size,
            child: Stack(
              fit: StackFit.expand,
              children: [
                V21StadiumSky(scale: size / 170, theme: slot == 'stadium' ? slug : null),
                if (slot == 'arena') const RainyNightOverlay(),
              ],
            ),
          ),
        );
      case 'kit':
        // Mağaza kartında ürün simgesi; önizleme oyundaki gerçek görünümü
        final simge = itemArtAsset(slug);
        if (!animate && simge != null) return Image.asset(simge, width: size, height: size);
        final renk = cosmeticKitColors(slug);
        return V21PlayerAvatar(
          seed: 'forma-onizleme',
          semanticsLabel: '',
          size: size * 0.82,
          ringColor: renk?.$2 ?? V21Colors.ink,
          background: renk?.$1,
        );
      case 'goal':
      case 'intro':
      case 'reveal':
        return ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.12),
          child: Container(
            width: size * 1.4,
            height: size,
            color: const Color(0xFF170A3D),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (animate)
                  CosmeticEffectOverlay(slug: slug, loop: true)
                else
                  Icon(
                    slot == 'goal'
                        ? Icons.local_fire_department_rounded
                        : (slot == 'intro' ? Icons.bolt_rounded : Icons.blur_circular_rounded),
                    size: size * 0.55,
                    color: V21Colors.goldTop,
                  ),
              ],
            ),
          ),
        );
    }
    return null;
  }
}

class _OfferCard extends StatelessWidget {
  final CosmeticOffer o;
  final CosmeticShopController c;
  final double scale;
  const _OfferCard({required this.o, required this.c, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final mesgul = c.busyOffer == o.id;
    return Semantics(
      button: true,
      label: '{name}, önizle'.trArgs({'name': o.name}),
      child: GestureDetector(
        key: Key('kozmetik-${o.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => showCosmeticPreview(context, o, c),
        child: Container(
          padding: EdgeInsets.fromLTRB(8 * k, 10 * k, 8 * k, 10 * k),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16 * k),
            border: Border.all(color: o.featured ? const Color(0xFFFFC832) : V21Colors.ink, width: 3 * k),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF4A2BA8), Color(0xFF2A1470)],
            ),
          ),
          child: Column(
            children: [
              if (o.featured)
                V21Tag(
                  text: 'ÖNE ÇIKAN'.tr,
                  background: const Color(0xFFFFD84A),
                  foreground: const Color(0xFF5A2A00),
                  scale: k,
                  fontSize: 10,
                ),
              SizedBox(height: 6 * k),
              SizedBox(
                height: 96 * k,
                child: CosmeticOfferArt(slug: o.itemSlug, slot: o.slot, size: 96 * k),
              ),
              SizedBox(height: 8 * k),
              Text(
                o.name.contains(': ') ? o.name.split(': ').last : o.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: V21Type.title(16 * k, shadows: V21Type.inkShadow(k * 0.6)),
              ),
              Text(
                cosmeticSlotLabel(o.slot),
                style: V21Type.label(11 * k, weight: FontWeight.w700, color: V21Colors.textMuted),
              ),
              SizedBox(height: 8 * k),
              _OfferButton(o: o, c: c, busy: mesgul, scale: k * 0.85),
              if (!o.owned && o.priceStyle != null) ...[
                SizedBox(height: 6 * k),
                V21GameButton(
                  key: Key('stil-al-${o.id}'),
                  label: '{n} STİL'.trArgs({'n': o.priceStyle!}),
                  tone: V21ButtonTone.purple,
                  size: V21ButtonSize.small,
                  scale: k * 0.85,
                  status: c.canAffordStyle(o) && !mesgul ? V21ButtonStatus.normal : V21ButtonStatus.disabled,
                  onPressed: c.canAffordStyle(o) ? () => confirmStylePurchase(context, o, c) : null,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _OfferButton extends StatelessWidget {
  final CosmeticOffer o;
  final CosmeticShopController c;
  final bool busy;
  final double scale;
  const _OfferButton({required this.o, required this.c, required this.busy, required this.scale});

  @override
  Widget build(BuildContext context) {
    final durum = busy ? V21ButtonStatus.loading : V21ButtonStatus.normal;
    // Emoji giyilmez: destesi emoji koleksiyonunda düzenlenir
    if (o.owned && o.slot == 'emote') {
      return V21GameButton(
        key: Key('deste-ac-${o.id}'),
        label: 'DESTE'.tr,
        tone: V21ButtonTone.blue,
        size: V21ButtonSize.small,
        scale: scale,
        onPressed: () => context.push(AppRoutes.emotes),
      );
    }
    if (o.equipped) {
      return V21GameButton(
        label: 'GİYİLİ'.tr,
        size: V21ButtonSize.small,
        scale: scale,
        status: V21ButtonStatus.disabled,
        onPressed: null,
      );
    }
    if (o.owned) {
      return V21GameButton(
        key: Key('giy-${o.id}'),
        label: 'GİY'.tr,
        tone: V21ButtonTone.blue,
        size: V21ButtonSize.small,
        scale: scale,
        status: durum,
        onPressed: () => c.equip(o),
      );
    }
    final yeter = c.canAfford(o);
    return V21GameButton(
      key: Key('kozmetik-al-${o.id}'),
      label: V21Format.thousands(o.priceGems),
      leading: V21GemIcon(size: 20 * scale),
      tone: V21ButtonTone.green,
      size: V21ButtonSize.small,
      scale: scale,
      status: busy ? V21ButtonStatus.loading : (yeter ? V21ButtonStatus.normal : V21ButtonStatus.disabled),
      semanticsLabel: '{p} elmas ile satın al'.trArgs({'p': o.priceGems}),
      onPressed: yeter ? () => confirmCosmeticPurchase(context, o, c) : null,
    );
  }
}

/// Önizleme: büyük görsel + açıklama + satın al / giy
Future<void> showCosmeticPreview(BuildContext context, CosmeticOffer o, CosmeticShopController c) async {
  final yeter = c.canAfford(o);
  final eylem = await V21GameDialog.show<String>(
    context,
    subtitle: 'ÖNİZLEME'.tr,
    title: o.name.contains(': ') ? o.name.split(': ').last : o.name,
    message: o.description,
    content: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SizedBox(
        key: const Key('kozmetik-onizleme'),
        height: 150,
        child: CosmeticOfferArt(slug: o.itemSlug, slot: o.slot, size: 150, animate: true),
      ),
    ),
    actions: [
      if (o.owned && !o.equipped && o.slot != 'emote')
        V21DialogAction('GİY'.tr, tone: V21ButtonTone.blue, result: 'equip'),
      if (!o.owned)
        V21DialogAction(
          yeter ? '{p} ELMAS'.trArgs({'p': o.priceGems}) : 'ELMAS YETMİYOR'.tr,
          tone: V21ButtonTone.green,
          result: yeter ? 'buy' : null,
        ),
      V21DialogAction('KAPAT'.tr, tone: V21ButtonTone.purple, result: null),
    ],
  );
  if (!context.mounted) return;
  if (eylem == 'equip') {
    await c.equip(o);
  } else if (eylem == 'buy') {
    await confirmCosmeticPurchase(context, o, c);
  }
}

/// Stil puanıyla alım onayı
Future<void> confirmStylePurchase(BuildContext context, CosmeticOffer o, CosmeticShopController c) async {
  final evet = await V21GameDialog.show<bool>(
    context,
    subtitle: 'SATIN AL'.tr,
    title: o.name.contains(': ') ? o.name.split(': ').last : o.name,
    message: '{n} stil puanı harcanacak.'.trArgs({'n': o.priceStyle ?? 0}),
    actions: [
      V21DialogAction('SATIN AL'.tr, tone: V21ButtonTone.green, result: true),
      V21DialogAction('VAZGEÇ'.tr, tone: V21ButtonTone.purple, result: false),
    ],
  );
  if (evet != true || !context.mounted) return;
  await c.buy(o, withStyle: true);
}

/// Açık onay: fiyat, ne kadarının ücretsiz/ücretli elmastan düşeceği
Future<void> confirmCosmeticPurchase(BuildContext context, CosmeticOffer o, CosmeticShopController c) async {
  final ucretsiz = c.freeGems < o.priceGems ? c.freeGems : o.priceGems;
  final ucretli = o.priceGems - ucretsiz;
  final evet = await V21GameDialog.show<bool>(
    context,
    subtitle: 'SATIN AL'.tr,
    title: o.name.contains(': ') ? o.name.split(': ').last : o.name,
    message: ucretli > 0
        ? '{p} elmas: {free} ücretsiz + {paid} satın alınmış elmas.'.trArgs({
            'p': o.priceGems,
            'free': ucretsiz,
            'paid': ucretli,
          })
        : '{p} elmas (ücretsiz elmasından).'.trArgs({'p': o.priceGems}),
    actions: [
      V21DialogAction('SATIN AL'.tr, tone: V21ButtonTone.green, result: true),
      V21DialogAction('VAZGEÇ'.tr, tone: V21ButtonTone.purple, result: false),
    ],
  );
  if (evet != true || !context.mounted) return;
  if (await c.buy(o) && context.mounted) {
    final giy = await V21GameDialog.show<bool>(
      context,
      title: 'TEBRİKLER!'.tr,
      message: '{name} artık senin.'.trArgs({'name': o.name}),
      actions: [
        if (o.slot != 'emote') V21DialogAction('ŞİMDİ GİY'.tr, tone: V21ButtonTone.blue, result: true),
        V21DialogAction('TAMAM'.tr, tone: V21ButtonTone.purple, result: false),
      ],
    );
    if (giy == true) {
      final guncel = c.offers.where((x) => x.id == o.id).firstOrNull;
      if (guncel != null) await c.equip(guncel);
    }
  }
}
