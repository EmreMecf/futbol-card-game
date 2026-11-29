#!/usr/bin/env bash
# =====================================================================
# MONETIZASYON ES ZAMANLILIK TESTI (gercek paralel baglantilar)
# =====================================================================
# Ayni anda gelen istekler tek odul / tek harcama uretmeli:
#   reklam oturumu, SSV geri cagrisi, gunluk tavan, satin alma, iade,
#   kismi iade, kozmetik alimi, stil puani, magaza onay isi kirasi.
# Kullanim:
#   PGHOST=127.0.0.1 PGUSER=futbol PGPASSWORD=... bash scripts/monetizasyon-yaris-testi.sh
# Gecici veritabani olusturur ve siler.
# =====================================================================
set -uo pipefail
PSQL="${PSQL:-psql}"
export PGHOST="${PGHOST:-127.0.0.1}" PGUSER="${PGUSER:-futbol}" PGCLIENTENCODING=UTF8
KOK="$(cd "$(dirname "$0")/.." && pwd)"
DB="futbol_yaris_mon_$$"
N=20
trap '"$PSQL" -d postgres -qc "drop database if exists $DB with (force)" </dev/null >/dev/null 2>&1' EXIT

"$PSQL" -d postgres -qc "create database $DB" </dev/null
for m in $(cd "$KOK" && git ls-files 'database/migrations/*.sql' | sort); do
  "$PSQL" -d "$DB" -v ON_ERROR_STOP=1 -q -1 -f "$KOK/$m" </dev/null >/dev/null 2>&1 || { echo "HATA: $m"; exit 1; }
done
q() { "$PSQL" -d "$DB" -v ON_ERROR_STOP=1 -qtA -c "$1" </dev/null | tr -d '\r'; }
# N paralel baglantida ayni komut; {i} sira numarasi
yaris() {
  local i
  for i in $(seq 1 $N); do
    "$PSQL" -d "$DB" -qtA -c "${1//\{i\}/$i}" </dev/null >/dev/null 2>&1 &
  done
  wait
}
gecti=0; kaldi=0
kontrol() { if [ "$2" = "$3" ]; then echo "   GECTI: $1"; gecti=$((gecti+1)); else echo "   KALDI: $1 (beklenen=$3 gelen=$2)"; kaldi=$((kaldi+1)); fi; }

q "insert into users (email, password_hash, username, created_at) values ('y@test.local','x','yaris', now() - interval '3 days')" >/dev/null
U=$(q "select id from users where username = 'yaris'")
q "select set_monetization_config('{\"monetization_enabled\":true,\"rewarded_ads_enabled\":true,\"daily_reward_ads_enabled\":true,\"cosmetic_shop_enabled\":true,\"rollout_percent\":100,\"daily_rewarded_ad_limit\":3}', 'yaris', 'test')" >/dev/null

echo "== Reklam (her biri $N paralel istek)"
yaris "select ad_session_create('$U','daily_reward','android','1.0.0')"
kontrol "es zamanli oturum acma tek rezervasyon" "$(q "select count(*) from ad_sessions where user_id='$U'")" "1"
S=$(q "select id from ad_sessions where user_id='$U'")
yaris "select ad_ssv_grant('tx-ayni','$S','$U',1,'u',1)"
kontrol "ayni SSV: tek odul" "$(q "select style_points from users where id='$U'")" "10"
S2=$(q "select ad_session_create('$U','daily_reward','android','1.0.0') ->> 'session_id'")
yaris "select ad_ssv_grant('tx-farkli-{i}','$S2','$U',1,'u',1)"
kontrol "ayni oturuma farkli islem kimlikleri: tek odul" "$(q "select style_points from users where id='$U'")" "20"
# Suresi gecmis 20 iptal oturum ayni anda dogrulanirsa tavan asilmaz (1 hak kaldi)
q "insert into ad_sessions (user_id, placement, game_day, reward, status, expires_at) select '$U','post_match',game_day(),'{\"type\":\"style_points\",\"amount\":5}','cancelled', now() from generate_series(1,$N)" >/dev/null
q "select set_monetization_config(jsonb_build_object('placements', monetization_config()->'placements' || '{\"post_match\":{\"flag\":\"post_match_ads_enabled\",\"daily_limit\":10,\"reward\":{\"type\":\"style_points\",\"amount\":5}}}'::jsonb), 'yaris','tavan')" >/dev/null
IDS=($(q "select string_agg(id::text, ' ') from ad_sessions where user_id='$U' and status='cancelled'"))
for i in "${!IDS[@]}"; do "$PSQL" -d "$DB" -qtA -c "select ad_ssv_grant('tx-tavan-$i','${IDS[$i]}','$U',1,'u',1)" </dev/null >/dev/null 2>&1 & done; wait
kontrol "es zamanli gec geri cagrilar gunluk tavani (3) asmaz" "$(q "select count(*) from ad_sessions where user_id='$U' and status in ('granted','credit')")" "3"

