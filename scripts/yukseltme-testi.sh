#!/usr/bin/env bash
# =====================================================================
# YÜKSELTME TESTİ — geçmiş maçı olan veritabanı yeni göçlerden veri kaybetmez
# =====================================================================
#   PGHOST=127.0.0.1 PGUSER=futbol PGPASSWORD=... bash scripts/yukseltme-testi.sh [110]
#
# Verilen numaraya kadar (varsayılan 110) göçlerle GEÇİCİ veritabanı kurar,
# canlıdaki oyun ayarlarıyla tam maçlar oynatır, bir maçı yarım bırakır, sonra
# kalan göçleri uygular (111 ve sonrasını iki kez) ve her tablonun her eski
# satırını karşılaştırır. Yeni sütun ve yeni satır serbesttir; eksilen ya da
# değişen satır HATA'dır. Sonunda yarım maç bitirilir, ödüller sayılır.
#
# 110'dan önceki sınırda 108-110 bot hesabı ekler ve V2'yi açar: yeni satırdır.
# =====================================================================
set -euo pipefail
KOK="$(cd "$(dirname "$0")/.." && pwd)"
PSQL="${PSQL:-psql}"
SINIR="${1:-110}"
export PGHOST="${PGHOST:-127.0.0.1}" PGUSER="${PGUSER:-futbol}" PGCLIENTENCODING=UTF8 PGOPTIONS="-c client_min_messages=warning"
DB="futbol_yukseltme_$$"
sql() { "$PSQL" -d "$DB" -X -v ON_ERROR_STOP=1 -q -tA "$@"; }
trap '"$PSQL" -d postgres -q -c "drop database if exists $DB with (force)" >/dev/null 2>&1 || true' EXIT
"$PSQL" -d postgres -q -c "create database $DB"
mapfile -t GOCLER < <(cd "$KOK" && git ls-files 'database/migrations/*.sql' | sort)
uygula() { sql -1 -f "$KOK/$1" >/dev/null || { echo "HATA: $1"; exit 1; }; }
for m in "${GOCLER[@]}"; do b="$(basename "$m")"; [[ "${b:0:3}" > "$SINIR" ]] || uygula "$m"; done
sql -c "update app_environment set stage = 'production'" -f "$KOK/scripts/production-enable-game.sql" >/dev/null

# Canlı kurallarla (sürüm 5) dört tam maç, bir yarım maç; paket ve sandık kaydı
sql >/dev/null <<'SQL'
insert into users (email, password_hash, username) values ('y1@test.local','x','yukselt_1'), ('y2@test.local','x','yukselt_2');
select grant_starter_pack(id) from users where username like 'yukselt_%';
update users set coins = 5000 where username like 'yukselt_%';
select open_pack(id, 'standard') from users where username like 'yukselt_%';
create procedure _oyna(p_mac uuid, p_tur int) language plpgsql as $$
declare m matches%rowtype; o uuid; k uuid; v card_position; i int;
begin
  for i in 1..80 loop
    select * into m from matches where id = p_mac;
    exit when m.status <> 'active' or m.round_number > p_tur;
    if m.phase = 'position' then
      select h.position into v from match_hands h where h.match_id = p_mac and h.user_id = m.lead_player_id and not h.is_played
        and exists (select 1 from match_hands x where x.match_id = p_mac and x.user_id <> h.user_id and not x.is_played and x.position = h.position) limit 1;
      perform choose_position(m.lead_player_id, p_mac, v);
    else
      foreach o in array array[m.player1_id, m.player2_id] loop
        if exists (select 1 from match_moves where match_id = p_mac and round_number = m.round_number and user_id = o) then continue; end if;
        select user_card_id into k from match_hands where match_id = p_mac and user_id = o and not is_played and position = m.required_position order by power desc limit 1;
        perform play_card(o, p_mac, k, 'none');
      end loop;
    end if;
  end loop;
end $$;
do $$
declare a uuid; b uuid; m uuid; i int;
begin
  select id into a from users where username = 'yukselt_1'; select id into b from users where username = 'yukselt_2';
  for i in 1..5 loop
    m := _create_match(a, (select id from decks where owner_id = a and is_active), '{}', b, (select id from decks where owner_id = b and is_active), '{}');
    call _oyna(m, case i when 5 then 3 else 99 end);
  end loop;
end $$;
create table _agirlik as select id, drop_weight as w from cards;
create function _yedek_agirlik(p uuid) returns int language sql as $$ select coalesce((select w from _agirlik where id = p), (select drop_weight from cards where id = p)) $$;
create table _paket as select slug, tier_weights as w from pack_types;
-- Her tablonun her satırının eski hâli (111 görev metnini, 122 çıkma ağırlığını, 124 paket oranını bilerek değiştirir)
create schema _yedek;
do $$ declare t text; begin
  for t in select tablename from pg_tables where schemaname = 'public' loop
    execute format('create table _yedek.%I as select to_jsonb(x) as r from public.%I x', t, t);
  end loop;
