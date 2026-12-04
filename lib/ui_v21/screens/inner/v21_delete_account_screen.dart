import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/router/app_routes.dart';
import '../../../features/account/account_deletion.dart';
import '../../../features/auth/data/social/google_web_button.dart';
import '../../../features/auth/domain/repositories/social_auth_repository.dart';
import '../../../features/auth/presentation/viewmodel/auth_view_model.dart';
import '../../ui_v21.dart';

/// HESABI SİL
///
///   ‹ HESABI SİL
///   ne silinir / ne saklanır / bakiye uyarısı
///   [x] Geri alınamayacağını anladım
///   Şifre  → HESABIMI KALICI OLARAK SİL      (e-posta hesabı)
///   GOOGLE / APPLE İLE DOĞRULA VE SİL        (bağlı hesap)
///
/// Silme geri alınamaz: kimlik yeniden doğrulanır ve son bir onay istenir.
class V21DeleteAccountScreen extends StatefulWidget {
  const V21DeleteAccountScreen({super.key});

  @override
  State<V21DeleteAccountScreen> createState() => _V21DeleteAccountScreenState();
}

class _V21DeleteAccountScreenState extends State<V21DeleteAccountScreen> {
  late final SocialAuthRepository? _social = getIt.isRegistered<SocialAuthRepository>()
      ? getIt<SocialAuthRepository>()
      : null;
  late final AccountDeletionController _c = AccountDeletionController(getIt<AccountApi>(), social: _social)..load();
  final _sifre = TextEditingController();
  StreamSubscription<SocialCredential>? _web;

  @override
  void initState() {
    super.initState();
    final s = _social;
    // Web'de Google kendi düğmesini çizer; kimlik akıştan gelir
    if (s != null && s.usesWebGoogleButton) {
      s.prepareGoogle().ignore();
      _web = s.webGoogleCredentials.listen((k) async {
        if (!mounted || !_c.canSubmit || !await _sonOnay()) return;
        if (await _c.deleteWithCredential(k)) await _cik();
      });
    }
  }

  @override
  void dispose() {
    _web?.cancel();
    _sifre.dispose();
    _c.dispose();
    super.dispose();
  }

  Future<bool> _sonOnay() async =>
      await V21GameDialog.show<bool>(
        context,
        subtitle: 'GERİ ALINAMAZ'.tr,
        title: 'HESAP SİLİNSİN Mİ?'.tr,
        message: 'Kartların, bakiyen ve ilerlemen bir daha geri getirilemez.'.tr,
        actions: [
          V21DialogAction('SİL'.tr, tone: V21ButtonTone.red, result: true),
          V21DialogAction('VAZGEÇ'.tr, tone: V21ButtonTone.blue, result: false),
        ],
      ) ??
      false;

