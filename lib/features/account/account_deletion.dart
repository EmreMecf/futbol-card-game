import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../../core/l10n/app_language.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/result.dart';
import '../auth/domain/repositories/social_auth_repository.dart';

/// `GET /api/me/account`, `POST /api/me/account/delete`
class AccountApi {
  final ApiClient api;
  AccountApi(this.api);

  Future<Map<String, dynamic>> info() => api.get('/me/account');

  Future<Map<String, dynamic>> delete(Map<String, dynamic> proof) =>
      api.post('/me/account/delete', govde: {'confirm': 'DELETE', ...proof});
}

/// Silme öncesi bilgi
class AccountInfo {
  final bool activeMatch;
  final bool isAdmin;
  final Set<SocialProvider> providers;
  final int paidGems;
  final int purchases;
  const AccountInfo({
    this.activeMatch = false,
    this.isAdmin = false,
    this.providers = const {},
    this.paidGems = 0,
    this.purchases = 0,
  });

  factory AccountInfo.fromJson(Map<String, dynamic> j) => AccountInfo(
    activeMatch: j['active_match'] == true,
    isAdmin: j['is_admin'] == true,
    providers: {
      for (final p in j['providers'] as List? ?? const [])
        for (final s in SocialProvider.values)
          if (s.name == p) s,
    },
    paidGems: (j['paid_gems'] as num?)?.toInt() ?? 0,
    purchases: (j['purchases'] as num?)?.toInt() ?? 0,
  );
}

String accountDeletionError(String? code) => switch (code) {
  'reauth_failed' => 'Kimlik doğrulanamadı. Şifreni ya da hesabını kontrol et.'.tr,
  'account_active_match' => 'Süren bir maçın var. Önce maçı bitir ya da teslim ol.'.tr,
  'account_admin' => 'Yönetici hesabı silinemez. Önce yetkinin kaldırılması gerekir.'.tr,
  _ => 'Hesap silinemedi, tekrar dene.'.tr,
};

/// HESAP SİLME ekranının durumu. Kimlik doğrulaması sunucuda; istemci
/// yalnız şifreyi ya da Google/Apple'ın verdiği kimliği iletir.
class AccountDeletionController extends ChangeNotifier {
  final AccountApi _api;
  final SocialAuthRepository? _social;
  AccountDeletionController(this._api, {SocialAuthRepository? social})
    : _social = social; // ignore: prefer_initializing_formals

  AccountInfo? _bilgi;
  AccountInfo? get info => _bilgi;

  bool _yukleniyor = false;
  bool get loading => _yukleniyor;

  bool _siliniyor = false;
  bool get deleting => _siliniyor;

  bool _onay = false;
  bool get confirmed => _onay;

  bool _silindi = false;
  bool get deleted => _silindi;

  String? _hata;
  String? get error => _hata;

  bool _kapandi = false;
  void _bildir() {
    if (!_kapandi) notifyListeners();
  }

  bool get canSubmit => _onay && !_siliniyor && !_silindi && _bilgi != null && !_bilgi!.activeMatch && !_bilgi!.isAdmin;

  /// Bu cihazda yeniden doğrulama yapılabilecek bağlı hesaplar
  Set<SocialProvider> get usableProviders {
    final s = _social;
    if (s == null) return const {};
    return {
      for (final p in _bilgi?.providers ?? const <SocialProvider>{})
        if (p == SocialProvider.google ? s.googleAvailable : s.appleAvailable) p,
    };
  }

  void setConfirmed(bool v) {
    _onay = v;
    _bildir();
  }

  Future<void> load() async {
    _yukleniyor = true;
    _hata = null;
    _bildir();
    final r = await Result.guard(_api.info);
    _yukleniyor = false;
    final j = r.dataOrNull;
    if (j != null) {
      _bilgi = AccountInfo.fromJson(j);
    } else {
      _hata = r.errorOrNull?.message;
    }
    _bildir();
  }

  Future<bool> deleteWithPassword(String password) async {
    if (!canSubmit) return false;
    if (password.isEmpty) {
      _hata = 'Şifreni yaz.'.tr;
      _bildir();
      return false;
    }
    return _gonder({'password': password});
  }

  Future<bool> deleteWithProvider(SocialProvider provider) async {
    final s = _social;
    if (s == null || !canSubmit) return false;
    _siliniyor = true;
    _hata = null;
    _bildir();
    final r = await s.obtainCredential(provider);
    _siliniyor = false;
    final kimlik = r.dataOrNull;
    if (kimlik == null) {
      // Vazgeçildi ya da sağlayıcı hatası: hiçbir şey silinmez
      _hata = r.errorOrNull?.message;
      _bildir();
      return false;
    }
    return deleteWithCredential(kimlik);
  }

  Future<bool> deleteWithCredential(SocialCredential c) async {
    if (!canSubmit) return false;
    return _gonder({'provider': c.provider.name, 'id_token': c.idToken, 'nonce': ?c.nonce});
  }

  Future<bool> _gonder(Map<String, dynamic> kanit) async {
    _siliniyor = true;
    _hata = null;
    _bildir();
    final r = await Result.guard(() => _api.delete(kanit));
    _siliniyor = false;
    final e = r.errorOrNull;
    if (e != null) {
      _hata = accountDeletionError(e.technicalDetail);
      _bildir();
      return false;
    }
    _silindi = true;
    _bildir();
    return true;
  }

  @override
  void dispose() {
    _kapandi = true;
    super.dispose();
  }
}
