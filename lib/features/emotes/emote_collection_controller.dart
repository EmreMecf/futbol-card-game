import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../../core/l10n/app_language.dart';
import '../../core/utils/result.dart';
import 'emote_api.dart';
import 'emote_assets.dart';

/// Sunucu hata kodu → mesaj
String emoteDeckError(String? code) => switch (code) {
  'emote_deck_empty' => 'Destede en az bir emoji olmalı.'.tr,
  'emote_deck_full' => 'Deste dolu: önce bir emoji çıkar.'.tr,
  'emote_not_owned' => 'Bu emojiye sahip değilsin.'.tr,
  _ => 'Deste kaydedilemedi, tekrar dene.'.tr,
};

/// Emoji koleksiyonu: katalog, sahiplik ve aktif deste (satın alma kozmetik
/// mağazasındadır). Uygulamada görseli olmayan emoji listelenmez.
class EmoteCollectionController extends ChangeNotifier {
  final EmoteApi _api;
  EmoteCollectionController(this._api);

  EmoteOverview? _veri;
  EmoteOverview? get overview => _veri;

  bool _yukleniyor = false;
  bool get loading => _yukleniyor;

  bool _kaydediliyor = false;
  bool get saving => _kaydediliyor;

  String? _hata;
  String? get error => _hata;

  /// null: hepsi
  String? _filtre;
  String? get rarityFilter => _filtre;

  bool _kapandi = false;
  void _bildir() {
    if (!_kapandi) notifyListeners();
  }

  List<EmoteInfo> get _hepsi => [
    for (final e in _veri?.emotes ?? const <EmoteInfo>[])
      if (emoteBundled(e.slug)) e,
  ];

  List<String> get deck => [
    for (final s in _veri?.deck ?? const <String>[])
      if (emoteBundled(s)) s,
  ];

  EmoteInfo? info(String slug) => _hepsi.where((e) => e.slug == slug).firstOrNull;

  List<EmoteInfo> get owned => [
    for (final e in _hepsi)
      if (e.owned && (_filtre == null || e.rarity == _filtre)) e,
  ];

  List<EmoteInfo> get locked => [
    for (final e in _hepsi)
      if (!e.owned && (_filtre == null || e.rarity == _filtre)) e,
  ];

  void filter(String? rarity) {
    _filtre = rarity;
    _bildir();
  }

  Future<void> load() async {
    _yukleniyor = true;
    _bildir();
    final r = await Result.guard(_api.overview);
    _yukleniyor = false;
    final j = r.dataOrNull;
    if (j != null) {
      _veri = EmoteOverview.fromJson(j);
      _hata = null;
    } else {
      _hata = r.errorOrNull?.message;
    }
    _bildir();
  }

  bool inDeck(String slug) => deck.contains(slug);
  bool get deckFull => deck.length >= (_veri?.deckMax ?? 8);

  Future<bool> add(String slug) async {
    if (inDeck(slug)) return false;
    if (deckFull) {
      _hata = emoteDeckError('emote_deck_full');
      _bildir();
      return false;
    }
    return _kaydet([...deck, slug]);
  }

  Future<bool> remove(String slug) async {
    if (!inDeck(slug)) return false;
    if (deck.length == 1) {
      _hata = emoteDeckError('emote_deck_empty');
      _bildir();
      return false;
    }
    return _kaydet([
      for (final s in deck)
        if (s != slug) s,
    ]);
  }

  Future<bool> _kaydet(List<String> yeni) async {
    if (_kaydediliyor || _veri == null) return false;
    _kaydediliyor = true;
    _hata = null;
    _bildir();
    final r = await Result.guard(() => _api.saveDeck(yeni));
    _kaydediliyor = false;
    if (r.errorOrNull != null) {
      _hata = emoteDeckError(r.errorOrNull!.technicalDetail);
      _bildir();
      return false;
    }
    await load();
    return true;
  }

  @override
  void dispose() {
    _kapandi = true;
    super.dispose();
  }
}
