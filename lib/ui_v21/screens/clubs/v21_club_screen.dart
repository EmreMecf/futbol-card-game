import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/auth/session_manager.dart';
import '../../../core/di/injection.dart';
import '../../../core/l10n/app_language.dart';
import '../../../core/network/api_client.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/period_ticker.dart';
import '../../../core/utils/result.dart';
import '../../../features/clubs/club_api.dart';
import '../../../features/social/social_api.dart';
import '../../ui_v21.dart';

/// 104 — KULÜP: davetler, kurma, haftalık ortak hedef, üyeler ve tebrikler.
class V21ClubScreen extends StatefulWidget {
  /// Yalnız testler
  @visibleForTesting
  final ClubApi? debugApi;
  const V21ClubScreen({super.key, this.debugApi});

  @override
  State<V21ClubScreen> createState() => _V21ClubScreenState();
}

class _V21ClubScreenState extends State<V21ClubScreen> with PeriodTicker {
  late final ClubApi _api = widget.debugApi ?? ClubApi(getIt<ApiClient>());
  ClubState? _s;
  String? _error;

  /// Süren işlem; başka işlem başlatılamaz
  bool _busy = false;
  String _first = 'blue';
  String _second = 'hawks';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  Duration? get periodLeft => _s?.periodLeft;

  @override
  Future<void> refreshPeriod() async {
    if (!_busy) await _load();
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    final r = await Result.guard(_api.state);
    if (!mounted) return;
    setState(() {
      // Bağlantı koparsa eldeki durum ekranda kalır
      _s = r.dataOrNull ?? _s;
      _error = r.errorOrNull?.message;
    });
  }

