import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../features/energy/match_energy.dart';
import '../../ui_v21.dart';
import '../monetization/v21_ad_widgets.dart';

MatchEnergyController? matchEnergyController() =>
    getIt.isRegistered<MatchEnergyController>() ? getIt<MatchEnergyController>() : null;

String _clock(Duration d) {
  final s = d.inSeconds;
  return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Enerjiyi dinleyip çizer; yüklenmediyse ya da kapalıysa hiçbir şey çizmez
class _EnergyBuilder extends StatefulWidget {
  final Widget Function(BuildContext context, MatchEnergyController c, MatchEnergy e) builder;
  const _EnergyBuilder({required this.builder});

  @override
  State<_EnergyBuilder> createState() => _EnergyBuilderState();
}

class _EnergyBuilderState extends State<_EnergyBuilder> {
  final _c = matchEnergyController();

  @override
  void initState() {
    super.initState();
    _c?.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final e = c.value;
        return e == null ? const SizedBox.shrink() : widget.builder(context, c, e);
      },
    );
  }
}

/// ⚡ 7/10 hapı (ana sayfa ve maça hazırlık); dokununca ayrıntı açılır
class V21MatchEnergyPill extends StatelessWidget {
  final double scale;
  const V21MatchEnergyPill({super.key, this.scale = 1});

  @override
  Widget build(BuildContext context) => _EnergyBuilder(
    builder: (context, c, e) => V21ResourcePill(
      key: const Key('mac-enerjisi'),
      icon: Icon(Icons.bolt_rounded, size: 26 * scale, color: e.isEmpty ? V21Colors.danger : V21Colors.goldTop),
      value: null,
      text: '${e.energy}/${e.max}',
      semanticsName: 'maç enerjisi'.tr,
      semanticsLabel: 'Maç enerjisi {energy} / {max}. Ayrıntı için dokun'.trArgs({'energy': e.energy, 'max': e.max}),
      scale: scale,
      onTap: () => showMatchEnergy(context),
    ),
  );
}

/// Enerji penceresi: durum, kalan süre, içecek kullan / satın al.
/// [blocked]: oyuncu enerjisi yokken maç aramaya çalıştı.
Future<void> showMatchEnergy(BuildContext context, {bool blocked = false}) async {
  final c = matchEnergyController();
  if (c == null) return;
  c.clearMessages();
  await V21GameDialog.show<void>(
    context,
    subtitle: 'MAÇ ENERJİSİ'.tr,
    title: blocked ? 'ENERJİN BİTTİ'.tr : 'ENERJİ'.tr,
    message: blocked
        ? 'Dereceli maç için enerjinin dolmasını bekle ya da enerji içeceği kullan. Antrenman ve arkadaş maçı enerji istemez.'.tr
        : 'Dereceli maçı kaybedersen 1 enerji azalır. Kazanırsan ya da berabere kalırsan azalmaz.'.tr,
    content: const _EnergyDetails(),
    actions: [V21DialogAction('KAPAT'.tr, tone: V21ButtonTone.blue)],
  );
}

class _EnergyDetails extends StatefulWidget {
  const _EnergyDetails();

  @override
  State<_EnergyDetails> createState() => _EnergyDetailsState();
}

class _EnergyDetailsState extends State<_EnergyDetails> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _EnergyBuilder(
    builder: (context, c, e) {
      final left = c.untilNext;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${e.energy}/${e.max}',
            textAlign: TextAlign.center,
            style: V21Type.title(34, color: e.isEmpty ? V21Colors.danger : V21Colors.goldTop, shadows: V21Type.inkShadow(1)),
          ),
          const SizedBox(height: 6),
          _Cells(e: e),
          const SizedBox(height: 6),
          Text(
            left == null
                ? 'Enerjin dolu.'.tr
                : 'Sonraki enerji: {p} · {dk} dakikada 1 dolar'.trArgs({'p': _clock(left), 'dk': e.refillMinutes}),
            textAlign: TextAlign.center,
            style: V21Type.label(12.5, weight: FontWeight.w700, color: V21Colors.textMuted),
          ),
          const SizedBox(height: 14),
          _DrinkActions(c: c, e: e, scale: 1),
          // 093: enerji bitince reklamla +1 (sunucu kapattıysa görünmez)
          if (e.isEmpty) V21EnergyAdOffer(onRewarded: c.refresh),
        ],
      );
    },
  );
}

