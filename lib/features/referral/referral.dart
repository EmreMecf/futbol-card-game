import 'package:material_ui/material_ui.dart' show ChangeNotifier, Listenable;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/app_language.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/result.dart';

/// 091 — ARKADAŞINI DAVET ET
///
/// Kurallar sunucuda (091_referrals.sql). Bu dosya:
///   * [ReferralApi]      : `GET /api/referrals`, `POST /api/referrals/apply`
///   * [ReferralLinks]    : paylaşılan bağlantı ve uygulamayı açan adres
///   * [PendingReferral]  : bağlantıdan gelen kod, oturum açılana kadar cihazda bekler
///   * [ReferralController]: davet ekranının durumu
class ReferralApi {
  final ApiClient api;
  ReferralApi(this.api);

  Future<ReferralStatus> status() async => ReferralStatus.fromJson(await api.get('/referrals'));

  Future<ReferralStatus> apply(String code) async =>
      ReferralStatus.fromJson(await api.post('/referrals/apply', govde: {'code': code}));
}

class ReferralInvitee {
  final String username;
  final bool qualified;
  const ReferralInvitee(this.username, this.qualified);
}

class ReferralStatus {
  final String code;
  final int inviteeGems;
  final int inviterGems;
  final int inviterCap;
  final int matchesNeeded;
  final int entryDays;
  final int invited;
  final int qualified;
  final int rewarded;
  final List<ReferralInvitee> recent;
  final String? invitedBy;

  /// Beni davet eden varsa ve ödül henüz verilmediyse: bitirdiğim gerçek maç sayısı
  final int? myProgress;
  final bool canEnterCode;

  const ReferralStatus({
    required this.code,
    this.inviteeGems = 50,
    this.inviterGems = 50,
    this.inviterCap = 20,
    this.matchesNeeded = 3,
    this.entryDays = 7,
    this.invited = 0,
    this.qualified = 0,
    this.rewarded = 0,
    this.recent = const [],
    this.invitedBy,
    this.myProgress,
    this.canEnterCode = false,
  });

  factory ReferralStatus.fromJson(Map<String, dynamic> j) {
    final k = (j['rules'] as Map?)?.cast<String, dynamic>() ?? const {};
    int sayi(Object? v, int varsayilan) => (v as num?)?.toInt() ?? varsayilan;
    return ReferralStatus(
      code: j['code']?.toString() ?? '',
      inviteeGems: sayi(k['invitee_gems'], 50),
      inviterGems: sayi(k['inviter_gems'], 50),
      inviterCap: sayi(k['inviter_cap'], 20),
      matchesNeeded: sayi(k['matches_needed'], 3),
      entryDays: sayi(k['entry_days'], 7),
      invited: sayi(j['invited'], 0),
      qualified: sayi(j['qualified'], 0),
      rewarded: sayi(j['rewarded'], 0),
      recent: [
        for (final x in j['recent'] as List? ?? const [])
          if (x is Map) ReferralInvitee(x['username']?.toString() ?? '', x['qualified'] == true),
      ],
      invitedBy: j['invited_by']?.toString(),
      myProgress: (j['my_progress'] as num?)?.toInt(),
      canEnterCode: j['can_enter_code'] == true,
    );
  }
}

String referralError(String? code) => switch (code) {
  'referral_already_used' => 'Zaten bir davet kodu kullandın.'.tr,
  'referral_too_late' => 'Davet kodu yalnız hesap açıldıktan sonraki 7 gün içinde girilebilir.'.tr,
  'referral_code_not_found' => 'Davet kodu bulunamadı. Harfleri kontrol et.'.tr,
  'referral_self' => 'Kendi davet kodunu giremezsin.'.tr,
  _ => 'Davet kodu girilemedi, tekrar dene.'.tr,
};

class ReferralLinks {
  const ReferralLinks._();

  static final RegExp _kod = RegExp(r'^[A-HJKMNP-Z2-9]{8}$');

  /// Paylaşılan bağlantı: tarayıcıda davet sayfası açılır (site/davet.html)
  static String shareUrl(String code) => '${AppConfig.siteUrl}/d/$code';

