#!/usr/bin/env bash
# =====================================================================
# GECMIS KULLANICI VERISI DEGISMEDI MI? (SINIR=037: 037 ve sonrasi)
# =====================================================================
# 1. Gecici veritabani: 036'ya kadar migration'lar + iki oyuncu
# 2. Ekonomi acik, ESKI kurallarla gercek maclar oynanir (kart transferi,
#    sandik, XP, seviye kayitlari olusur)
# 3. Kullanici verisinin parmak izi alinir
# 4. 037 ve 038 uygulanir
# 5. Parmak izi tekrar alinir: AYNI olmali (yalniz ayar tablolarina
#    yeni surum satirlari eklenir; kullanici verisi degismez)
#
#   PGHOST=127.0.0.1 PGUSER=futbol PGPASSWORD=... bash scripts/gecmis-veri-kontrolu.sh
# =====================================================================
set -euo pipefail
PSQL="${PSQL:-psql}"
KOK="$(cd "$(dirname "$0")/.." && pwd)"
DB="futbol_gecmis_$$"
sql() { "$PSQL" -d "$DB" -v ON_ERROR_STOP=1 -q -tA -c "$1"; }
trap '"$PSQL" -d postgres -q -c "drop database if exists $DB" >/dev/null 2>&1 || true' EXIT
"$PSQL" -d postgres -q -c "create database $DB" >/dev/null

# Sinir: bu numaradan ONCEKI migration'lar "eski surum", sonrakiler "yeni"
SINIR="${SINIR:-037}"
eski_mi() { local n; n=$(basename "$1" | cut -c1-3); [ "$((10#$n))" -lt "$((10#$SINIR))" ]; }
for m in $(cd "$KOK" && git ls-files 'database/migrations/*.sql' | sort); do
  eski_mi "$m" || continue
  "$PSQL" -d "$DB" -v ON_ERROR_STOP=1 -q -1 -f "$KOK/$m" >/dev/null
done
sql "insert into users (email, password_hash, username) values ('g1@test.local','x','gecmis_1'),('g2@test.local','x','gecmis_2');
     select grant_starter_pack(id) from users where username like 'gecmis_%';" >/dev/null
# Ekonomi acik, YENI kural anahtarlari kapali (eski kurallarla oynanir)
sql "insert into economy_config_versions (kind, version, payload, note)
     select 'feature_flags', max(version) + 1,
            (select payload from economy_config_versions where kind = 'feature_flags' order by version desc limit 1)
              || '{\"economy_v2_enabled\": true}'::jsonb, 'kontrol'
     from economy_config_versions where kind = 'feature_flags';" >/dev/null

# Eski kurallarla 6 mac (031 testindeki oynatici ile ayni mantik)
sql "do \$\$
declare a uuid; b uuid; v uuid; m matches%rowtype; c uuid; i int; j int;
begin
  select id into a from users where username = 'gecmis_1';
  select id into b from users where username = 'gecmis_2';
  for i in 1..6 loop
    exit when get_active_match_id(a) is not null;
    v := _create_match(a, (select id from decks where owner_id = a and is_active), '{}',
                       b, (select id from decks where owner_id = b and is_active), '{}');
    j := 0;
    loop
      select * into m from matches where id = v;
      exit when m.status <> 'active' or j > 200;
      select user_card_id into c from match_hands
      where match_id = v and user_id = m.current_turn_id and not is_played
        and (m.required_position is null or position = m.required_position) limit 1;
      if c is null and m.required_position is null then
        perform surrender_match(m.current_turn_id, v); exit;
      end if;
      perform play_card(m.current_turn_id, v, c);
      j := j + 1;
    end loop;
  end loop;
end \$\$;" >/dev/null

