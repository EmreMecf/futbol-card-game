import '../../core/l10n/app_language.dart';
import '../../core/network/api_client.dart';
import '../../core/utils/time_left.dart';

/// 104 — KULÜPLER. Üyeliği, hedefi, katkıyı ve ödülü sunucu belirler; her
/// çağrı güncel durumu döner.
class ClubApi {
  final ApiClient api;
  ClubApi(this.api);

  Future<ClubState> state() async => ClubState.fromJson(await api.get('/clubs'));
  Future<ClubState> create(String first, String second) => _post('', {'first': first, 'second': second});
  Future<ClubState> invite(String userId) => _post('/invite', {'user_id': userId});
  Future<ClubState> respond(String inviteId, {required bool accept}) =>
      _post('/respond', {'invite_id': inviteId, 'accept': accept});
  Future<ClubState> remove(String userId) => _post('/manage', {'user_id': userId, 'action': 'remove'});
  Future<ClubState> transfer(String userId) => _post('/manage', {'user_id': userId, 'action': 'transfer'});
  Future<ClubState> leave() => _post('/leave');
  Future<ClubState> cheer(String kind) => _post('/cheer', {'kind': kind});
  Future<ClubState> claim() => _post('/claim');

  Future<ClubState> _post(String yol, [Map<String, dynamic>? govde]) async =>
      ClubState.fromJson(await api.post('/clubs$yol', govde: govde));
}

/// Hazır kulüp adı kelimeleri (sunucudaki liste ile aynı kodlar)
abstract final class ClubNames {
  static Map<String, String> get first => {
    'red': 'Kızıl'.tr,
    'blue': 'Mavi'.tr,
    'golden': 'Altın'.tr,
    'iron': 'Demir'.tr,
    'steel': 'Çelik'.tr,
    'swift': 'Hızlı'.tr,
    'brave': 'Cesur'.tr,
    'northern': 'Kuzeyli'.tr,
    'silver': 'Gümüş'.tr,
    'green': 'Yeşil'.tr,
    'unbeaten': 'Yenilmez'.tr,
    'young': 'Genç'.tr,
  };
  static Map<String, String> get second => {
    'hawks': 'Şahinler'.tr,
    'wolves': 'Kurtlar'.tr,
    'tigers': 'Kaplanlar'.tr,
    'panthers': 'Panterler'.tr,
    'foxes': 'Tilkiler'.tr,
    'bears': 'Ayılar'.tr,
    'dragons': 'Ejderler'.tr,
    'ravens': 'Kuzgunlar'.tr,
    'knights': 'Şövalyeler'.tr,
    'captains': 'Kaptanlar'.tr,
    'rockets': 'Roketler'.tr,
    'strikers': 'Golcüler'.tr,
  };

  /// Bilinmeyen kod (daha yeni sunucu) olduğu gibi yazılır
  static String of(String a, String b) => '${first[a] ?? a} ${second[b] ?? b}';
}

/// Hazır tebrikler
abstract final class ClubCheers {
  static Map<String, String> get all => {
    'well_done': 'Tebrikler!'.tr,
    'great_match': 'Harika maçtı!'.tr,
    'thanks': 'Teşekkürler!'.tr,
    'keep_going': 'Aynen devam!'.tr,
    'we_did_it': 'Birlikte başardık!'.tr,
    'welcome': 'Aramıza hoş geldin!'.tr,
  };
}

class ClubMember {
  final String id;
  final String username;
  final bool me;
  final bool captain;

  /// Bu hafta sayılan maçı
  final int matches;
  const ClubMember({required this.id, required this.username, this.me = false, this.captain = false, this.matches = 0});
  factory ClubMember.fromJson(Map<String, dynamic> j) => ClubMember(
    id: j['id'] as String,
    username: j['username'] as String,
    me: j['me'] == true,
    captain: j['captain'] == true,
    matches: (j['matches'] as num).toInt(),
  );
}

class ClubFriend {
  final String id;
  final String username;
  final bool invited;
  const ClubFriend(this.id, this.username, this.invited);
}

class ClubCheer {
  final String username;
  final String kind;
  final DateTime at;
  const ClubCheer(this.username, this.kind, this.at);
}

class ClubInvite {
  final String id;
  final String name;
  final String from;
  final int size;
  const ClubInvite({required this.id, required this.name, required this.from, required this.size});
}

