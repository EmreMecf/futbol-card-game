import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/utils/result.dart';
import '../../../features/monetization/forced_ads.dart';
import '../../../features/monetization/monetization_api.dart';
import '../../../features/monetization/rewarded_ad_provider.dart';
import '../../ui_v21.dart';

/// Rıza metninin sürümü. Metin TASLAKTIR: hukukçu onayı olmadan yayına
/// alınmaz (docs/monetization/PRIVACY_AND_CONSENT.md). Metin değişirse
/// sürüm artırılır.
const kPrivacyTextVersion = 'taslak-1';

/// AYARLAR > GİZLİLİK (Görev 1).
///
///   * Kişiselleştirilmiş reklam: varsayılan KAPALI; açık rıza sunucuda
///     geçmişiyle saklanır, istediği an geri alınır.
///   * "Reklam gizlilik seçenekleri": yalnız Google UMP gerektiriyorsa
///     (AEA/UK) görünür ve UMP formunu açar.
///
/// Sunucuya ulaşılamazsa bölüm hiç çizilmez (çalışmayan anahtar gösterilmez).
class V21PrivacySection extends StatefulWidget {
  final double scale;
  final RewardedAdProvider? provider;
  const V21PrivacySection({super.key, this.scale = 1, this.provider});

  @override
  State<V21PrivacySection> createState() => _V21PrivacySectionState();
}

class _V21PrivacySectionState extends State<V21PrivacySection> {
  MonetizationApi? _api;
  late final RewardedAdProvider _saglayici = widget.provider ?? RewardedAdProvider.create();
  bool? _kisisel;
  bool _analitik = false;
  bool _umpGerekli = false;
  bool _mesgul = false;
  String? _hata;

  @override
  void initState() {
    super.initState();
    _api = getIt.isRegistered<MonetizationApi>() ? getIt<MonetizationApi>() : null;
    _yukle();
  }

  @override
  void dispose() {
    if (widget.provider == null) _saglayici.dispose();
    super.dispose();
  }

  Future<void> _yukle() async {
    final api = _api;
    if (api == null) return;
    final t = (await Result.guard(api.privacy)).dataOrNull;
    final ump = (await Result.guard(_saglayici.privacyOptionsRequired)).dataOrNull ?? false;
    if (!mounted) return;
    setState(() {
      _kisisel = t == null ? null : t['personalized_ads'] == true;
      _analitik = t?['analytics'] == true;
      _umpGerekli = ump;
    });
  }

  /// Eski izinle hazırlanmış geçiş reklamı gösterilmesin
  void _hazirReklamiUnut() {
    if (getIt.isRegistered<ForcedAds>()) getIt<ForcedAds>().reset();
  }

  Future<void> _degistir(String amac, bool deger) async {
    final api = _api;
    if (api == null || _mesgul) return;
    setState(() {
      _mesgul = true;
      _hata = null;
    });
    final r = (await Result.guard(() => api.setPrivacy(amac, deger, kPrivacyTextVersion))).dataOrNull;
    if (r != null) _hazirReklamiUnut();
    if (!mounted) return;
    setState(() {
      _mesgul = false;
      if (r == null) {
        _hata = 'Tercih kaydedilemedi, tekrar dene.'.tr;
      } else {
        _kisisel = r['personalized_ads'] == true;
        _analitik = r['analytics'] == true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_kisisel == null && !_umpGerekli) return const SizedBox.shrink();
    final k = widget.scale;
    final kisisel = _kisisel;
    return Column(
      key: const Key('gizlilik-bolumu'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: 14 * k),
        V21SectionTitle('GİZLİLİK'.tr, scale: k),
        V21GamePanel(
          scale: k,
          radius: 16,
          padding: EdgeInsets.all(14 * k),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (kisisel != null)
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Kişiselleştirilmiş reklam'.tr, style: V21Type.title(18 * k)),
                          Text(
                            'Kapalıyken reklamlar ilgi alanına göre seçilmez. İstediğin an değiştirebilirsin.'.tr,
                            style: V21Type.label(11 * k, weight: FontWeight.w600, color: V21Colors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    V21Toggle(
                      value: kisisel,
                      onChanged: _mesgul ? null : (d) => _degistir('personalized_ads', d),
                      semanticsLabel: 'Kişiselleştirilmiş reklam'.tr,
                      scale: k,
                    ),
                  ],
                ),
              // 075: kullanım analitiği (varsayılan KAPALI)
              if (kisisel != null) ...[
                SizedBox(height: 12 * k),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Kullanım analitiği'.tr, style: V21Type.title(18 * k)),
                          Text(
                            'Kapalıyken reklam kullanım olayları sana bağlanmadan sayılır. Satın alma ve ödül kayıtları bundan etkilenmez.'.tr,
                            style: V21Type.label(11 * k, weight: FontWeight.w600, color: V21Colors.textMuted),
                          ),
                        ],
                      ),
                    ),
                    V21Toggle(
                      key: const Key('analitik-rizasi'),
                      value: _analitik,
                      onChanged: _mesgul ? null : (d) => _degistir('analytics', d),
                      semanticsLabel: 'Kullanım analitiği'.tr,
                      scale: k,
                    ),
                  ],
                ),
              ],
              if (_umpGerekli) ...[
                SizedBox(height: 10 * k),
                V21GameButton(
                  key: const Key('ump-gizlilik'),
                  label: 'REKLAM GİZLİLİK SEÇENEKLERİ'.tr,
                  tone: V21ButtonTone.blue,
                  size: V21ButtonSize.small,
                  scale: k,
                  onPressed: () async {
                    await Result.guard(_saglayici.showPrivacyOptions);
                    _hazirReklamiUnut();
                    await _yukle();
                  },
                ),
              ],
              if (_hata != null)
                Padding(
                  padding: EdgeInsets.only(top: 8 * k),
                  child: Text(
                    _hata!,
                    style: V21Type.label(12 * k, weight: FontWeight.w800, color: V21Colors.danger),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}