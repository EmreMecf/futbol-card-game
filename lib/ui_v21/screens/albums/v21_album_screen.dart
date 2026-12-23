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
import '../../ui_v21.dart';

/// 101 — KOLEKSİYON ALBÜMLERİ: kaleci, orta saha ve forvet seti.
class V21AlbumScreen extends StatefulWidget {
  /// Yalnız testler
  @visibleForTesting
  final AlbumApi? debugApi;
  const V21AlbumScreen({super.key, this.debugApi});

  @override
  State<V21AlbumScreen> createState() => _V21AlbumScreenState();
}

class _V21AlbumScreenState extends State<V21AlbumScreen> {
  late final AlbumApi _api = widget.debugApi ?? AlbumApi(getIt<ApiClient>());
  AlbumState? _s;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    final r = await Result.guard(() => _api.state(view: true));
    if (!mounted) return;
    setState(() {
      _s = r.dataOrNull ?? _s;
      _error = r.errorOrNull?.message;
    });
  }

  TextStyle _text(double k, {Color color = Colors.white, double size = 13}) =>
      V21Type.label(size * k, weight: FontWeight.w700, color: color, height: 1.4);

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return V21InnerPage(
      title: 'ALBÜMLER'.tr,
      route: AppRoutes.albums,
      fallbackRoute: AppRoutes.collection,
      state: s == null
          ? (_error == null ? V21PageState.loading : V21PageState.error)
          : s.open
          ? V21PageState.ready
          : V21PageState.disabled,
      errorMessage: _error,
      onRetry: _load,
      onRefresh: _load,
      disabledTitle: 'ALBÜMLER KAPALI'.tr,
      disabledMessage: 'Albümler şu an açık değil. Kartların koleksiyonunda duruyor.'.tr,
      children: (context, k) => [
        for (final set in s!.sets) ...[_set(s, set, k), SizedBox(height: 18 * k)],
        Text(
          'Bir kez aldığın oyuncu albümde kalır; kart elinden çıksa da ilerlemen silinmez. Aynı oyuncunun kopyası, seviyesi ve görünümü ilerlemeyi artırmaz.'.tr,
          textAlign: TextAlign.center,
          style: _text(k, color: V21Colors.textMuted, size: 12),
        ),
        SizedBox(height: 16 * k),
      ],
    );
  }

  Widget _set(AlbumState s, AlbumSet set, double k) {
    final name = switch (set.position) {
      CardPosition.goalkeeper => 'KALECİLER'.tr,
      CardPosition.midfielder => 'ORTA SAHALAR'.tr,
      CardPosition.forward => 'FORVETLER'.tr,
      CardPosition.defender => 'DEFANSLAR'.tr,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        V21SectionTitle(name, trailing: '${set.done}/${set.total}', scale: k),
        V21ProgressBar(
          value: set.total == 0 ? 0 : set.done / set.total,
          height: 12 * k,
          trackColor: const Color(0xFF201046),
          fillColors: const [Color(0xFFFFE27A), Color(0xFFE0A030)],
          semanticsLabel: '{set}: {total} oyuncunun {done} tanesi toplandı'.trArgs({'set': name, 'total': set.total, 'done': set.done}),
        ),
        SizedBox(height: 10 * k),
        Wrap(
          spacing: 8 * k,
          runSpacing: 8 * k,
          alignment: WrapAlignment.center,
          children: [for (final c in set.cards) _card(c, k)],
        ),
        SizedBox(height: 8 * k),
        if (set.completed)
          Text('SET TAMAMLANDI'.tr, textAlign: TextAlign.center, style: _text(k, size: 14, color: V21Colors.successText))
        else ...[
          for (final e in set.missing.entries)
            if (s.sources[e.key]?.text case final t? when t.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(bottom: 4 * k),
                child: Text(
                  e.key == CardTier.bronze
                      ? 'Eksik {n} bronz oyuncu: {yer}'.trArgs({'n': e.value, 'yer': t})
                      : 'Eksik {n} gümüş oyuncu: {yer}'.trArgs({'n': e.value, 'yer': t}),
                  style: _text(k),
                ),
              ),
          SizedBox(height: 4 * k),
          Row(
            children: [
              Expanded(
                child: V21GameButton(
                  label: 'MAÇ OYNA'.tr,
                  tone: V21ButtonTone.green,
                  size: V21ButtonSize.small,
                  scale: k,
                  onPressed: () => context.go(AppRoutes.home),
                ),
              ),
              SizedBox(width: 8 * k),
              Expanded(
                child: V21GameButton(
                  label: 'MAĞAZA'.tr,
                  tone: V21ButtonTone.purple,
                  size: V21ButtonSize.small,
                  scale: k,
                  onPressed: () => context.go(AppRoutes.store),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _card(AlbumCard a, double k) {
    final c = a.card;
    final card = V21PlayerCard(name: c.fullName, artKey: c.slug, position: c.position, tier: c.tier, power: c.power, width: 96 * k);
    if (a.collected) return card;
    // Eksik oyuncu: soluk kart ve kilit; renk tek başına bilgi taşımaz
    return Semantics(
      container: true,
      label: '{name}, eksik'.trArgs({'name': c.fullName}),
      child: ExcludeSemantics(
        child: Stack(
          alignment: Alignment.center,
          children: [
            Opacity(opacity: .35, child: card),
            Icon(Icons.lock_rounded, size: 32 * k, color: Colors.white),
          ],
        ),
      ),
    );
  }
}
