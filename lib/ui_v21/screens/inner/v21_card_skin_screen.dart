import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/result.dart';
import '../../../features/albums/album_api.dart';
import '../../../features/items/presentation/viewmodel/items_view_model.dart';
import '../../../features/monetization/cosmetics/cosmetic_shop.dart';
import '../../../features/settings/presentation/viewmodel/settings_view_model.dart';
import '../../../features/social/social_api.dart' show ShownCard;
import '../../components/v21_card_skin.dart';
import '../../ui_v21.dart';

/// Katalogdaki hareketli temalar. Özellik kapalıyken sunucu göndermez.
List<ItemDefinition> v21AnimatedSkins(ItemInventory? e) => [
  for (final d in e?.catalog ?? const <ItemDefinition>[])
    if (d.cosmeticSlot == 'card_skin' && V21CardSkin.supports(d.slug)) d,
];

/// 103 — KART GÖRÜNÜMLERİ: temayı oyuncunun kendi kartında dener, kuşanır,
/// çıkarır ve hareketi kapatır. Sahipliğe sunucu karar verir.
class V21CardSkinScreen extends StatefulWidget {
  /// Yalnız testler
  @visibleForTesting
  final Future<List<ShownCard>> Function()? debugCards;
  const V21CardSkinScreen({super.key, this.debugCards});

  @override
  State<V21CardSkinScreen> createState() => _V21CardSkinScreenState();
}

class _V21CardSkinScreenState extends State<V21CardSkinScreen> {
  final ItemsViewModel _vm = getIt<ItemsViewModel>();
  final SettingsViewModel? _settings = getIt.isRegistered<SettingsViewModel>() ? getIt<SettingsViewModel>() : null;
  final CosmeticShopController? _shop = getIt.isRegistered<CosmeticShopController>()
      ? getIt<CosmeticShopController>()
      : null;

  List<ShownCard> _cards = const [];
  int _card = 0;

