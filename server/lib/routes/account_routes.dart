import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../auth/password_service.dart';
import '../auth/social_token_verifier.dart';
import '../utils/api_response.dart';
import '../utils/row_mappers.dart';
import '../utils/rule_errors.dart';

/// Sorgunun tek satırı (yoksa null)
typedef RowQuery = Future<Map<String, dynamic>?> Function(String sql, {Map<String, dynamic>? params});

/// Sorgunun ilk hücresi
typedef ValueQuery = Future<Object?> Function(String sql, {Map<String, dynamic>? params});

/// 072 — HESAP SİLME.
///
///   GET  `/api/me/account`          silme öncesi bilgi
///   POST `/api/me/account/delete`   `{confirm: "DELETE", password}` ya da
///                                   `{confirm: "DELETE", provider, id_token, nonce}`
///   POST `/api/auth/delete-account` oturumsuz (web sayfası): `{email, password, confirm}`
///
/// Silme geri alınamaz; bu yüzden açık oturum yetmez, kimlik yeniden
/// doğrulanır: şifre ya da hesaba BAĞLI Google/Apple hesabıyla yeni giriş.
/// Kurallar ve saklanan kayıtlar `072_account_deletion.sql` içinde.
///
/// Hata kodları: confirmation_required, reauth_failed, account_active_match,
/// account_admin, account_not_found
class AccountDeletion {
  AccountDeletion({required this.row, required this.value, required this.social, required this.onDeleted});

  final RowQuery row;
  final ValueQuery value;
  final SocialTokenVerifier social;

  /// Oturumları kapatır (erişim jetonu listesi, açık soketler)
  final void Function(String userId) onDeleted;

  static const confirmWord = 'DELETE';

  void _onay(Map<String, dynamic> govde) {
    if (govde['confirm'] != confirmWord) {
      throw const ApiException('Silme onayi eksik.', status: 400, code: 'confirmation_required');
    }
  }

  static const _red = ApiException('Kimlik dogrulanamadi.', status: 403, code: 'reauth_failed');

  Future<Response> _sil(String userId) => withRuleCodes(() async {
        final sonuc = RowMappers.asMap(await value('select delete_account(@u::uuid)', params: {'u': userId}));
        onDeleted(userId);
        return jsonOk(sonuc);
      });

  Future<Response> info(String userId) async =>
      jsonOk(RowMappers.asMap(await value('select account_deletion_info(@u::uuid)', params: {'u': userId})));

  Future<Response> deleteSignedIn(String userId, Map<String, dynamic> govde) async {
    _onay(govde);
    final sifre = govde['password'];
    final saglayici = govde['provider'];
    if (sifre is String && sifre.isNotEmpty) {
      final k = await row('select password_hash from users where id = @u::uuid', params: {'u': userId});
      if (k == null || !PasswordService.verify(sifre, k['password_hash'] as String)) throw _red;
    } else if (saglayici is String) {
      final p = SocialProvider.fromName(saglayici);
      final jeton = govde['id_token'];
      if (p == null || jeton is! String) throw _red;
      final nonce = govde['nonce'];
      final kimlik = await social.verify(p, jeton, rawNonce: nonce is String ? nonce : null);
      final bagli = await row(
        'select 1 as var from user_identities where user_id = @u::uuid and provider = @p and provider_subject = @s',
        params: {'u': userId, 'p': p.name, 's': kimlik.subject},
      );
      if (bagli == null) throw _red;
    } else {
      throw _red;
    }
    return _sil(userId);
  }

  /// Web sayfası: yalnız e-posta + şifreli hesaplar
  Future<Response> deleteWithPassword(Map<String, dynamic> govde) async {
    _onay(govde);
    final eposta = govde['email'];
    final sifre = govde['password'];
    if (eposta is! String || sifre is! String || eposta.isEmpty || sifre.isEmpty) throw _red;
    final k = await row('select id, password_hash from users where email = @e',
        params: {'e': eposta.trim().toLowerCase()});
    // Girişle aynı süre: hesap yoksa da özet doğrulanır
    final dogru = PasswordService.verify(sifre, k == null ? PasswordService.dummyHash : k['password_hash'] as String);
    if (k == null || !dogru) throw _red;
    return _sil(k['id'].toString());
  }

  Router routes() {
    final r = Router();
    r.get('/', (Request request) => info(requireUserId(request)));
    r.post('/delete', (Request request) async {
      final id = requireUserId(request);
      return deleteSignedIn(id, await readJsonBody(request));
    });
    return r;
  }
}