echo "== Satin alma"
yaris "select purchase_grant_verified('$U','android','gems_popular_300','GPA.Y1','hy1','sandbox','purchased',null,null,1,'tok')"
kontrol "ayni odeme: tek odul" "$(q "select paid_gems from users where id='$U'")" "300"
kontrol "tek onay isi" "$(q "select count(*) from purchase_store_jobs")" "1"
q "update purchase_store_jobs set next_attempt_at = now() - interval '1 second'" >/dev/null
CIKTI=$(mktemp -d)  # her baglanti kendi dosyasina (es zamanli ekleme Windows'ta kaybolabiliyor)
for i in $(seq 1 $N); do "$PSQL" -d "$DB" -qtA -c "select jsonb_array_length(purchase_jobs_claim(5))" </dev/null >"$CIKTI/$i" 2>&1 & done; wait
kontrol "onay isi tek isciye kiralanir" "$(cat "$CIKTI"/* | tr -d '\r' | awk '{s+=$1} END {print s}')" "1"
rm -rf "$CIKTI"
yaris "select purchase_partial_refund('android','GPA.Y1',null,50000,'yaris')"
kontrol "es zamanli ayni kismi iade bir kez" "$(q "select paid_gems from users where id='$U'")" "150"
yaris "select purchase_refund('android','GPA.Y1','refunded','yaris')"
kontrol "es zamanli tam iade bir kez, borc yok" "$(q "select paid_gems || ':' || paid_gems_debt from users where id='$U'")" "0:0"
yaris "select purchase_reinstate('android','GPA.Y1','yaris')"
kontrol "es zamanli geri alma bir kez" "$(q "select paid_gems from users where id='$U'")" "300"

echo "== Kozmetik"
q "update users set gems = 0, paid_gems = 200, style_points = 100 where id='$U'" >/dev/null
yaris "select buy_cosmetic('$U','offer_frame_neon','android','1.0.0','anahtar-ayni-1')"
kontrol "ayni anahtar: tek harcama" "$(q "select paid_gems from users where id='$U'")" "80"
q "update users set paid_gems = 5000 where id='$U'" >/dev/null
yaris "select buy_cosmetic('$U','offer_frame_crimson','android','1.0.0','anahtar-{i}-xx')"
kontrol "farkli anahtarlarla ayni kozmetik bir kez" "$(q "select paid_gems from users where id='$U'")" "4880"
yaris "select buy_cosmetic_with_style('$U','offer_frame_emerald','android','1.0.0','stil-{i}-xxxx')"
kontrol "stil puani bir kez harcanir" "$(q "select style_points || ':' || _item_qty('$U','frame_emerald') from users where id='$U'")" "0:1"
kontrol "hicbir bakiye eksi degil" "$(q "select count(*) from users where gems < 0 or paid_gems < 0 or style_points < 0 or coins < 0")" "0"

echo "SONUC: $gecti gecti, $kaldi kaldi"
[ "$kaldi" -eq 0 ]
