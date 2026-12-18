import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/router/app_routes.dart';
import '../../../features/referral/referral.dart';
import '../../ui_v21.dart';

/// ARKADAŞINI DAVET ET (091)
///
///   ‹ ARKADAŞINI DAVET ET
///   Ödül açıklaması (iki taraf da elmas kazanır)
///   [ K7M2QX9A ]  KOPYALA · PAYLAŞ
///   Davet ettiklerin: 3 · ödül kazandıran: 1
///   Seni X davet etti: 1/3 maç           (davet edilen oyuncu)
///   Arkadaşının kodu: [_____] KODU GİR    (hesap 7 günden yeniyse)
class V21ReferralScreen extends StatefulWidget {
  const V21ReferralScreen({super.key});

  @override
  State<V21ReferralScreen> createState() => _V21ReferralScreenState();
}

class _V21ReferralScreenState extends State<V21ReferralScreen> {
  late final ReferralController _c = ReferralController(getIt<ReferralApi>())..load();
  final _kod = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Bağlantıdan gelip henüz girilemeyen kod varsa alana yazılır
    if (getIt.isRegistered<PendingReferral>()) {
      getIt<PendingReferral>().peek().then((k) {
        if (k != null && mounted && _kod.text.isEmpty) _kod.text = k;
      });
    }
  }

  @override
  void dispose() {
    _kod.dispose();
    _c.dispose();
    super.dispose();
  }

  Future<void> _paylas(ReferralStatus s) async {
    // dart format off
    final metin = "Futbol Card Arena'da benimle oyna! Davet kodum: {code}\nKodu oyunda gir, {n} maç oyna, ikimiz de {g} elmas kazanalım.\n{url}"
        .trArgs({'code': s.code, 'n': s.matchesNeeded, 'g': s.inviteeGems, 'url': ReferralLinks.shareUrl(s.code)});
    // dart format on
    await SharePlus.instance.share(ShareParams(text: metin, subject: 'Futbol Card Arena daveti'.tr));
  }

  Future<void> _kopyala(String kod) async {
    await Clipboard.setData(ClipboardData(text: kod));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Davet kodu kopyalandı'.tr)));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c,
    builder: (context, _) => V21InnerPage(
      title: 'ARKADAŞINI DAVET ET'.tr,
      route: AppRoutes.referral,
      fallbackRoute: AppRoutes.social,
      state: _c.status == null ? (_c.loading ? V21PageState.loading : V21PageState.error) : V21PageState.ready,
      errorMessage: _c.error,
      onRetry: _c.load,
      onRefresh: _c.load,
      children: (context, k) => _icerik(context, _c.status!, k),
    ),
  );

  List<Widget> _icerik(BuildContext context, ReferralStatus s, double k) {
    final metin = V21Type.label(13 * k, weight: FontWeight.w700, color: V21Colors.textMuted, height: 1.45);
    Widget panel(Widget child) => Padding(
      padding: EdgeInsets.only(bottom: 12 * k),
      child: V21GamePanel(scale: k, radius: 16, padding: EdgeInsets.all(14 * k), child: child),
    );
    return [
      panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'İKİNİZ DE KAZANIN'.tr,
              textAlign: TextAlign.center,
              style: V21Type.title(20 * k, shadows: V21Type.inkShadow(k * 0.7)),
            ),
            SizedBox(height: 6 * k),
            Text(
              'Arkadaşın kodunla katılıp {n} maç oynayınca o {gi} elmas, sen {go} elmas kazanırsın.'.trArgs({
                'n': s.matchesNeeded,
                'gi': s.inviteeGems,
                'go': s.inviterGems,
              }),
              textAlign: TextAlign.center,
              style: metin,
            ),
            SizedBox(height: 14 * k),
            Container(
              padding: EdgeInsets.symmetric(vertical: 12 * k),
              decoration: BoxDecoration(
                color: V21Colors.ink.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(12 * k),
                border: Border.all(color: V21Colors.goldTop, width: 2 * k),
              ),
              child: SelectableText(
                s.code,
                key: const Key('davet-kodum'),
                textAlign: TextAlign.center,
                style: V21Type.title(30 * k, color: Colors.white).copyWith(letterSpacing: 6 * k),
              ),
            ),
            SizedBox(height: 12 * k),
            Row(
              children: [
                Expanded(
                  child: V21GameButton(
                    key: const Key('davet-kopyala'),
                    label: 'KOPYALA'.tr,
                    tone: V21ButtonTone.blue,
                    size: V21ButtonSize.medium,
                    scale: k,
                    onPressed: () => _kopyala(s.code),
                  ),
                ),
                SizedBox(width: 10 * k),
                Expanded(
                  child: V21GameButton(
                    key: const Key('davet-paylas'),
                    label: 'PAYLAŞ'.tr,
                    tone: V21ButtonTone.green,
                    size: V21ButtonSize.medium,
                    scale: k,
                    onPressed: () => _paylas(s),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      V21SectionTitle('DAVET ETTİKLERİN'.tr, trailing: '${s.invited}', scale: k),
      if (s.recent.isEmpty)
        Padding(
          padding: EdgeInsets.only(bottom: 12 * k),
          child: Text('Henüz kimse kodunla katılmadı.'.tr, textAlign: TextAlign.center, style: metin),
        )
      else ...[
        for (final d in s.recent)
          Padding(
            padding: EdgeInsets.only(bottom: 6 * k),
            child: Row(
              children: [
                Icon(
                  d.qualified ? Icons.check_circle_rounded : Icons.hourglass_top_rounded,
                  color: d.qualified ? V21Colors.success : V21Colors.textMuted,
                  size: 20 * k,
                ),
                SizedBox(width: 8 * k),
                Expanded(
                  child: Text(d.username, style: V21Type.label(14 * k, weight: FontWeight.w800, color: Colors.white)),
                ),
                Text(
                  d.qualified ? 'ÖDÜL VERİLDİ'.tr : 'MAÇ BEKLENİYOR'.tr,
                  style: V21Type.label(11 * k, weight: FontWeight.w900, color: V21Colors.textMuted),
                ),
              ],
            ),
          ),
        if (s.rewarded >= s.inviterCap)
          Text(
            'Davet ödülü sınırına ({n}) ulaştın. Arkadaşların kodunla yine ödül kazanır.'.trArgs({'n': s.inviterCap}),
            textAlign: TextAlign.center,
            style: metin,
          ),
        SizedBox(height: 8 * k),
      ],
      if (s.invitedBy != null)
        panel(
          Text(
            s.myProgress == null
                ? 'Seni {name} davet etti. Davet ödülünü aldın.'.trArgs({'name': s.invitedBy!})
                : 'Seni {name} davet etti. {p}/{n} maç: bitince ikiniz de elmas kazanacaksınız.'.trArgs({
                    'name': s.invitedBy!,
                    'p': s.myProgress!,
                    'n': s.matchesNeeded,
                  }),
            key: const Key('davet-eden'),
            textAlign: TextAlign.center,
            style: V21Type.label(14 * k, weight: FontWeight.w800, color: Colors.white, height: 1.4),
          ),
        ),
      if (s.canEnterCode) ...[
        V21SectionTitle('ARKADAŞININ KODU'.tr, scale: k),
        Text(
          'Seni bir arkadaşın davet ettiyse kodunu gir. Hesabını açtıktan sonraki {d} gün içinde girebilirsin.'.trArgs({
            'd': s.entryDays,
          }),
          style: metin,
        ),
        SizedBox(height: 8 * k),
        TextField(
          key: const Key('davet-kodu-gir'),
          controller: _kod,
          textCapitalization: TextCapitalization.characters,
          maxLength: 12,
          style: V21Type.title(20 * k, color: Colors.white).copyWith(letterSpacing: 3 * k),
          decoration: const InputDecoration(
            counterText: '',
            hintText: 'XXXXXXXX',
            hintStyle: TextStyle(color: V21Colors.textMuted),
          ),
        ),
        SizedBox(height: 10 * k),
        V21GameButton(
          key: const Key('davet-kodu-gonder'),
          label: 'KODU GİR'.tr,
          tone: V21ButtonTone.gold,
          size: V21ButtonSize.medium,
          scale: k,
          status: _c.submitting ? V21ButtonStatus.loading : V21ButtonStatus.normal,
          onPressed: () => _c.apply(_kod.text),
        ),
      ],
      if (_c.error != null || _c.info != null) ...[
        SizedBox(height: 10 * k),
        Text(
          _c.error ?? _c.info!,
          key: const Key('davet-mesaj'),
          textAlign: TextAlign.center,
          style: V21Type.label(
            13 * k,
            weight: FontWeight.w800,
            color: _c.error != null ? V21Colors.danger : V21Colors.successText,
          ),
        ),
      ],
    ];
  }
}