# Göçten ÖNCE var olan hesaplar. Göç yeni sistem hesabı ekleyebilir (108: botlar);
# iz yalnız bu hesapları karşılaştırır. Eksilen ya da değişen hesap yine yakalanır.
sql "create table _kontrol_hesap as select id from users" >/dev/null
HESAP="(select id from _kontrol_hesap)"
IZ="select md5(string_agg(x, '|' order by x)) from (
  select 'u:' || md5(string_agg(id || ':' || coins || ':' || mmr || ':' || protection_slots || ':' || wins || ':' || losses || ':' || draws, ',' order by id)) x from users where id in $HESAP
  union all select 'uc:' || md5(coalesce(string_agg(id || ':' || owner_id || ':' || card_id, ',' order by id), '')) from user_cards where owner_id in $HESAP
  union all select 'ct:' || md5(coalesce(string_agg(t::text, ',' order by t::text), '')) from card_transfers t
  union all select 'm:' || md5(coalesce(string_agg(id || ':' || status || ':' || rules_version || ':' || coalesce(winner_id::text, '-'), ',' order by id), '')) from matches
  union all select 'mh:' || md5(coalesce(string_agg((to_jsonb(t)-'inventory_id')::text, ',' order by (to_jsonb(t)-'inventory_id')::text), '')) from match_hands t
  union all select 'ch:' || md5(coalesce(string_agg(t::text, ',' order by t::text), '')) from user_chests t
  union all select 'pp:' || md5(coalesce(string_agg(t::text, ',' order by t::text), '')) from player_progress t where t.user_id in $HESAP
  union all select 'el:' || md5(coalesce(string_agg(t::text, ',' order by t::text), '')) from economy_ledger t where t.user_id in $HESAP
  union all select 'us:' || md5(coalesce(string_agg(t::text, ',' order by t::text), '')) from user_seasons t
  union all select 'ui:' || md5(coalesce(string_agg(t::text, ',' order by t::text), '')) from user_items t where t.user_id in $HESAP
) z"
OZET="select (select count(*) from matches where status = 'finished') || ' mac, ' ||
             (select count(*) from card_transfers) || ' transfer, ' ||
             (select count(*) from user_chests) || ' sandik, ' ||
             (select count(*) from economy_ledger) || ' defter kaydi'"

ONCE=$(sql "$IZ"); echo "once : $(sql "$OZET")  iz=$ONCE"
# BILEREK VERI ONARAN migration'lar bu kontrolun disinda tutulur. Bu listeye
# yalniz amaci kullanici verisini duzeltmek olan, bunu basliginda aciklayan
# ve kendi kural testi olan migration'lar girer:
#   050: ayni futbolcuyu iki kez iceren kadrolari ve kadro kuramayan
#        oyunculari bir kez onarir (kart/kadro verisi bilerek degisir)
VERI_ONARIMI="${VERI_ONARIMI:-050}"
for m in $(cd "$KOK" && git ls-files 'database/migrations/*.sql' | sort); do
  eski_mi "$m" && continue
  case " $VERI_ONARIMI " in *" $(basename "$m" | cut -c1-3) "*) echo "atlandi (veri onarimi): $(basename "$m")"; continue ;; esac
  "$PSQL" -d "$DB" -v ON_ERROR_STOP=1 -q -1 -f "$KOK/$m" >/dev/null 2>&1
done
# 111 adds a live pointer to the frozen hand. Check it independently of every legacy field.
if [ "$(sql "select count(*) from match_hands h left join user_cards u on u.id=h.user_card_id where h.inventory_id is distinct from u.id")" != 0 ]; then
  echo "KALDI: envanter bağı bozuk"; exit 1
fi
SONRA=$(sql "$IZ"); echo "sonra: $(sql "$OZET")  iz=$SONRA"
echo "yeni kural surumu (anahtar kapali): $(sql 'select current_rules_version()')"
if [ "$ONCE" = "$SONRA" ]; then echo "GECTI: gecmis kullanici verisi degismedi"; else echo "KALDI: kullanici verisi degisti"; exit 1; fi