  /// Davet sayfasındaki "Oyunda aç" düğmesinin adresi: `futbolcard://kod/KOD`
  /// (`futbolcard:///kod/KOD` de kabul). Geçersizse null.
  static String? codeFromUri(Uri uri) {
    if (uri.scheme.toLowerCase() != 'futbolcard') return null;
    final parts = [
      if (uri.host.isNotEmpty) uri.host,
      ...uri.pathSegments.where((s) => s.isNotEmpty),
    ];
    if (parts.length != 2 || parts[0].toLowerCase() != 'kod') return null;
    return normalize(parts[1]);
  }

  /// Kullanıcının yazdığı kodu sadeleştirir (boşluk, tire, küçük harf). Geçersizse null.
  static String? normalize(String raw) {
    final kod = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    return _kod.hasMatch(kod) ? kod : null;
  }
}

/// Bağlantıdan gelen kod. Oyuncu henüz giriş yapmadıysa (uygulamayı yeni
/// kurduysa) cihazda bekler; oturum açılınca bir kez otomatik girilir.
class PendingReferral {
  static const _anahtar = 'referral_pending_code';

  final Future<ReferralStatus> Function(String code) _apply;
  final bool Function() _isSignedIn;
  bool _calisiyor = false;

  PendingReferral(this._apply, {required bool Function() isSignedIn, Listenable? sessionChanges})
    : _isSignedIn = isSignedIn { // ignore: prefer_initializing_formals
    sessionChanges?.addListener(() => tryApply().ignore());
  }

  Future<void> save(String code) async {
    final depo = await SharedPreferences.getInstance();
    await depo.setString(_anahtar, code);
    await tryApply();
  }

  Future<String?> peek() async => (await SharedPreferences.getInstance()).getString(_anahtar);

  /// Bekleyen kod varsa ve oturum açıksa gönderir. Sunucu kesin bir cevap
  /// verirse (kabul ya da kural hatası) kod silinir; ağ hatasında bekler.
  Future<void> tryApply() async {
    if (_calisiyor || !_isSignedIn()) return;
    _calisiyor = true;
    try {
      final depo = await SharedPreferences.getInstance();
      final kod = depo.getString(_anahtar);
      if (kod == null) return;
      final r = await Result.guard(() => _apply(kod));
      final hata = r.errorOrNull?.technicalDetail;
      if (r.isSuccess || (hata != null && hata.startsWith('referral_'))) {
        await depo.remove(_anahtar);
      }
    } finally {
      _calisiyor = false;
    }
  }
}

/// Davet ekranının durumu
class ReferralController extends ChangeNotifier {
  final ReferralApi _api;
  ReferralController(this._api);

  ReferralStatus? _durum;
  ReferralStatus? get status => _durum;

  bool _yukleniyor = false;
  bool get loading => _yukleniyor;

  bool _gonderiliyor = false;
  bool get submitting => _gonderiliyor;

  String? _hata;
  String? get error => _hata;

  String? _bilgi;
  String? get info => _bilgi;

  bool _kapandi = false;
  void _bildir() {
    if (!_kapandi) notifyListeners();
  }

  Future<void> load() async {
    _yukleniyor = true;
    _hata = null;
    _bildir();
    final r = await Result.guard(_api.status);
    _yukleniyor = false;
    if (r.dataOrNull != null) {
      _durum = r.dataOrNull;
    } else {
      _hata = r.errorOrNull?.message;
    }
    _bildir();
  }

  Future<bool> apply(String raw) async {
    final kod = ReferralLinks.normalize(raw);
    if (kod == null) {
      _hata = referralError('referral_code_not_found');
      _bilgi = null;
      _bildir();
      return false;
    }
    _gonderiliyor = true;
    _hata = null;
    _bilgi = null;
    _bildir();
    final r = await Result.guard(() => _api.apply(kod));
    _gonderiliyor = false;
    final d = r.dataOrNull;
    if (d == null) {
      _hata = referralError(r.errorOrNull?.technicalDetail);
      _bildir();
      return false;
    }
    _durum = d;
    _bilgi = 'Kod kabul edildi! {n} maç oynayınca ikiniz de {g} elmas kazanacaksınız.'.trArgs({
      'n': d.matchesNeeded,
      'g': d.inviteeGems,
    });
    _bildir();
    return true;
  }

  @override
  void dispose() {
    _kapandi = true;
    super.dispose();
  }
}