end $$;
SQL
echo "== sınır $SINIR: $(sql -c "select count(*) filter (where status='finished') || ' biten, ' || count(*) filter (where status='active') || ' yarim mac, kural ' || max(rules_version) from matches")"

for m in "${GOCLER[@]}"; do b="$(basename "$m")"; [[ "${b:0:3}" > "$SINIR" ]] && uygula "$m"; done
for m in "${GOCLER[@]}"; do b="$(basename "$m")"; [[ "${b:0:3}" > "110" ]] && uygula "$m"; done

# Eski satırın eski sütunları aynen durmalı (yeni sütun serbest)
FARK=$(sql <<'SQL'
create temp table fark (tablo text, eksik bigint);
do $$ declare t text; n bigint; begin
  update _yedek.sbc_challenges set r = r - 'name' - 'description';   -- 111 bu iki metni değiştirir
  update _yedek.cards set r = r - 'drop_weight';                     -- 122 albüm kartlarının seviye içi ağırlığını değiştirir
  update _yedek.pack_types set r = r - 'tier_weights' - 'description'; -- 124 beş paketin oranını ve metnini değiştirir
  for t in select tablename from pg_tables where schemaname = '_yedek' loop
    if to_regclass('public.' || quote_ident(t)) is null then insert into fark values (t || ' (tablo yok)', -1); continue; end if;
    execute format($q$ with sutun as (select array(select jsonb_object_keys((select r from _yedek.%1$I limit 1))) as s),
      yeni as (select (select jsonb_object_agg(k, to_jsonb(x) -> k) from sutun, unnest(s) k) as r from public.%1$I x)
      select count(*) from (select r from _yedek.%1$I except all select r from yeni) e $q$, t) into n;
    if n > 0 then insert into fark values (t, n); end if;
  end loop;
end $$;
select coalesce(string_agg(tablo || '=' || eksik, ', ' order by tablo), '') from fark;
SQL
)
HATA=0
kontrol() { if [ "$2" = "$3" ]; then echo "GECTI  $1"; else echo "KALDI  $1 -> beklenen '$3', gelen '$2'"; HATA=1; fi; }
kontrol "eksilen ya da değişen eski satır yok" "$FARK" ""
M=$(sql -c "select id from matches where status = 'active'")
ONCE=$(sql -c "select count(*) from economy_ledger")
sql -c "call _oyna('$M', 99)" >/dev/null
kontrol "çıkma ağırlığı yalnız albümdeki 18 kartta değişti" "$(sql -c "select count(*) from cards c where drop_weight <> _yedek_agirlik(c.id)")" "18"
kontrol "paket oranı yalnız onaylanan beş pakette değişti" "$(sql -c "select string_agg(p.slug, ',' order by p.slug) from pack_types p join _paket y using (slug) where p.tier_weights <> y.w")" "premium,sbc_gold,sbc_premium,squad,standard"
kontrol "yarım maç yeni sunucu kodunda bitti" "$(sql -c "select status from matches where id = '$M'")" "finished"
kontrol "ödül kaydı yinelenmedi" "$(sql -c "select count(*) from (select idempotency_key from economy_ledger where idempotency_key is not null group by 1 having count(*) > 1) x")" "0"
kontrol "her maçın ödülü oyuncu başına bir kez" "$(sql -c "select count(*) from (select user_id, entry_type, source_type, source_id from economy_ledger where source_id in (select id::text from matches) group by 1, 2, 3, 4 having count(*) > 1) x")" "0"
# 128 günlük döngüyü açar: ilk galibiyet XP'si maçınkinden ayrı kayıttır (source_type first_win)
kontrol "ilk galibiyet XP'si kazanana bir kez" "$(sql -c "select count(*) || ',' || count(distinct user_id) from economy_ledger where source_type = 'first_win'")" "1,1"
kontrol "ödenmemiş etkinlik ödülü yok" "$(sql -c "select count(*) from event_payout_problems()")" "0"
kontrol "kilitli kart kalmadı" "$(sql -c "select count(*) from user_cards where locked_match_id is not null")" "0"
kontrol "her oyuncunun aktif kadrosu 11 kart" "$(sql -c "select string_agg(n::text, ',') from (select count(*) n from decks d join users u on u.id = d.owner_id join deck_cards dc on dc.deck_id = d.id where d.is_active and u.username like 'yukselt_%' group by d.id) x")" "11,11"
echo "defter: $ONCE -> $(sql -c "select count(*) from economy_ledger") kayıt"
[ "$HATA" = 0 ] && echo "SONUC: yükseltme testi geçti (sınır $SINIR)"
exit $HATA
