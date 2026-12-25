#!/usr/bin/env bash
# =====================================================================
# ES ZAMANLI DUELLO (039, kural surumu 4) — YARIS (CONCURRENCY) TESTI
# =====================================================================
# Ayni maci AYNI ANDA ilerletmeye calisan birden fazla oturum (birden
# fazla sunucu ornegi / zamanlayici, ya da iki kez basilan "oyna" dugmesi)
# bir turu IKI KEZ cozmemeli, bir oyuncuya bir turda iki kart oynatmamali
# ve odulu iki kez vermemeli.
#
# Gecici bir veritabani kurar, sonunda SILER; mevcut veritabanina dokunmaz.
#
#   PGHOST=127.0.0.1 PGUSER=futbol PGPASSWORD=... bash scripts/esz-zamanli-yaris-testi.sh
#
#   1. Mevki suresi gecmis: 8 oturum ayni anda advance -> tek mevki secimi
#   2. Secim suresi gecmis: 8 oturum ayni anda advance -> tek tur sonucu
#   3. Ayni oyuncu ayni turda 2 farkli karti AYNI ANDA oynar -> yalniz biri
#   4. Iki oyuncu ayni anda oynar -> tur bir kez cozulur
#   5. Mac 4 paralel "sunucu" zamanlayicisiyla sonuna kadar oynanir ->
#      her turda tam 2 hamle, tek sonuc, oyuncu basina tek mac sandigi
# =====================================================================
set -euo pipefail
PSQL="${PSQL:-psql}"
export PGHOST="${PGHOST:-127.0.0.1}" PGUSER="${PGUSER:-futbol}"
export PGOPTIONS="${PGOPTIONS:--c client_min_messages=warning}"
KOK="$(cd "$(dirname "$0")/.." && pwd)"
DB="futbol_yaris_$$"
sql() { "$PSQL" -d "$DB" -v ON_ERROR_STOP=1 -q -tA -c "$1"; }
trap '"$PSQL" -d postgres -q -c "drop database if exists $DB" >/dev/null 2>&1 || true' EXIT
"$PSQL" -d postgres -q -c "create database $DB" >/dev/null
for m in $(cd "$KOK" && git ls-files 'database/migrations/*.sql' | sort); do
  "$PSQL" -d "$DB" -v ON_ERROR_STOP=1 -q -1 -f "$KOK/$m" >/dev/null
done
sql "insert into users (email, password_hash, username) values ('y1@test.local','x','yaris_1'),('y2@test.local','x','yaris_2');
     select grant_starter_pack(id) from users where username like 'yaris_%';" >/dev/null
sql "insert into economy_config_versions (kind, version, payload, note)
     select 'feature_flags', max(version) + 1,
            (select payload from economy_config_versions where kind = 'feature_flags' order by version desc limit 1)
              || '{\"economy_v2_enabled\": true, \"ranked_rewards_v2\": true, \"duel_v4\": true}'::jsonb, 'yaris testi'
     from economy_config_versions where kind = 'feature_flags';" >/dev/null

HATA=0
kontrol() { if [ "$2" = "$3" ]; then echo "GECTI  $1"; else echo "KALDI  $1 -> beklenen $3, gelen $2"; HATA=1; fi; }
A=$(sql "select id from users where username = 'yaris_1'")
B=$(sql "select id from users where username = 'yaris_2'")
M=$(sql "select _create_match('$A', (select id from decks where owner_id = '$A' and is_active), '{}',
                              '$B', (select id from decks where owner_id = '$B' and is_active), '{}')")
kontrol "mac surum 4, mevki asamasinda" "$(sql "select rules_version || ':' || phase from matches where id = '$M'")" "4:position"

# N oturumu ayni anda calistirir (her biri ayri psql sureci = ayri baglanti)
paralel() {
  local n=$1 q=$2 i
  for i in $(seq "$n"); do "$PSQL" -d "$DB" -q -tA -c "$q" >/dev/null 2>&1 & done
  wait
}
suresi_gecti() { sql "update matches set turn_deadline = now() - interval '1 second' where id = '$M'" >/dev/null; }

# ---- 1) Mevki: 8 zamanlayici ayni anda ----
suresi_gecti
paralel 8 "select advance_simultaneous_match('$M')"
kontrol "8 paralel zamanlayici: tek mevki secimi, asama pick" "$(sql "select phase || ':' || round_number from matches where id = '$M'")" "pick:1"
kontrol "mevki secimi sayaca sayilmadi" "$(sql "select sum(auto_streak) from match_players where match_id = '$M'")" "0"