class _Cells extends StatelessWidget {
  final MatchEnergy e;
  const _Cells({required this.e});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      children: [
        for (var i = 0; i < e.max; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Container(
              height: 16,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: V21Colors.ink, width: 2),
                color: i < e.energy ? V21Colors.goldTop : const Color(0xFF1E1150),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// KULLAN ve SATIN AL düğmeleri + sonuç mesajı
class _DrinkActions extends StatelessWidget {
  final MatchEnergyController c;
  final MatchEnergy e;
  final double scale;
  const _DrinkActions({required this.c, required this.e, required this.scale});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    final msg = c.error ?? c.info;
    V21ButtonStatus status(bool ok) => ok && !c.busy ? V21ButtonStatus.normal : V21ButtonStatus.disabled;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: V21GameButton(
                key: const Key('enerji-kullan'),
                label: 'KULLAN ({n})'.trArgs({'n': e.drinks}),
                tone: V21ButtonTone.green,
                size: V21ButtonSize.small,
                scale: k,
                status: status(e.canDrink),
                semanticsLabel: 'Enerji içeceği kullan: +{p} enerji. Çantanda {n} adet var'.trArgs({'p': e.drinkEnergy, 'n': e.drinks}),
                onPressed: c.drink,
              ),
            ),
            SizedBox(width: 8 * k),
            Expanded(
              child: V21GameButton(
                key: const Key('enerji-satin-al'),
                label: '{gems} ELMAS'.trArgs({'gems': e.drinkGems}),
                size: V21ButtonSize.small,
                leading: V21GemIcon(size: 18 * k),
                scale: k,
                status: status(!e.bagFull),
                semanticsLabel: '{gems} elmasa 1 enerji içeceği al'.trArgs({'gems': e.drinkGems}),
                onPressed: c.buyDrink,
              ),
            ),
          ],
        ),
        SizedBox(height: 8 * k),
        Text(
          'İçecek +{p} enerji verir. Bugün {a}/{b} kullanıldı.'.trArgs({'p': e.drinkEnergy, 'a': e.drinksToday, 'b': e.dailyLimit}),
          textAlign: TextAlign.center,
          style: V21Type.label(12 * k, weight: FontWeight.w700, color: V21Colors.textMuted),
        ),
        if (msg != null) ...[
          SizedBox(height: 6 * k),
          Semantics(
            liveRegion: true,
            child: Text(
              msg,
              key: const Key('enerji-mesaji'),
              textAlign: TextAlign.center,
              style: V21Type.label(13 * k, weight: FontWeight.w800, color: c.error != null ? V21Colors.danger : V21Colors.successText),
            ),
          ),
        ],
      ],
    );
  }
}

/// MAĞAZA: enerji içeceği kartı
class V21EnergyStoreCard extends StatelessWidget {
  final double scale;
  const V21EnergyStoreCard({super.key, this.scale = 1});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return _EnergyBuilder(
      builder: (context, c, e) => Padding(
        padding: EdgeInsets.only(bottom: 18 * k),
        child: V21GamePanel(
          key: const Key('magaza-enerji'),
          scale: k,
          padding: EdgeInsets.all(12 * k),
          child: Row(
            children: [
              V21ItemArt(category: 'energy_drink', size: 78 * k),
              SizedBox(width: 10 * k),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text('ENERJİ İÇECEĞİ'.tr, style: V21Type.title(22 * k, shadows: V21Type.inkShadow(k))),
                          ),
                        ),
                        SizedBox(width: 6 * k),
                        Icon(Icons.bolt_rounded, size: 20 * k, color: V21Colors.goldTop),
                        Text('${e.energy}/${e.max}', style: V21Type.title(20 * k, color: V21Colors.goldTop)),
                      ],
                    ),
                    SizedBox(height: 8 * k),
                    _DrinkActions(c: c, e: e, scale: k * 0.95),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// MAÇ SONU: "−1 ENERJİ · 6/10 kaldı" (yalnız dereceli maçı kaybedene)
class V21MatchEnergyLossLine extends StatelessWidget {
  final double scale;
  const V21MatchEnergyLossLine({super.key, this.scale = 1});

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return _EnergyBuilder(
      builder: (context, c, e) => Padding(
        padding: EdgeInsets.only(top: 10 * k),
        child: V21Tap(
          onTap: () => showMatchEnergy(context),
          child: V21GamePanel(
            key: const Key('mac-sonu-enerji'),
            scale: k,
            padding: EdgeInsets.symmetric(horizontal: 12 * k, vertical: 10 * k),
            child: Row(
              children: [
                Icon(Icons.bolt_rounded, size: 34 * k, color: e.isEmpty ? V21Colors.danger : V21Colors.goldTop),
                SizedBox(width: 10 * k),
                Expanded(
                  child: Text(
                    '-{n} ENERJİ'.trArgs({'n': e.lossCost}),
                    style: V21Type.title(20 * k, shadows: V21Type.inkShadow(k * 0.7)),
                  ),
                ),
                Text('${e.energy}/${e.max}', style: V21Type.title(22 * k, color: V21Colors.goldTop)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
