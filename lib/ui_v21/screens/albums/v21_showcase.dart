import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/app_language.dart';
import '../../../core/utils/result.dart';
import '../../../features/albums/album_api.dart';
import '../../../features/social/social_api.dart';
import '../../ui_v21.dart';
import 'v21_album_gate.dart';

/// Vitrindeki kartlar (kendi profili ve açık profil)
class V21ShowcaseRow extends StatelessWidget {
  final List<ShownCard> cards;
  final double scale;
  const V21ShowcaseRow({super.key, required this.cards, required this.scale});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      for (final c in cards)
        V21PlayerCard(name: c.fullName, artKey: c.slug, position: c.position, tier: c.tier, power: c.power, width: 100 * scale),
    ],
  );
}

/// 101: oyuncunun kendi profilindeki vitrin bölümü. Özellik kapalıyken yer kaplamaz.
class V21ShowcaseSection extends StatelessWidget {
  final double scale;

  /// Yalnız testler
  @visibleForTesting
  final AlbumApi? debugApi;
  const V21ShowcaseSection({super.key, required this.scale, this.debugApi});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return V21AlbumGate(
      debugApi: debugApi,
      builder: (context, s, api, onChanged, _) => Padding(
        padding: EdgeInsets.only(bottom: 16 * k),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            V21SectionTitle('VİTRİN'.tr, scale: k),
            if (s.showcase.isEmpty)
              Text(
                'Profiline bakanlara göstermek için 3 karta kadar seç.'.tr,
                style: V21Type.label(12 * k, weight: FontWeight.w600, color: V21Colors.textMuted),
              )
            else
              V21ShowcaseRow(cards: s.showcase, scale: k),
            SizedBox(height: 8 * k),
            V21GameButton(
              key: const Key('vitrin-duzenle'),
              label: 'VİTRİNİ DÜZENLE'.tr,
              tone: V21ButtonTone.purple,
              size: V21ButtonSize.small,
              scale: k * 1.1,
              onPressed: () async {
                final yeni = await showModalBottomSheet<AlbumState>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => _Picker(api: api, initial: [for (final c in s.showcase) c.cardId]),
                );
                if (yeni != null && context.mounted) onChanged(yeni);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Picker extends StatefulWidget {
  final AlbumApi api;
  final List<String> initial;
  const _Picker({required this.api, required this.initial});

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  static const _max = 3;
  late final List<String> _selected = [...widget.initial];
  List<ShownCard>? _cards;
  bool _loadFailed = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await Result.guard(widget.api.owned);
    if (!mounted) return;
    setState(() {
      _cards = r.dataOrNull;
      _loadFailed = r.dataOrNull == null;
      // Pencere açılırken elden çıkmış kart seçili kalmasın
      if (_cards != null) _selected.removeWhere((id) => !_cards!.any((c) => c.cardId == id));
    });
  }

  void _toggle(String id) => setState(() {
    _error = null;
    if (_selected.remove(id)) return;
    if (_selected.length >= _max) {
      _error = 'Vitrinde 3 kart var. Önce birini çıkar.'.tr;
    } else {
      _selected.add(id);
    }
  });

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final r = await Result.guard(() => widget.api.saveShowcase(_selected));
    if (!mounted) return;
    if (r.dataOrNull case final s?) return Navigator.pop(context, s);
    setState(() {
      _saving = false;
      _error = 'Vitrin kaydedilemedi. Yeniden dene.'.tr;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cards = _cards;
    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: .88,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          decoration: BoxDecoration(
            color: const Color(0xFF2E1675),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: V21Colors.ink, width: 3),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text('VİTRİN {n}/3'.trArgs({'n': _selected.length}), style: V21Type.title(25))),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: 'Kapat'.tr,
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
              Text(
                'Hiç kart seçmeden kaydedersen vitrin kalkar.'.tr,
                style: V21Type.label(13, color: V21Colors.textMuted),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: cards == null
                    ? Center(
                        child: _loadFailed
                            ? TextButton(
                                onPressed: () {
                                  setState(() => _loadFailed = false);
                                  _load();
                                },
                                child: Text('Kartlar yüklenemedi. TEKRAR DENE'.tr),
                              )
                            : const CircularProgressIndicator(color: V21Colors.goldTop),
                      )
                    : cards.isEmpty
                    ? Center(child: Text('Henüz kartı yok.'.tr, style: V21Type.label(14, color: V21Colors.textMuted)))
                    : GridView.builder(
                        padding: const EdgeInsets.all(4),
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 124,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                          childAspectRatio: V21PlayerCard.baseWidth / V21PlayerCard.baseHeight,
                        ),
                        itemCount: cards.length,
                        itemBuilder: (context, i) {
                          final c = cards[i];
                          return LayoutBuilder(
                            builder: (context, box) => V21PlayerCard(
                              key: Key('vitrin-${c.cardId}'),
                              name: c.fullName,
                              artKey: c.slug,
                              position: c.position,
                              tier: c.tier,
                              power: c.power,
                              width: box.maxWidth,
                              selected: _selected.contains(c.cardId),
                              onTap: () => _toggle(c.cardId),
                            ),
                          );
                        },
                      ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(_error!, textAlign: TextAlign.center, style: V21Type.label(13, color: const Color(0xFFFF8A9B))),
                  ),
                ),
              const SizedBox(height: 8),
              V21GameButton(
                key: const Key('vitrin-kaydet'),
                label: 'KAYDET'.tr,
                tone: V21ButtonTone.green,
                size: V21ButtonSize.medium,
                status: _saving
                    ? V21ButtonStatus.loading
                    : (cards == null ? V21ButtonStatus.disabled : V21ButtonStatus.normal),
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