# ---- 2) Secim: 8 zamanlayici ayni anda ----
suresi_gecti
paralel 8 "select advance_simultaneous_match('$M')"
kontrol "8 paralel zamanlayici: tur 1 tek kez cozuldu" "$(sql "select count(*) from match_rounds where match_id = '$M'")" "1"
kontrol "tur 1'de tam 2 hamle" "$(sql "select count(*) from match_moves where match_id = '$M' and round_number = 1")" "2"
kontrol "otomatik kart sayaci her oyuncuda 1" "$(sql "select string_agg(auto_streak::text, ',' order by user_id) from match_players where match_id = '$M'")" "1,1"

# ---- 3) Ayni oyuncu ayni anda iki kart ----
L=$(sql "select lead_player_id from matches where id = '$M'")
POS=$(sql "select h.position from match_hands h where h.match_id = '$M' and h.user_id = '$L' and not h.is_played
           and exists (select 1 from match_hands o where o.match_id = '$M' and o.user_id <> '$L' and not o.is_played and o.position = h.position)
           group by h.position order by count(*) desc limit 1")
sql "select choose_position('$L', '$M', '$POS')" >/dev/null
D=$(sql "select case when player1_id = '$L' then player2_id else player1_id end from matches where id = '$M'")
TUR=$(sql "select round_number from matches where id = '$M'")
K1=$(sql "select user_card_id from match_hands where match_id = '$M' and user_id = '$D' and not is_played and position = '$POS' order by user_card_id limit 1")
K2=$(sql "select user_card_id from match_hands where match_id = '$M' and user_id = '$D' and not is_played and position = '$POS' order by user_card_id desc limit 1")
"$PSQL" -d "$DB" -q -tA -c "select play_card('$D', '$M', '$K1')" >/dev/null 2>&1 &
"$PSQL" -d "$DB" -q -tA -c "select play_card('$D', '$M', '$K2')" >/dev/null 2>&1 &
"$PSQL" -d "$DB" -q -tA -c "select play_card('$D', '$M', '$K1')" >/dev/null 2>&1 &
wait
kontrol "ayni oyuncu 3 paralel istek: turda tek hamle" "$(sql "select count(*) from match_moves where match_id = '$M' and round_number = $TUR and user_id = '$D'")" "1"
kontrol "elden yalniz 1 kart dustu" "$(sql "select count(*) from match_hands where match_id = '$M' and user_id = '$D' and played_round = $TUR")" "1"
kontrol "tur henuz cozulmedi (rakip oynamadi)" "$(sql "select count(*) from match_rounds where match_id = '$M' and round_number = $TUR")" "0"

# ---- 4) Diger oyuncu oynarken 4 zamanlayici da ayni anda calisir ----
KL=$(sql "select user_card_id from match_hands where match_id = '$M' and user_id = '$L' and not is_played and position = '$POS' limit 1")
"$PSQL" -d "$DB" -q -tA -c "select play_card('$L', '$M', '$KL')" >/dev/null 2>&1 &
sql "update matches set turn_deadline = now() - interval '1 second' where id = '$M' and round_number = $TUR and phase = 'pick'" >/dev/null 2>&1 || true
paralel 4 "select advance_simultaneous_match('$M')"
wait
kontrol "oyuncu + zamanlayicilar yarisinca tur $TUR tek kez cozuldu" "$(sql "select count(*) from match_rounds where match_id = '$M' and round_number = $TUR")" "1"
kontrol "tur $TUR'de tam 2 hamle" "$(sql "select count(*) from match_moves where match_id = '$M' and round_number = $TUR")" "2"

# ---- 5) Sonuna kadar: 4 paralel "sunucu" ----
for i in $(seq 40); do
  [ "$(sql "select status from matches where id = '$M'")" = "active" ] || break
  suresi_gecti
  paralel 4 "select advance_simultaneous_matches()"
done
DURUM=$(sql "select status from matches where id = '$M'")
kontrol "mac bitti" "$DURUM" "finished"
echo "       ($(sql "select count(*) from match_rounds where match_id = '$M'") tur; bitis: $(sql "select coalesce(winner_id::text, 'kazanan yok (iki taraf da sure asimi)') from matches where id = '$M'"))"
kontrol "her turda tam 2 hamle" "$(sql "select count(*) from (select round_number from match_moves where match_id = '$M' group by 1 having count(*) <> 2) x")" "0"
kontrol "her turun tek sonucu var (tur sayisi = hamle turu sayisi)" \
  "$(sql "select (select count(*) from match_rounds where match_id = '$M') = (select count(distinct round_number) from match_moves where match_id = '$M')")" "t"
kontrol "oyuncu basina tek mac sandigi" \
  "$(sql "select coalesce(max(n), 0) from (select count(*) n from user_chests where source_type = 'match' and source_id = '$M' group by user_id) x")" "1"
kontrol "zamanlayici hatasi kaydedilmedi" "$(sql "select count(*) from economy_errors where context = 'advance_simultaneous'")" "0"
kontrol "kart transferi yok" "$(sql "select count(*) from card_transfers where match_id = '$M'")" "0"

# ---- 6) Elmas defteri (057): ayni anahtarla AYNI ANDA iki islem ----
# Ilk oturum anahtari yazip kilidi 2 sn tutar; ikinci oturum o sirada
# baslar, kilidi bekler. Ikincisi hata vermeden ilk sonucu donmeli.
ONCE=$(sql "select gems from users where id = '$A'")
"$PSQL" -d "$DB" -q -tA -c "begin; select _gem_add('$A', 5, 'test', 'yaris', 'yaris:elmas'); select pg_sleep(2); commit;" >/dev/null 2>&1 &
sleep 0.5
IKINCI=$("$PSQL" -d "$DB" -v ON_ERROR_STOP=1 -q -tA -c "select _gem_add('$A', 5, 'test', 'yaris', 'yaris:elmas')" 2>&1 || echo HATA)
wait
kontrol "ayni anahtarla es zamanli ikinci elmas cagrisi hatasiz ilk sonucu doner" "$IKINCI" "$((ONCE + 5))"
kontrol "elmas yalniz bir kez eklendi" "$(sql "select gems from users where id = '$A'")" "$((ONCE + 5))"
kontrol "defterde tek satir" "$(sql "select count(*) from gem_ledger where idempotency_key = 'yaris:elmas'")" "1"

# ---- 7) Arkadas siniri (057): 99 arkadasli oyuncu iki istegi AYNI ANDA kabul eder ----
sql "insert into users (email, password_hash, username)
     select 'f' || g || '@test.local', 'x', 'yaris_f' || lpad(g::text, 3, '0') from generate_series(1, 101) g;
     insert into friendships (user_low, user_high, requested_by, status, accepted_at)
     select least('$A'::uuid, id), greatest('$A'::uuid, id), '$A', 'accepted', now()
     from users where username like 'yaris_f%' and username <= 'yaris_f099';
     insert into friendships (user_low, user_high, requested_by)
     select least('$A'::uuid, id), greatest('$A'::uuid, id), id
     from users where username in ('yaris_f100', 'yaris_f101');" >/dev/null
for u in yaris_f100 yaris_f101; do
  "$PSQL" -d "$DB" -q -tA -c "select friend_respond('$A', (select id from users where username = '$u'), true)" >/dev/null 2>&1 &
done
wait
kontrol "es zamanli iki kabulde sinir asilmadi (100)" \
  "$(sql "select count(*) from friendships where status = 'accepted' and '$A' in (user_low, user_high)")" "100"

# ---- 8) Kuyruk (099): rakip eslesmeyi kurarken iptal ve antrenman ----
# B maci kurar ve islemi 1.5 sn acik tutar; A o sirada istek gonderir.
# A hep O maca gitmeli ve tek maci olmali.
sql "insert into economy_config_versions (kind, version, payload, note)
     select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{\"training_mode\": true, \"weekend_cup_v1\": true}'::jsonb, 'yaris testi'
     from economy_config_versions where kind = 'feature_flags'" >/dev/null
deste() { echo "(select id from decks where owner_id = '$1' and is_active)"; }
for istek in "cancel_matchmaking('$A')" "start_training_match('$A', $(deste "$A"))" "find_match_or_bot('$A', $(deste "$A"))" \
  "weekend_cup_start('$A', '2027-01-09 12:00+03')"; do
  ad="${istek%%(*}"
  sql "select find_match('$A', $(deste "$A"))" >/dev/null
  "$PSQL" -d "$DB" -q -tA -c "begin; select find_match('$B', $(deste "$B")); select pg_sleep(1.5); commit;" >/dev/null 2>&1 &
  sleep 0.6
  YANIT=$(sql "select $istek ->> 'match_id'")
  wait
  kontrol "$ad: eslesmeyle ayni anda, tek suren mac ve dogru yonlendirme" \
    "$(sql "select count(*) || ':' || min(id::text) from matches where status = 'active' and '$A' in (player1_id, player2_id)")" "1:$YANIT"
  for m in $(sql "select id from matches where status = 'active' and '$A' in (player1_id, player2_id)"); do sql "select surrender_match('$A', '$m')" >/dev/null; done
  sql "delete from matchmaking_queue" >/dev/null
done

# ---- 9) Bronz Kupasi (100): iki cihazdan ayni anda "OYNA" ----
paralel 6 "select weekend_cup_start('$A', '2027-01-09 12:00+03')"
kontrol "6 paralel kupa istegi: tek mac, 22 kart" \
  "$(sql "select (select count(*) from matches where status = 'active' and '$A' in (player1_id, player2_id)) || ':' || (select count(*) from match_hands h join weekend_cup_matches c using (match_id))")" "1:22"

# ---- 9b) Gunun maci (106): iki cihazdan ayni anda "OYNA" ----
sql "select surrender_match('$A', id) from matches where status = 'active' and '$A' in (player1_id, player2_id);
     insert into economy_config_versions (kind, version, payload, note)
     select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{\"daily_match_v1\": true}'::jsonb, 'yaris testi'
     from economy_config_versions where kind = 'feature_flags'" >/dev/null
paralel 6 "select daily_match_start('$A')"
kontrol "6 paralel gunun maci istegi: tek mac, 22 kart" \
  "$(sql "select (select count(*) from matches where status = 'active' and '$A' in (player1_id, player2_id)) || ':' || (select count(*) from match_hands h join daily_match_plays p using (match_id))")" "1:22"

# ---- 10) Dostluk rovansi (102): ayni anda istek, kabul, ret ve baska eslesme ----
sql "select surrender_match('$A', (select id from matches where status = 'active' and '$A' in (player1_id, player2_id)));
     delete from matchmaking_queue;
     insert into users (email, password_hash, username) values ('y3@test.local','x','yaris_3'); select grant_starter_pack(id) from users where username = 'yaris_3';
     insert into economy_config_versions (kind, version, payload, note)
     select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{\"friend_rematch_v1\": true}'::jsonb, 'yaris testi'
     from economy_config_versions where kind = 'feature_flags'" >/dev/null
C=$(sql "select id from users where username = 'yaris_3'")
suren() { sql "select count(*) from matches where status = 'active' and ('$A' in (player1_id, player2_id) or '$B' in (player1_id, player2_id))"; }
teslim() { for m in $(sql "select id from matches where status = 'active' and mode in ('friendly', 'ranked')"); do sql "select surrender_match(player1_id, id) from matches where id = '$m'" >/dev/null; done; }
# Yeni odada bir dostluk maci oynanir ve biter; F = biten mac, iki taraf da sonuc ekraninda
dostluk() {
  teslim
  local k; k=$(sql "select friend_room_create('$A') ->> 'code'")
  sql "select friend_room_join('$B', '$k'); select friend_room_ready('$A', '$k', $(deste "$A")); select friend_room_ready('$B', '$k', $(deste "$B"))" >/dev/null
  F=$(sql "select match_id from friend_rooms where invite_code = '$k'")
  sql "select surrender_match('$B', '$F')" >/dev/null
  sql "select friend_rematch_state('$A', '$F')" >/dev/null; sql "select friend_rematch_state('$B', '$F')" >/dev/null
}
arka() { "$PSQL" -d "$DB" -q -tA -c "$1" >/dev/null 2>&1 & }

dostluk
for i in 1 2 3; do arka "select friend_rematch_request('$A', '$F')"; arka "select friend_rematch_request('$B', '$F')"; done; wait
kontrol "rovans: iki taraf ayni anda (3+3 istek): tek mac, tek oda" \
  "$(suren):$(sql "select status || ':' || (select match_id = next_match_id from friend_rooms r where r.id = room_id) from friend_rematches where match_id = '$F'")" "1:accepted:true"

dostluk
sql "select friend_rematch_request('$A', '$F')" >/dev/null
paralel 5 "select friend_rematch_request('$A', '$F')"
kontrol "rovans: ayni oyuncunun 5 paralel istegi mac kurmaz" "$(suren):$(sql "select status from friend_rematches where match_id = '$F'")" "0:pending"
for i in 1 2 3; do arka "select friend_rematch_request('$B', '$F')"; arka "select friend_rematch_close('$A', '$F')"; done; wait
kontrol "rovans: kabul ile vazgecme ayni anda: ya mac var ya kapali" \
  "$(sql "select (status = 'accepted')::int = $(suren) and status in ('accepted', 'closed') from friend_rematches where match_id = '$F'")" "t"

# A istek gonderip dereceli aramaya girdi; C onunla mac kurarken B kabul ediyor
dostluk
sql "select friend_rematch_request('$A', '$F'); select find_match('$A', $(deste "$A"))" >/dev/null
arka "begin; select find_match('$C', $(deste "$C")); select pg_sleep(1.5); commit;"
sleep 0.6
YANIT=$("$PSQL" -d "$DB" -q -tA -c "select friend_rematch_request('$B', '$F')" 2>&1 | grep -o 'rematch_opponent_busy' | head -1 || true); wait
kontrol "rovans: rakip o an baska maca girdi: ikinci mac kurulmaz" "$(suren):$YANIT" "1:rematch_opponent_busy"

# ---- 11) Kulupler (104): ayni anda kurma, katilma, doluluk, ayrilma ve odul ----
teslim
sql "insert into economy_config_versions (kind, version, payload, note)
     select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{\"clubs_v1\": true}'::jsonb, 'yaris testi'
     from economy_config_versions where kind = 'feature_flags';
     insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, finished_at)
     values ('$C', '$A', '$C', '$C', now(), 'finished', '$C', '$A', now());
     insert into friendships (user_low, user_high, requested_by, status)
     select least(x, y), greatest(x, y), x, 'accepted' from (values ('$A'::uuid, '$B'::uuid), ('$A', '$C'), ('$B', '$C')) t(x, y) on conflict do nothing" >/dev/null
uyelik() { sql "select count(*) from club_members where left_at is null and user_id = '$1'"; }
davet() { sql "select club_invite('$1', '$2')" >/dev/null; sql "select id from club_invites where from_id = '$1' and to_id = '$2' and status = 'pending'"; }
paralel 6 "select club_create('$A', 'red', 'wolves')"
kontrol "kulup: 6 paralel kurma: tek kulup, tek uyelik" "$(sql "select count(*) from clubs"):$(uyelik "$A")" "1:1"
sql "select club_create('$B', 'blue', 'foxes')" >/dev/null
D1=$(davet "$A" "$C"); D2=$(davet "$B" "$C")
for i in 1 2 3; do arka "select club_respond('$C', '$D1', true)"; arka "select club_respond('$C', '$D2', true)"; done; wait
kontrol "kulup: iki davet ayni anda kabul: tek uyelik" "$(uyelik "$C")" "1"
sql "select club_leave('$C'); select club_leave('$B')" >/dev/null
# Son bos yer icin iki kisi yarisir (sinir bu gecici veritabaninda 2)
sql "create or replace function _club_rules() returns jsonb language sql immutable as 'select ''{\"max_members\": 2, \"matches_per_member\": 5, \"min_players\": 3, \"min_mine\": 3, \"coins\": 200, \"invite_days\": 7, \"max_invites\": 20, \"cheers_per_day\": 5}''::jsonb'" >/dev/null
sql "update club_invites set status = 'cancelled'" >/dev/null
D1=$(davet "$A" "$C"); D2=$(davet "$A" "$B")
arka "select club_respond('$C', '$D1', true)"; arka "select club_respond('$B', '$D2', true)"; wait
KULUP=$(sql "select club_id from club_members where user_id = '$A' and left_at is null")
kontrol "kulup: son yere iki kisi: tam 2 uye" "$(sql "select count(*) from club_members where club_id = '$KULUP' and left_at is null")" "2"
DIGER=$(sql "select user_id from club_members where club_id = '$KULUP' and left_at is null and user_id <> '$A'")
paralel 6 "select club_cheer('$A', 'thanks')"; paralel 3 "select club_cheer('$A', 'thanks')"
kontrol "kulup: 9 paralel tebrik: gunluk sinir 5" "$(sql "select count(*) from club_cheers where user_id = '$A'")" "5"
# Odul: hedef 15; ayni anda 6 istek
sql "with m as (insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, finished_at)
       select '$A', '$DIGER', '$A', '$A', now(), 'finished', '$A', '$DIGER', now() from generate_series(1, 15) returning id)
     insert into club_contributions select id, '$A', '$KULUP', club_week(now()), now() from m" >/dev/null
ONCE=$(sql "select coins from users where id = '$A'")
paralel 6 "select club_claim('$A')"
kontrol "kulup: 6 paralel odul istegi: tek 200 altin" "$(( $(sql "select coins from users where id = '$A'") - ONCE )):$(sql "select count(*) from club_rewards")" "200:1"
# Kaptan devrederken devralan ayriliyor: kaptan her zaman uye
arka "select club_manage('$A', '$DIGER', 'transfer')"; arka "select club_leave('$DIGER')"; wait
kontrol "kulup: devir ile ayrilma ayni anda: kaptan uyedir" "$(sql "select exists (select 1 from club_members m where m.club_id = c.id and m.user_id = c.captain_id and m.left_at is null) from clubs c where id = '$KULUP'")" "t"
arka "select club_leave('$A')"; arka "select club_leave('$DIGER')"; wait
kontrol "kulup: herkes ayni anda ayrildi: kulup kapandi" "$(sql "select closed_at is not null and not exists (select 1 from club_members where club_id = '$KULUP' and left_at is null) from clubs where id = '$KULUP'")" "t"

# ---- 12) Haftalik taktik turnuvasi (105): sorular tek kez uretilir, ilk yanit gecerlidir ----
sql "insert into economy_config_versions (kind, version, payload, note)
     select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{\"tactic_tournament_v1\": true}'::jsonb, 'yaris testi'
     from economy_config_versions where kind = 'feature_flags'" >/dev/null
for i in 1 2 3; do arka "select tactic_tournament_start('$A')"; arka "select tactic_tournament_start('$B')"; done; wait
kontrol "turnuva: 6 paralel baslangic: tek on soru" "$(sql "select count(*) || ':' || count(distinct slot) from captain_questions where week is not null")" "10:10"
HAFTA=$(sql "select club_week(now())")
hamle() { sql "select card || ', ' || quote_literal(tactic) from captain_questions q cross join lateral _position_moves(q) where q.week = '$HAFTA' and q.slot = $1 order by result $2 limit 1"; }
IYI=$(hamle 1 desc); KOTU=$(hamle 1 asc)
kayit() { sql "select count(*) || ':' || min(card || tactic || correct || answered_at) from tactic_tournament_answers where user_id = '$A'"; }
for i in 1 2 3 4; do arka "select tactic_tournament_answer('$A', '$HAFTA', 1, $IYI)"; arka "select tactic_tournament_answer('$A', '$HAFTA', 1, $KOTU)"; done; wait
ILK=$(kayit)
kontrol "turnuva: iki cihaz ayni soruya farkli yanit: tek kayit" "${ILK%%:*}" "1"
for i in 1 2 3; do arka "select tactic_tournament_answer('$A', '$HAFTA', 1, $IYI)"; arka "select tactic_tournament_answer('$A', '$HAFTA', 1, $KOTU)"; done; wait
kontrol "turnuva: sonraki yanitlar ilk kaydi degistirmez" "$(kayit)" "$ILK"
kontrol "turnuva: baslama sayaci bir kez" "$(sql "select sum(n) from feature_counters where feature = 'tactic_tournament' and event = 'started'")" "1"

# ---- 13) Kart takasi ve paket (112) ----
G1=$(sql "insert into sbc_challenges (slug, name, requirements, rewards, is_active) values ('yaris-1', 'Y1', '[]', '[{\"type\":\"coins\",\"amount\":10}]', true) returning id")
G2=$(sql "insert into sbc_challenges (slug, name, requirements, rewards, is_active) values ('yaris-2', 'Y2', '[]', '[{\"type\":\"coins\",\"amount\":10}]', true) returning id")
DESTE=$(sql "select id from decks where owner_id = '$A' and is_active")
# Kadrodaki 11 futbolcunun yeni kopyalari: "{id,id,...}" (slot sirasiyla)
kopya() { sql "with y as (select row_number() over (order by dc.slot_index) n, uc.card_id from deck_cards dc join user_cards uc on uc.id = dc.user_card_id where dc.deck_id = '$DESTE'),
                    k as (select gen_random_uuid() id, * from y), e as (insert into user_cards (id, owner_id, card_id) select id, '$A', card_id from k)
               select array_agg(id order by n) from k"; }
takas_say() { sql "select count(*) from sbc_completions where user_id = '$A'"; }
kalan() { sql "select count(*) from user_cards where id = any ('$1')"; }
ALTIN() { sql "select coins from users where id = '$A'"; }

K=$(kopya); T0=$(takas_say); C0=$(ALTIN)
for i in 1 2 3 4 5 6; do arka "select sbc_submit_once('$A', '$G1', '$K', 'yaris-ayni-anahtar')"; done; wait
kontrol "takas: ayni anahtarla 6 istek tek tamamlama, tek odul" "$(( $(takas_say) - T0 )):$(( $(ALTIN) - C0 )):$(kalan "$K")" "1:10:0"

K=$(kopya); T0=$(takas_say); C0=$(ALTIN)
for i in 1 2 3; do arka "select sbc_submit_once('$A', '$G1', '$K', 'yaris-cihaz-$i')"; arka "select sbc_submit_once('$A', '$G2', '$K', 'yaris-gorev-$i')"; arka "select submit_sbc('$A', '$G2', '$K')"; done; wait
kontrol "takas: iki cihaz, iki gorev, ayni kartlar: tek tamamlama" "$(( $(takas_say) - T0 )):$(( $(ALTIN) - C0 )):$(kalan "$K")" "1:10:0"

# Kadro kaydi ile takas ayni kartlari ister: ya kadroda dururlar ya eritilirler
BOZUK=0
for i in 1 2 3 4 5; do
  K=$(kopya); T0=$(takas_say)
  arka "select deck_save_cards('$A', '$DESTE', '$K', true)"; arka "select sbc_submit_once('$A', '$G1', '$K', 'yaris-kadro-$i')"; wait
  SONUC="$(( $(takas_say) - T0 )):$(kalan "$K"):$(sql "select count(*) from deck_cards where deck_id = '$DESTE'")"
  [ "$SONUC" = "1:0:11" ] || [ "$SONUC" = "0:11:11" ] || { BOZUK=1; echo "       $SONUC"; }
done
kontrol "takas ve kadro kaydi yarisinca kadro 11 kalir, kart iki yerde olmaz" "$BOZUK" "0"

# Mac baslatma, kadro degistirme ve takas: elde eritilmis kart olmaz
sql "update matches set status = 'cancelled' where status = 'active'; update user_cards set locked_match_id = null" >/dev/null
BOZUK=0
for i in 1 2 3 4 5; do
  ESKI=$(sql "select array_agg(user_card_id order by slot_index) from deck_cards where deck_id = '$DESTE'"); K=$(kopya)
  arka "select _create_match('$A', '$DESTE', '{}', '$B', (select id from decks where owner_id = '$B' and is_active), '{}')"
  arka "select deck_save_cards('$A', '$DESTE', '$K', true)"
  arka "select sbc_submit_once('$A', '$G1', '$ESKI', 'yaris-mac-$i')"; arka "select pg_sleep(0.05); select sbc_submit_once('$A', '$G1', '$ESKI', 'yaris-mac2-$i')"; wait
  EKSIK=$(sql "select count(*) from matches m join match_hands h on h.match_id = m.id where m.status = 'active' and not exists (select 1 from user_cards u where u.id = h.user_card_id and u.locked_match_id = m.id)")
  EL=$(sql "select count(*) from matches m join match_hands h on h.match_id = m.id where m.status = 'active' and h.user_id = '$A'")
  [ "$EKSIK:$EL" = "0:11" ] || { BOZUK=1; echo "       kilitsiz/eritilmis: $EKSIK, el: $EL"; }
  sql "update matches set status = 'cancelled' where status = 'active'; update user_cards set locked_match_id = null" >/dev/null
done
kontrol "mac baslatma + kadro + takas yarisinda elde eritilmis kart yok" "$BOZUK" "0"

sql "update users set coins = 10000 where id = '$A'" >/dev/null
for i in 1 2 3 4 5 6; do arka "select open_pack_once('$A', 'standard', 'yaris-paket-ayni')"; done; wait
kontrol "paket: ayni anahtarla 6 istek bir kez oder" "$(ALTIN)" "9500"
for i in 1 2; do arka "select open_pack_once('$A', 'standard', 'yaris-paket-$i')"; done; wait
kontrol "paket: iki ayri satin alma iki kez oder" "$(ALTIN)" "8500"

# ---- 14) Eslestirme (113): coklu istek, iptal ve gec gelen arama ----
sql "update matches set status = 'cancelled' where status = 'active'; update user_cards set locked_match_id = null; delete from matchmaking_queue; update users set mmr = 1000 where id in ('$A','$B')" >/dev/null
ara() { arka "select matchmaking_search('$1', (select id from decks where owner_id = '$1' and is_active), '{}', '$2')"; }
aktif() { sql "select count(*) from matches where status = 'active' and '$1' in (player1_id, player2_id)"; }
SA=$(sql "select gen_random_uuid()"); SB=$(sql "select gen_random_uuid()")
for i in 1 2 3 4; do ara "$A" "$SA"; ara "$B" "$SB"; done; wait
kontrol "eslestirme: iki oyuncu 8 es zamanli istek: tek aktif mac" "$(aktif "$A"):$(aktif "$B")" "1:1"
sql "select surrender_match('$A', get_active_match_id('$A'))" >/dev/null
kontrol "eslestirme: mac bitince kilit kalmadi" "$(sql "select count(*) from user_cards where locked_match_id is not null and owner_id in ('$A','$B')")" "0"
BOZUK=0
for i in 1 2 3 4 5; do
  sql "delete from matchmaking_queue" >/dev/null; SA=$(sql "select gen_random_uuid()")
  ara "$A" "$SA"; arka "select matchmaking_cancel('$A', '$SA')"; ara "$A" "$SA"; wait
  [ "$(sql "select count(*) from matchmaking_queue where user_id = '$A'")" = "0" ] || BOZUK=1
done
kontrol "eslestirme: iptal ile yarisan arama kuyrukta kalmaz" "$BOZUK" "0"

# ---- 15) Bot (114): iki sunucunun zamanlayicisi ayni maci ayni anda ilerletir ----
sql "update matches set status = 'cancelled' where status = 'active'; update user_cards set locked_match_id = null; delete from matchmaking_queue;
     insert into economy_config_versions (kind, version, payload, note)
     select 'feature_flags', max(version) + 1, economy_config('feature_flags') || '{\"economy_v2_enabled\": true, \"ranked_rewards_v2\": true, \"duel_v4\": true, \"daily_match_v1\": true, \"match_series_v1\": true}'::jsonb, 'yaris testi'
     from economy_config_versions where kind = 'feature_flags';
     insert into matches (player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, finished_at)
     values ('$A', '$B', '$A', '$A', now(), 'finished', '$A', '$B', now())" >/dev/null
for i in 1 2 3 4 5 6; do arka "select match_series_start('$A')"; done; wait
kontrol "6 paralel seri istegi: tek mac, tek hak" "$(aktif "$A"):$(sql "select count(*) from match_series_plays where user_id = '$A'")" "1:1"
M=$(sql "select get_active_match_id('$A')")
BOT=$(sql "select u.id from matches m join users u on u.id in (m.player1_id, m.player2_id) and u.is_bot where m.id = '$M'")
sql "insert into match_bot_level (match_id, level) values ('$M', 0)" >/dev/null
hazir() { sql "update matches set turn_deadline = now() + interval '1900 milliseconds' where id = '$M'" >/dev/null; }   # 114: son 2 saniyede bot hemen oynar
BOZUK=0
for i in 1 2 3; do
  sql "update matches set lead_player_id = '$BOT' where id = '$M' and phase = 'position'" >/dev/null
  TUR=$(sql "select round_number from matches where id = '$M'")
  hazir; for j in 1 2 3 4 5 6 7 8; do arka "select _bot_act('$M')"; done; wait
  [ "$(sql "select phase from matches where id = '$M'")" = "pick" ] || BOZUK="mevki-$i"
  hazir; for j in 1 2 3 4 5 6 7 8; do arka "select _bot_act('$M')"; done; wait
  [ "$(sql "select count(*) from match_moves where match_id = '$M' and user_id = '$BOT' and round_number = $TUR")" = "1" ] || BOZUK="kart-$i"
  sql "select play_card('$A', '$M', (select h.user_card_id from match_hands h join matches m on m.id = h.match_id
         where h.match_id = '$M' and h.user_id = '$A' and not h.is_played and h.position = m.required_position limit 1), 'none')" >/dev/null
  [ "$(sql "select count(*) from match_rounds where match_id = '$M'")" = "$i" ] || BOZUK="tur-$i"
done
kontrol "bot: 8 paralel adim mevkiyi ve karti bir kez secer" "$BOZUK" "0"

# ---- 16) Odenmemis etkinlik odulu (115): paralel yeniden isleme bir kez oder ----
# İlk seri maçı Şimşek. Üç turda altı kart toplanırsa zaten bitmiştir.
# Beklenmeyen bir bitişi, eksik maçı veya iptali başarılı sayma.
kontrol "seri: uc tur sonrasi aktif veya kart hedefine ulasarak bitti" "$(sql "select m.status = 'active' or
       (m.status = 'finished' and greatest(m.p1_captured_count, m.p2_captured_count) >= g.early_finish_cards)
     from matches m join game_rule_versions g on g.version = m.rules_version where m.id = '$M'")" "t"
sql "select surrender_match('$A', '$M') from matches where id = '$M' and status = 'active';
     update users set coins = 1000 where id = '$A';
     create function _dur() returns trigger language plpgsql as 'begin raise exception ''deneme''; end';
     create trigger zz_dur before insert on economy_ledger for each row when (new.entry_type = 'daily_match') execute function _dur();" >/dev/null
sql "select daily_match_start('$A')" >/dev/null; M=$(sql "select get_active_match_id('$A')")
sql "select surrender_match((select u.id from matches m join users u on u.id in (m.player1_id, m.player2_id) and u.is_bot where m.id = '$M'), '$M'); drop trigger zz_dur on economy_ledger;" >/dev/null
kontrol "odul hatasi: galibiyet duruyor, altin yok, durum bekliyor" "$(ALTIN):$(sql "select daily_match_state('$A') ->> 'reward_status'")" "1000:pending"
for i in 1 2 3 4 5 6; do arka "select event_payout_retry('daily_match', _tr_day(now()), '$A')"; done; wait
kontrol "6 paralel yeniden isleme: tek odeme" "$(ALTIN):$(sql "select daily_match_state('$A') ->> 'reward_status'")" "1050:paid"

[ "$HATA" = 0 ] && echo "SONUC: yaris testleri gecti" || { echo "SONUC: KALDI"; exit 1; }
