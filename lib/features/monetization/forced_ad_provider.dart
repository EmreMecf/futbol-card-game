import 'forced_ad_provider_stub.dart' if (dart.library.io) 'rewarded_ad_provider_admob.dart' as impl;

/// Zorunlu (geçiş) reklam sağlayıcısı
abstract class ForcedAdProvider {
  /// Bu platformda ve derlemede geçiş reklamı var mı
  bool get supported;
  Future<bool> load({required bool personalized});

  /// İzin ŞU AN hâlâ geçerli mi? Form açmaz; gösterimden hemen önce sorulur.
  Future<bool> canShowAds();

  /// Gösterir, kapanınca döner. false: açılamadı.
  Future<bool> show();

  static ForcedAdProvider create() => impl.createForcedAdProvider();
}

class NoForcedAdProvider implements ForcedAdProvider {
  const NoForcedAdProvider();
  @override
  bool get supported => false;
  @override
  Future<bool> load({required bool personalized}) async => false;
  @override
  Future<bool> canShowAds() async => false;
  @override
  Future<bool> show() async => false;
}