class ClubInfo {
  final String name;

  /// Oyuncu kaptan mı?
  final bool captain;
  final DateTime endsAt;
  final int done;
  final int target;
  final bool reached;

  /// Oyuncunun bu haftaki katkısı
  final int mine;

  /// Bu haftanın ödülünü aldı (başka kulüpten de olabilir)
  final bool claimed;
  final List<ClubMember> members;
  final List<ClubFriend> friends;
  final List<ClubCheer> cheers;
  final int cheersLeft;
  const ClubInfo({
    required this.name,
    required this.captain,
    required this.endsAt,
    required this.done,
    required this.target,
    required this.reached,
    required this.mine,
    required this.claimed,
    required this.members,
    required this.friends,
    required this.cheers,
    required this.cheersLeft,
  });
  factory ClubInfo.fromJson(Map<String, dynamic> j) => ClubInfo(
    name: _name(j['name']),
    captain: j['captain'] == true,
    endsAt: DateTime.parse(j['ends_at'] as String),
    done: (j['done'] as num).toInt(),
    target: (j['target'] as num).toInt(),
    reached: j['reached'] == true,
    mine: (j['mine'] as num).toInt(),
    claimed: j['claimed'] == true,
    members: [for (final m in _list(j['members'])) ClubMember.fromJson(m)],
    friends: [for (final f in _list(j['friends'])) ClubFriend(f['id'] as String, f['username'] as String, f['invited'] == true)],
    cheers: [
      for (final c in _list(j['cheers'])) ClubCheer(c['username'] as String, c['kind'] as String, DateTime.parse(c['at'] as String)),
    ],
    cheersLeft: (j['cheers_left'] as num).toInt(),
  );
}

class ClubState {
  /// Özellik açık ve oyuncunun ilk maçı bitmiş
  final bool open;
  final DateTime? serverTime;
  final int maxMembers;
  final int matchesPerMember;

  /// Ödül için oyuncunun en az katkısı
  final int minMine;
  final int coins;

  /// Alınmamış haftalık ödül sayısı (bu ve önceki hafta)
  final int rewards;
  final List<ClubInvite> invites;
  final ClubInfo? club;

  /// Ödül alındıysa yeni bakiye
  final int? coinsAfter;
  final int coinsAdded;

  final ServerClock? clock;

  const ClubState({
    this.clock,
    this.open = false,
    this.serverTime,
    this.maxMembers = 20,
    this.matchesPerMember = 5,
    this.minMine = 3,
    this.coins = 200,
    this.rewards = 0,
    this.invites = const [],
    this.club,
    this.coinsAfter,
    this.coinsAdded = 0,
  });

  factory ClubState.fromJson(Map<String, dynamic> j) {
    if (j['open'] != true) return const ClubState();
    final k = j['rules'] as Map<String, dynamic>;
    return ClubState(
      clock: ServerClock(DateTime.parse(j['server_time'] as String)),
      open: true,
      serverTime: DateTime.parse(j['server_time'] as String),
      maxMembers: (k['max_members'] as num).toInt(),
      matchesPerMember: (k['matches_per_member'] as num).toInt(),
      minMine: (k['min_mine'] as num).toInt(),
      coins: (k['coins'] as num).toInt(),
      rewards: (j['rewards'] as List).length,
      invites: [
        for (final i in _list(j['invites']))
          ClubInvite(id: i['id'] as String, name: _name(i['name']), from: i['from'] as String, size: (i['size'] as num).toInt()),
      ],
      club: j['club'] == null ? null : ClubInfo.fromJson(j['club'] as Map<String, dynamic>),
      coinsAfter: (j['coins_after'] as num?)?.toInt(),
      coinsAdded: (j['coins_added'] as num?)?.toInt() ?? 0,
    );
  }

  /// Haftanın bitişine kalan süre, sunucu saatiyle
  Duration? get periodLeft => club == null ? null : clock?.until(club!.endsAt);
  String get timeLeft => timeLeftText(periodLeft ?? Duration.zero);
}

List<Map<String, dynamic>> _list(Object? ham) => (ham as List? ?? const []).cast<Map<String, dynamic>>();
String _name(Object? ham) => ClubNames.of((ham as List)[0] as String, ham[1] as String);