  Future<void> _cik() async {
    if (!mounted) return;
    try {
      await context.read<AuthViewModel>().signOut();
    } on ProviderNotFoundException {
      return;
    }
    if (mounted) context.go(AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c,
    builder: (context, _) => V21InnerPage(
      title: 'HESABI SİL'.tr,
      route: AppRoutes.deleteAccount,
      fallbackRoute: AppRoutes.settings,
      state: _c.info == null ? (_c.loading ? V21PageState.loading : V21PageState.error) : V21PageState.ready,
      errorMessage: _c.error,
      onRetry: _c.load,
      children: (context, k) => _icerik(context, _c.info!, k),
    ),
  );

  List<Widget> _icerik(BuildContext context, AccountInfo b, double k) {
    final metin = V21Type.label(13 * k, weight: FontWeight.w700, color: V21Colors.textMuted, height: 1.45);
    Widget kutu(String baslik, String govde) => Padding(
      padding: EdgeInsets.only(bottom: 10 * k),
      child: V21GamePanel(
        scale: k,
        radius: 16,
        padding: EdgeInsets.all(14 * k),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(baslik, style: V21Type.title(18 * k, shadows: V21Type.inkShadow(k * 0.7))),
            SizedBox(height: 4 * k),
            Text(govde, style: metin),
          ],
        ),
      ),
    );
    final engel = b.activeMatch
        ? accountDeletionError('account_active_match')
        : (b.isAdmin ? accountDeletionError('account_admin') : null);
    return [
      kutu(
        'SİLİNECEKLER'.tr,
        // dart format off
        'E-posta, kullanıcı adı, şifre, bağlı Google/Apple hesapları, oturumlar, arkadaşlıklar ve davetler. Kartlarına ve ilerlemene bir daha erişemezsin.'.tr,
        // dart format on
      ),
      kutu(
        'SAKLANACAKLAR'.tr,
        // dart format off
        'Satın alma ve iade kayıtları, ekonomi kayıtları ve maç geçmişi yasal ve güvenlik nedenleriyle adsız olarak saklanır.'.tr,
        // dart format on
      ),
      if (b.paidGems > 0 || b.purchases > 0)
        Padding(
          padding: EdgeInsets.only(bottom: 10 * k),
          child: Text(
            'Satın aldığın {n} elmas ve satın alımların hesapla birlikte kullanılamaz hâle gelir.'.trArgs({
              'n': b.paidGems,
            }),
            key: const Key('ucretli-uyari'),
            textAlign: TextAlign.center,
            style: V21Type.label(13 * k, weight: FontWeight.w800, color: V21Colors.goldTop),
          ),
        ),
      if (engel != null)
        Text(
          engel,
          key: const Key('silme-engeli'),
          textAlign: TextAlign.center,
          style: V21Type.label(14 * k, weight: FontWeight.w800, color: V21Colors.danger),
        )
      else ...[
        CheckboxListTile(
          key: const Key('silme-onayi'),
          value: _c.confirmed,
          onChanged: (v) => _c.setConfirmed(v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text('Geri alınamayacağını anladım'.tr, style: V21Type.label(13 * k, weight: FontWeight.w800)),
        ),
        TextField(
          key: const Key('silme-sifre'),
          controller: _sifre,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: 'Şifre'.tr,
            labelStyle: const TextStyle(color: V21Colors.textMuted),
          ),
        ),
        SizedBox(height: 10 * k),
        V21GameButton(
          key: const Key('hesabi-sil'),
          label: 'HESABIMI KALICI OLARAK SİL'.tr,
          tone: V21ButtonTone.red,
          size: V21ButtonSize.large,
          scale: k,
          status: _c.deleting
              ? V21ButtonStatus.loading
              : (_c.canSubmit ? V21ButtonStatus.normal : V21ButtonStatus.disabled),
          onPressed: () async {
            if (!await _sonOnay()) return;
            if (await _c.deleteWithPassword(_sifre.text)) await _cik();
          },
        ),
        for (final p in _c.usableProviders) ...[
          SizedBox(height: 10 * k),
          if (p == SocialProvider.google && (_social?.usesWebGoogleButton ?? false))
            Center(child: buildGoogleWebButton())
          else
            V21GameButton(
              key: Key('sil-${p.name}'),
              label: p == SocialProvider.google ? 'GOOGLE İLE DOĞRULA VE SİL'.tr : 'APPLE İLE DOĞRULA VE SİL'.tr,
              tone: V21ButtonTone.purple,
              size: V21ButtonSize.small,
              scale: k,
              status: _c.canSubmit ? V21ButtonStatus.normal : V21ButtonStatus.disabled,
              onPressed: () async {
                if (!await _sonOnay()) return;
                if (await _c.deleteWithProvider(p)) await _cik();
              },
            ),
        ],
      ],
      if (_c.error != null) ...[
        SizedBox(height: 10 * k),
        Text(
          _c.error!,
          key: const Key('silme-hatasi'),
          textAlign: TextAlign.center,
          style: V21Type.label(13 * k, weight: FontWeight.w800, color: V21Colors.danger),
        ),
      ],
    ];
  }
}