  /// Denenen görünüm; '' = klasik, null = oyuncu henüz dokunmadı
  String? _picked;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    unawaited(_shop?.load());
    unawaited(_loadCards());
    await _vm.load();
  }

  /// Kartlar yüklenemezse örnek kartla devam edilir; ekran kapanmaz
  Future<void> _loadCards() async {
    final load =
        widget.debugCards ?? (getIt.isRegistered<ApiClient>() ? AlbumApi(getIt<ApiClient>()).owned : null);
    if (load == null) return;
    final cards = (await Result.guard(load)).dataOrNull;
    if (!mounted || cards == null) return;
    setState(() {
      _cards = [...cards]..sort((a, b) => b.power.compareTo(a.power));
      _card = 0;
    });
  }

  @override
  void dispose() {
    _vm.dispose();
    _shop?.dispose();
    super.dispose();
  }

  TextStyle _text(double k, {Color color = Colors.white, double size = 13}) =>
      V21Type.label(size * k, weight: FontWeight.w700, color: color, height: 1.35);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_vm, _settings, _shop]),
    builder: (context, _) {
      final e = _vm.inventory;
      final open = e != null && e.enabled && v21AnimatedSkins(e).isNotEmpty;
      return V21InnerPage(
        title: 'KART GÖRÜNÜMLERİ'.tr,
        route: AppRoutes.cardSkins,
        fallbackRoute: AppRoutes.inventory,
        state: e == null
            ? (_vm.isLoading ? V21PageState.loading : V21PageState.error)
            : (open ? V21PageState.ready : V21PageState.disabled),
        errorMessage: _vm.errorMessage,
        onRetry: _load,
        onRefresh: _load,
        disabledTitle: 'KART GÖRÜNÜMLERİ KAPALI'.tr,
        disabledMessage: 'Kart görünümleri şu an açık değil. Sahip oldukların duruyor.'.tr,
        children: (context, k) => _content(context, e!, k),
      );
    },
  );

  List<Widget> _content(BuildContext context, ItemInventory e, double k) {
    // Hareketli temalar + oyuncunun önceden sahip olduğu görünümler
    final skins = [
      for (final d in e.catalog)
        if (d.cosmeticSlot == 'card_skin' && (V21CardSkin.supports(d.slug) || e.quantity(d.slug) > 0)) d,
    ];
    final worn = e.equipped['card_skin'] ?? '';
    final slug = _picked ?? (worn.isEmpty ? v21AnimatedSkins(e).first.slug : worn);
    final def = skins.where((d) => d.slug == slug).firstOrNull;
    return [
      if ((_vm.actionError ?? _vm.lastInfo) case final info?) ...[
        Semantics(
          liveRegion: true,
          child: Text(
            info,
            textAlign: TextAlign.center,
            style: _text(k, color: _vm.actionError != null ? V21Colors.danger : V21Colors.successText),
          ),
        ),
        SizedBox(height: 8 * k),
      ],
      _preview(slug, k),
      SizedBox(height: 10 * k),
      Text(
        def?.description ?? 'Kartın her zamanki görünümü.'.tr,
        textAlign: TextAlign.center,
        style: _text(k),
      ),
      SizedBox(height: 10 * k),
      Center(child: SizedBox(width: 240 * k, child: _action(context, e, def, worn, k))),
      SizedBox(height: 16 * k),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8 * k,
        runSpacing: 8 * k,
        children: [
          _tile('', 'Klasik'.tr, worn.isEmpty ? 'GİYİLİ'.tr : '', slug, k),
          for (final d in skins) _tile(d.slug, _name(d), _status(e, d, worn), slug, k),
        ],
      ),
      SizedBox(height: 16 * k),
      if (_settings case final s?) _motion(context, s, k),
      SizedBox(height: 12 * k),
      Text(
        'Görünüm yalnız kartın arka planını değiştirir ve maçta yalnız sen görürsün. Güç, mevki, süre ve maç kuralları aynı kalır.'.tr,
        textAlign: TextAlign.center,
        style: _text(k, color: V21Colors.textMuted, size: 12),
      ),
      SizedBox(height: 16 * k),
    ];
  }

  /// "Kart görünümü: Kor Alevi" → "Kor Alevi"
  String _name(ItemDefinition d) => d.name.split(': ').last;

  bool _usable(ItemInventory e, ItemDefinition d) => e.quantity(d.slug) > 0 || d.params['free'] == true;

  String _status(ItemInventory e, ItemDefinition d, String worn) => d.slug == worn
      ? 'GİYİLİ'.tr
      : e.quantity(d.slug) > 0
      ? 'SENDE'.tr
      : d.params['free'] == true
      ? 'ÜCRETSİZ'.tr
      : 'KİLİTLİ'.tr;

  Widget _face(ShownCard? c, String slug, double width, {bool motion = true}) => V21PlayerCard(
    name: c?.fullName ?? 'ÖRNEK'.tr,
    artKey: c?.slug,
    position: c?.position ?? CardPosition.forward,
    tier: c?.tier ?? CardTier.gold,
    power: c?.power ?? 84,
    width: width,
    skin: slug.isEmpty ? null : slug,
    skinMotion: motion,
  );

  Widget _preview(String slug, double k) {
    final c = _cards.isEmpty ? null : _cards[_card];
    Widget arrow(IconData icon, String label, int step) => V21IconPill(
      icon: icon,
      semanticsLabel: label,
      scale: k,
      height: 48,
      onTap: () => setState(() => _card = (_card + step) % _cards.length),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (_cards.length > 1) arrow(Icons.chevron_left_rounded, 'Önceki kart'.tr, -1),
        SizedBox(width: 12 * k),
        _face(c, slug, 170 * k),
        SizedBox(width: 12 * k),
        if (_cards.length > 1) arrow(Icons.chevron_right_rounded, 'Sonraki kart'.tr, 1),
      ],
    );
  }

  Widget _action(BuildContext context, ItemInventory e, ItemDefinition? def, String worn, double k) {
    final busy = _vm.busySlug != null;
    V21GameButton button(String label, VoidCallback? onPressed, V21ButtonTone tone) => V21GameButton(
      key: const Key('gorunum-eylem'),
      label: label,
      tone: tone,
      size: V21ButtonSize.medium,
      scale: k,
      status: busy
          ? V21ButtonStatus.loading
          : onPressed == null
          ? V21ButtonStatus.disabled
          : V21ButtonStatus.normal,
      onPressed: onPressed,
    );
    Future<void> takeOff() async {
      final d = e.definition(worn);
      if (d != null && await _vm.unequip(d) && mounted) setState(() => _picked = '');
    }

    if (def == null) {
      return worn.isEmpty
          ? button('GİYİLİ'.tr, null, V21ButtonTone.purple)
          : button('KLASİĞE DÖN'.tr, takeOff, V21ButtonTone.green);
    }
    if (def.slug == worn) return button('ÇIKAR'.tr, takeOff, V21ButtonTone.purple);
    if (_usable(e, def)) return button('KUŞAN'.tr, () => _vm.equip(def), V21ButtonTone.green);
    // Mağaza kapalıysa ya da teklif yayında değilse satış düğmesi yok
    if (_shop?.offers.any((o) => o.itemSlug == def.slug) ?? false) {
      return button('MAĞAZADA GÖR'.tr, () => context.push(AppRoutes.store), V21ButtonTone.gold);
    }
    return Text(
      'Bu görünüm henüz sunulmuyor. Kartında deneyebilirsin.'.tr,
      key: const Key('gorunum-kapali'),
      textAlign: TextAlign.center,
      style: _text(k, color: V21Colors.goldTop),
    );
  }

  Widget _tile(String slug, String name, String status, String picked, double k) {
    final on = slug == picked;
    return Semantics(
      button: true,
      selected: on,
      label: status.isEmpty ? name : '$name, $status',
      excludeSemantics: true,
      child: V21Tap(
        key: Key('gorunum-$slug'),
        onTap: () => setState(() => _picked = slug),
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 80 * k,
          padding: EdgeInsets.symmetric(vertical: 8 * k, horizontal: 4 * k),
          decoration: BoxDecoration(
            color: const Color(0xFF2E1675),
            borderRadius: BorderRadius.circular(14 * k),
            border: Border.all(color: on ? V21Colors.goldTop : V21Colors.ink, width: 3 * k),
          ),
          child: Column(
            children: [
              // Küçük kartlar durağan: ekranda tek kart oynar
              _face(_cards.isEmpty ? null : _cards[_card], slug, 58 * k, motion: false),
              SizedBox(height: 6 * k),
              SizedBox(
                height: 30 * k,
                child: Center(
                  child: Text(name, maxLines: 2, textAlign: TextAlign.center, style: _text(k, size: 11).copyWith(height: 1.1)),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(status, maxLines: 1, style: _text(k, size: 10, color: V21Colors.goldTop)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _motion(BuildContext context, SettingsViewModel s, double k) {
    // Temanın anahtarı açık olsa da genel ayar hareketi durdurabilir
    final blocked = !V21Motion.cardEffects(context);
    return V21GamePanel(
      scale: k,
      radius: 16,
      padding: EdgeInsets.all(12 * k),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Kart hareketi'.tr, style: V21Type.title(17 * k)),
                Text(
                  blocked
                      ? 'Şu an durağan: telefonun "animasyonları azalt" ayarı açık ya da Ayarlar\'da "Kart parıltısı" kapalı.'.tr
                      : 'Kapatırsan tema durağan görünür.'.tr,
                  style: _text(k, color: V21Colors.textMuted, size: 12),
                ),
              ],
            ),
          ),
          SizedBox(width: 10 * k),
          V21Toggle(
            key: const Key('kart-hareketi'),
            value: s.cardSkinMotion,
            onChanged: s.setCardSkinMotion,
            semanticsLabel: 'Kart hareketi'.tr,
            scale: k,
          ),
        ],
      ),
    );
  }
}