  Future<void> _run(Future<ClubState> Function() islem, {String Function(ClubState)? done}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final r = await Result.guard(islem);
    final yeni = r.dataOrNull;
    if (yeni?.coinsAfter case final altin? when getIt.isRegistered<SessionManager>()) {
      final oturum = getIt<SessionManager>();
      if (oturum.user case final u?) await oturum.updateUser(u.copyWith(coins: altin));
    }
    // Ret: davet bitmiş, üye ayrılmış ya da kulüp dolmuş olabilir; güncel durum gösterilir
    if (yeni == null) await _load();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _s = yeni ?? _s;
    });
    // Sayfa uzun: sonuç, basılan düğme nerede olursa olsun görünür
    final mesaj = yeni == null ? r.errorOrNull?.message : done?.call(yeni);
    if (mesaj != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(mesaj)));
    }
  }

  Future<void> _confirm(String title, String message, String label, Future<ClubState> Function() islem) async {
    final ok = await V21GameDialog.show<bool>(
      context,
      subtitle: 'KULÜP'.tr,
      title: title,
      message: message,
      actions: [
        V21DialogAction(label, tone: V21ButtonTone.red, result: true),
        V21DialogAction('VAZGEÇ'.tr, tone: V21ButtonTone.blue, result: false),
      ],
    );
    if (ok == true && mounted) await _run(islem);
  }

  TextStyle _text(double k, {Color color = Colors.white, double size = 13}) =>
      V21Type.label(size * k, weight: FontWeight.w700, color: color, height: 1.4);

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return V21InnerPage(
      title: 'KULÜP'.tr,
      route: AppRoutes.club,
      fallbackRoute: AppRoutes.social,
      state: s == null
          ? (_error == null ? V21PageState.loading : V21PageState.error)
          : s.open
          ? V21PageState.ready
          : V21PageState.disabled,
      errorMessage: _error,
      onRetry: _load,
      onRefresh: _load,
      disabledTitle: 'KULÜPLER KAPALI'.tr,
      disabledMessage: 'Kulüpler ilk maçından sonra açılır.'.tr,
      children: (context, k) => [
        if (s!.rewards > 0) ...[
          V21GameButton(
            key: const Key('kulup-odul'),
            label: '{n} ALTIN ÖDÜLÜNÜ AL'.trArgs({'n': s.coins * s.rewards}),
            tone: V21ButtonTone.gold,
            scale: k,
            status: _busy ? V21ButtonStatus.loading : V21ButtonStatus.normal,
            onPressed: () => _run(_api.claim, done: (y) => '{n} altın hesabına eklendi.'.trArgs({'n': y.coinsAdded})),
          ),
          SizedBox(height: 14 * k),
        ],
        if (s.club case final c?) ..._club(s, c, k) else ..._noClub(s, k),
        SizedBox(height: 14 * k),
        Text(
          'Dereceli ve antrenman maçları sayılır. Teslim olduğun ve üç turdan kısa süren maçlar sayılmaz. Hafta pazartesi başlar.'.tr,
          textAlign: TextAlign.center,
          style: _text(k, color: V21Colors.textMuted, size: 12),
        ),
        SizedBox(height: 4 * k),
        Text(
          'Ödül oyuncu başına haftada bir kez verilir. Kulüp değiştirmek yeni ödül açmaz.'.tr,
          textAlign: TextAlign.center,
          style: _text(k, color: V21Colors.textMuted, size: 12),
        ),
        SizedBox(height: 16 * k),
      ],
    );
  }

  /// Ad solda, düğmeler sağda; dar ekranda ad iki satıra iner
  Widget _row(double k, {required String title, String? detail, IconData? icon, required List<Widget> trailing}) => Container(
    margin: EdgeInsets.only(bottom: 6 * k),
    padding: EdgeInsets.symmetric(horizontal: 10 * k, vertical: 6 * k),
    constraints: BoxConstraints(minHeight: 46 * k),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14 * k),
      border: Border.all(color: V21Colors.ink, width: 2 * k),
      color: const Color(0xFF2E1675),
    ),
    child: Row(
      children: [
        if (icon != null) ...[Icon(icon, size: 20 * k, color: V21Colors.goldTop), SizedBox(width: 6 * k)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _text(k, size: 14)),
              if (detail != null) Text(detail, style: _text(k, size: 12, color: V21Colors.textMuted)),
            ],
          ),
        ),
        for (final t in trailing) ...[SizedBox(width: 6 * k), t],
      ],
    ),
  );

  Widget _small(String label, String semantics, V21ButtonTone tone, double k, VoidCallback onPressed, {Key? key}) => SizedBox(
    width: 84 * k,
    child: V21GameButton(
      key: key,
      label: label,
      semanticsLabel: semantics,
      tone: tone,
      size: V21ButtonSize.medium,
      scale: k,
      status: _busy ? V21ButtonStatus.disabled : V21ButtonStatus.normal,
      onPressed: onPressed,
    ),
  );

  List<Widget> _noClub(ClubState s, double k) => [
    if (s.invites.isNotEmpty) ...[
      V21SectionTitle('KULÜP DAVETLERİ'.tr, trailing: '${s.invites.length}', scale: k),
      for (final d in s.invites)
        _row(
          k,
          title: d.name,
          detail: '{from} davet etti · {n} üye'.trArgs({'from': d.from, 'n': d.size}),
          trailing: [
            _small('KABUL'.tr, '{ad}: daveti kabul et'.trArgs({'ad': d.name}), V21ButtonTone.green, k, () => _run(() => _api.respond(d.id, accept: true)), key: Key('kabul-${d.id}')),
            _small('REDDET'.tr, '{ad}: daveti reddet'.trArgs({'ad': d.name}), V21ButtonTone.red, k, () => _run(() => _api.respond(d.id, accept: false)), key: Key('ret-${d.id}')),
          ],
        ),
      SizedBox(height: 10 * k),
    ],
    V21SectionTitle('KULÜP KUR'.tr, scale: k),
    Text(
      'Arkadaşlarınla kulüp kur. Haftalık hedefe ulaşınca en az {m} maçı sayılan her üye {n} altın alır.'.trArgs({'m': s.minMine, 'n': s.coins}),
      textAlign: TextAlign.center,
      style: _text(k),
    ),
    SizedBox(height: 10 * k),
    Semantics(
      liveRegion: true,
      child: Text(
        ClubNames.of(_first, _second),
        key: const Key('kulup-ad'),
        textAlign: TextAlign.center,
        style: V21Type.title(22 * k, color: V21Colors.goldTop),
      ),
    ),
    SizedBox(height: 8 * k),
    _words(ClubNames.first, _first, (v) => _first = v, k),
    SizedBox(height: 10 * k),
    _words(ClubNames.second, _second, (v) => _second = v, k),
    SizedBox(height: 12 * k),
    V21GameButton(
      key: const Key('kulup-kur'),
      label: 'BU ADLA KUR'.tr,
      tone: V21ButtonTone.green,
      scale: k,
      status: _busy ? V21ButtonStatus.loading : V21ButtonStatus.normal,
      onPressed: () => _run(() => _api.create(_first, _second)),
    ),
  ];

  Widget _words(Map<String, String> words, String selected, ValueChanged<String> onPick, double k) => Wrap(
    spacing: 6 * k,
    runSpacing: 6 * k,
    alignment: WrapAlignment.center,
    children: [
      for (final e in words.entries)
        V21FilterPill(
          key: Key('ad-${e.key}'),
          label: e.value,
          selected: e.key == selected,
          width: 96,
          height: 44,
          scale: k,
          onTap: () => setState(() => onPick(e.key)),
        ),
    ],
  );

  List<Widget> _club(ClubState s, ClubInfo c, double k) => [
    Text(c.name, textAlign: TextAlign.center, style: V21Type.title(24 * k, color: V21Colors.goldTop)),
    SizedBox(height: 10 * k),
    V21SectionTitle('HAFTALIK HEDEF'.tr, trailing: '${c.done}/${c.target}', scale: k),
    V21ProgressBar(
      value: (c.done / c.target).clamp(0, 1).toDouble(),
      height: 14 * k,
      trackColor: const Color(0xFF201046),
      fillColors: const [Color(0xFFFFE27A), Color(0xFFE0A030)],
      semanticsLabel: 'Haftalık hedef: {total} maçın {done} tanesi oynandı'.trArgs({'total': c.target, 'done': c.done}),
    ),
    SizedBox(height: 6 * k),
    Text(
      c.reached ? 'Hedefe ulaştınız!'.tr : 'Haftanın bitmesine {k} var'.trArgs({'k': s.timeLeft}),
      textAlign: TextAlign.center,
      style: _text(k, size: 14, color: c.reached ? V21Colors.successText : Colors.white),
    ),
    SizedBox(height: 4 * k),
    Text(
      c.claimed
          ? 'Bu haftanın ödülünü aldın.'.tr
          : c.mine >= s.minMine
          ? (c.reached ? 'Ödülün hazır.'.tr : 'Payın tamam ({m} maç). Hedef dolunca {n} altın alırsın.'.trArgs({'m': c.mine, 'n': s.coins}))
          : 'Ödül için {k} maçın daha sayılmalı.'.trArgs({'k': s.minMine - c.mine}),
      key: const Key('kulup-pay'),
      textAlign: TextAlign.center,
      style: _text(k),
    ),
    SizedBox(height: 4 * k),
    Text(
      'Hedef bu hafta kulüpte olan kişi başına {m} maçtır (en az 3 kişilik). Üye çıkarmak hedefi düşürmez.'.trArgs({'m': s.matchesPerMember}),
      textAlign: TextAlign.center,
      style: _text(k, color: V21Colors.textMuted, size: 12),
    ),
    SizedBox(height: 14 * k),
    V21SectionTitle('ÜYELER'.tr, trailing: '${c.members.length}/${s.maxMembers}', scale: k),
    for (final m in c.members)
      _row(
        k,
        icon: m.captain ? Icons.stars_rounded : null,
        title: m.me ? '{ad} (sen)'.trArgs({'ad': m.username}) : m.username,
        detail: m.captain
            ? 'Kaptan · bu hafta {n} maç'.trArgs({'n': m.matches})
            : 'Bu hafta {n} maç'.trArgs({'n': m.matches}),
        trailing: [
          if (c.captain && !m.me) ...[
            V21IconPill(
              key: Key('devret-${m.id}'),
              icon: Icons.stars_rounded,
              iconColor: V21Colors.goldTop,
              semanticsLabel: '{ad}: kaptan yap'.trArgs({'ad': m.username}),
              height: 44,
              scale: k,
              onTap: () => _confirm(
                '{p} KAPTAN OLSUN MU?'.trArgs({'p': V21Format.upper(m.username)}),
                'Kaptanlık ona geçer. Üye çıkarma ve devretme hakkı sende kalmaz.'.tr,
                'DEVRET'.tr,
                () => _api.transfer(m.id),
              ),
            ),
            V21IconPill(
              key: Key('cikar-${m.id}'),
              icon: Icons.person_remove_rounded,
              semanticsLabel: '{ad}: kulüpten çıkar'.trArgs({'ad': m.username}),
              height: 44,
              scale: k,
              onTap: () => _confirm(
                '{p} ÇIKARILSIN MI?'.trArgs({'p': V21Format.upper(m.username)}),
                'Kulüpten çıkar. Oynadığı maçlar hedefte kalır, hedef düşmez ve hak ettiği ödülü alabilir.'.tr,
                'ÇIKAR'.tr,
                () => _api.remove(m.id),
              ),
            ),
          ],
        ],
      ),
    SizedBox(height: 10 * k),
    V21SectionTitle('ARKADAŞ DAVET ET'.tr, scale: k),
    if (c.members.length >= s.maxMembers)
      Text('Kulüp dolu.'.tr, textAlign: TextAlign.center, style: _text(k))
    else if (c.friends.isEmpty)
      Text('Davet edebileceğin, kulübü olmayan arkadaşın yok.'.tr, textAlign: TextAlign.center, style: _text(k, color: V21Colors.textMuted))
    else
      for (final f in c.friends)
        _row(
          k,
          title: f.username,
          detail: f.invited ? 'Yanıt bekleniyor'.tr : null,
          trailing: [
            if (!f.invited)
              _small('DAVET ET'.tr, '{ad}: kulübe davet et'.trArgs({'ad': f.username}), V21ButtonTone.green, k, () => _run(() => _api.invite(f.id)), key: Key('davet-${f.id}')),
          ],
        ),
    SizedBox(height: 10 * k),
    V21SectionTitle('TEBRİKLER'.tr, scale: k),
    Wrap(
      spacing: 6 * k,
      runSpacing: 6 * k,
      alignment: WrapAlignment.center,
      children: [
        for (final e in ClubCheers.all.entries)
          SizedBox(
            width: 150 * k,
            child: V21GameButton(
              key: Key('tebrik-${e.key}'),
              label: e.value,
              tone: V21ButtonTone.purple,
              size: V21ButtonSize.medium,
              scale: k,
              status: _busy || c.cheersLeft == 0 ? V21ButtonStatus.disabled : V21ButtonStatus.normal,
              onPressed: () => _run(() => _api.cheer(e.key)),
            ),
          ),
      ],
    ),
    SizedBox(height: 6 * k),
    Text(
      c.cheersLeft == 0 ? 'Bugünkü tebrik hakkın bitti.'.tr : 'Bugün {n} tebrik daha gönderebilirsin.'.trArgs({'n': c.cheersLeft}),
      textAlign: TextAlign.center,
      style: _text(k, color: V21Colors.textMuted, size: 12),
    ),
    SizedBox(height: 6 * k),
    for (final t in c.cheers)
      if (ClubCheers.all[t.kind] case final metin?)
        Padding(
          padding: EdgeInsets.only(bottom: 4 * k),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '${t.username}: ', style: _text(k, color: V21Colors.goldTop)),
                TextSpan(text: metin),
                TextSpan(text: '  ${lastSeenText(false, t.at, now: s.serverTime)}', style: _text(k, color: V21Colors.textMuted, size: 11)),
              ],
            ),
            style: _text(k),
          ),
        ),
    SizedBox(height: 14 * k),
    V21GameButton(
      key: const Key('kulup-ayril'),
      label: 'KULÜPTEN AYRIL'.tr,
      tone: V21ButtonTone.red,
      size: V21ButtonSize.medium,
      scale: k,
      status: _busy ? V21ButtonStatus.disabled : V21ButtonStatus.normal,
      onPressed: () => _confirm(
        'KULÜPTEN AYRIL'.tr,
        c.members.length == 1
            ? 'Son üye sensin. Ayrılırsan kulüp kapanır.'.tr
            : c.captain
            ? 'Kaptanlık en eski üyeye geçer. Oynadığın maçlar bu kulüpte kalır.'.tr
            : 'Oynadığın maçlar bu kulüpte kalır, yeni kulübe taşınmaz.'.tr,
        'AYRIL'.tr,
        _api.leave,
      ),
    ),
  ];
}
