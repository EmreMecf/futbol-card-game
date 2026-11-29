/// Silinen hesapların henüz süresi dolmamış erişim jetonları.
///
/// Erişim jetonu veritabanına bakılmadan doğrulanır; hesap silinince
/// yenileme jetonları veritabanından silinir, elde kalan erişim jetonu ise
/// [ttl] boyunca burada reddedilir. Liste BELLEKTEDİR: tek sunucu örneği
/// varsayılır (yeniden başlatmada unutulur; jeton ömrü [ttl]'den kısadır).
class RevokedAccounts {
  RevokedAccounts({this.ttl = const Duration(minutes: 30), DateTime Function()? now}) : _now = now ?? DateTime.now;

  final Duration ttl;
  final DateTime Function() _now;
  final _bitis = <String, DateTime>{};

  void revoke(String userId) {
    final simdi = _now();
    _bitis.removeWhere((_, t) => !t.isAfter(simdi));
    _bitis[userId.toLowerCase()] = simdi.add(ttl);
  }

  bool isRevoked(String userId) {
    final t = _bitis[userId.toLowerCase()];
    return t != null && t.isAfter(_now());
  }
}
