import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/config/app_config.dart';
import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../features/referral/referral.dart';
import '../../ui_v21.dart';
import '../auth/v21_splash_art.dart' show V21Logo;

/// PAKETTEN ÇIKAN KARTI PAYLAŞ
///
/// Paket özetinde Altın ve üstü en iyi kart için "PAYLAŞ" düğmesi. Basınca
/// kart, oyun logosu ve oyuncunun davet bağlantısı tek bir resme (1080×1350,
/// Instagram dikey oranı) çizilir ve telefonun paylaşım menüsü açılır.
/// Bağlantıya tıklayan arkadaş davet sistemiyle (091) doğrudan mağazaya gider;
/// davet kodu alınamazsa (ağ yok) bağlantı sitenin ana sayfasıdır.
class PullShare {
  PullShare._();

  /// Paylaşılmaya değer kart mı? (Bronz/Gümüş paylaşım akışını kirletmesin)
  static bool worthSharing(InventoryCard? card) => card != null && card.tier.rank >= CardTier.gold.rank;

  /// Paylaşılan bağlantı: davet kodu varsa /d/KOD, yoksa ana sayfa
  static String link(String? inviteCode) =>
      inviteCode == null ? AppConfig.siteUrl : ReferralLinks.shareUrl(inviteCode);

  static Future<String?> _inviteCode() async {
    try {
      return (await getIt<ReferralApi>().status().timeout(const Duration(seconds: 6))).code;
    } catch (_) {
      return null;
    }
  }

  /// Resmi çizer ve paylaşım menüsünü açar
  static Future<void> share(BuildContext context, InventoryCard card) async {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    final kod = await _inviteCode();
    final url = link(kod);
    final r = V21Rarity.of(card.tier);
    // dart format off
    final metin = "Paketten {tier} {name} çıktı! Futbol Card Arena'da sen de kartlarını topla: {url}"
        .trArgs({'tier': r.name, 'name': card.fullName, 'url': url});
    // dart format on
    Uint8List? png;
    if (overlay != null && overlay.mounted) {
      png = await _render(overlay, V21PullShareCard(card: card, inviteCode: kod));
    }
    final params = png == null
        ? ShareParams(text: metin)
        : ShareParams(
            text: metin,
            files: [XFile.fromData(png, mimeType: 'image/png', name: 'futbol-card-arena.png')],
            fileNameOverrides: const ['futbol-card-arena.png'],
          );
    try {
      await SharePlus.instance.share(params);
    } catch (_) {
      // Resimli paylaşım desteklenmiyorsa (bazı tarayıcılar) yalnız metin
      if (png != null) await SharePlus.instance.share(ShareParams(text: metin));
    }
  }

  /// Widget'ı ekranın dışına koyup bir kez çizer, PNG olarak alır
  static Future<Uint8List?> _render(OverlayState overlay, Widget child) async {
    final key = GlobalKey();
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        left: -10000,
        top: 0,
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: RepaintBoundary(
              key: key,
              child: SizedBox(width: V21PullShareCard.width, height: V21PullShareCard.height, child: child),
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    try {
      // Kart görselleri önbellekte; birkaç kare bekleyip çiz
      for (var i = 0; i < 3; i++) {
        await WidgetsBinding.instance.endOfFrame;
      }
      await Future<void>.delayed(const Duration(milliseconds: 120));
      await WidgetsBinding.instance.endOfFrame;
      final boundary = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: V21PullShareCard.pixelRatio);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data?.buffer.asUint8List();
    } catch (_) {
      return null;
    } finally {
      entry.remove();
    }
  }
}

/// Paylaşılan resim (360×450 mantıksal, 3 katı çözünürlükte 1080×1350)
class V21PullShareCard extends StatelessWidget {
  static const double width = 360;
  static const double height = 450;
  static const double pixelRatio = 3;

  final InventoryCard card;
  final String? inviteCode;

  const V21PullShareCard({super.key, required this.card, this.inviteCode});

  @override
  Widget build(BuildContext context) {
    final r = V21Rarity.of(card.tier);
    final rare = card.tier.rank >= CardTier.diamond.rank;
    final adres = PullShare.link(inviteCode).replaceFirst(RegExp('^https?://'), '');
    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: rare
                ? const [Color(0xFF8A3FD8), Color(0xFF3A1680), Color(0xFF16082F)]
                : const [Color(0xFF4A2BA8), Color(0xFF26135F), Color(0xFF120830)],
          ),
        ),
        child: Stack(
          children: [
            const Positioned.fill(child: V21Sparkles(color: Color(0xFFFFF4D6))),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
              child: Column(
                children: [
                  const V21Logo(scale: 0.42),
                  const SizedBox(height: 10),
                  Text('PAKETTEN ÇIKTI!'.tr, style: V21Type.title(16, color: const Color(0xFFFFE6A0))),
                  V21HeroTitle('${r.name}!', size: 40),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Center(
                      child: V21RarityGlow(
                        color: r.frameLight,
                        enabled: rare,
                        radius: 16 * 170 / V21PlayerCard.baseWidth,
                        child: V21PlayerCard(
                          name: card.fullName,
                          artKey: card.slug,
                          position: card.position,
                          tier: card.tier,
                          power: card.power,
                          width: 170,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xCC120830),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFFC21F), width: 1.5),
                    ),
                    child: Column(
                      children: [
                        Text(
                          inviteCode == null ? 'Sen de oyna, kartlarını topla!'.tr : 'Davet kodum: {code} · ikimize de elmas'.trArgs({'code': inviteCode!}),
                          textAlign: TextAlign.center,
                          style: V21Type.label(12, weight: FontWeight.w900, color: const Color(0xFFFFE6A0)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          adres,
                          textAlign: TextAlign.center,
                          style: V21Type.label(13, weight: FontWeight.w900),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Özet ekranındaki PAYLAŞ düğmesi (resim hazırlanırken bekleme gösterir)
class V21PullShareButton extends StatefulWidget {
  final InventoryCard card;
  final double scale;
  const V21PullShareButton({super.key, required this.card, this.scale = 1});

  @override
  State<V21PullShareButton> createState() => _V21PullShareButtonState();
}

class _V21PullShareButtonState extends State<V21PullShareButton> {
  bool _busy = false;

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await PullShare.share(context, widget.card);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => V21GameButton(
    key: const Key('paket-paylas'),
    label: _busy ? 'HAZIRLANIYOR…'.tr : 'KARTINI PAYLAŞ'.tr,
    tone: V21ButtonTone.green,
    size: V21ButtonSize.medium,
    scale: widget.scale,
    onPressed: _busy ? null : _share,
  );
}
