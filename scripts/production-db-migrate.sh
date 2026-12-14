#!/bin/sh
# =====================================================================
# URETIM veritabani kurulumu ve yukseltmesi (Dockerfile.production).
# =====================================================================
# Her acilista:
#   1. Ortami dogrular (yalniz DEPLOY_STAGE=production, test saglayici kapali)
#   2. Yeni migration'lari sirayla, her biri TEK islemde uygular
#   3. Uygulanmis bir migration dosyasi sonradan degistiyse DURUR
#   4. Veritabanini 'production' olarak damgalar (073; geri alinamaz)
#   4b. Oyun ozelliklerini bir kez acar (production-enable-game.sql)
#   4c. Kozmetik magazasini ve gercek parayla satin almayi bir kez acar
#       (production-enable-shop.sql, production-enable-iap.sql)
#   4d. Odullu reklamlari bir kez acar (production-enable-ads.sql)
#   5. Dart sunucusunu baslatir
#
# Staging'e ozel hicbir ayar (test satin alma, beta, cuzdan birlestirme)
# burada YOKTUR. Para ve reklam ayarlari migration'larin varsayilaninda
# (kapali) kalir; acmak ayri onay ve yonetim paneli islemidir.
# =====================================================================
set -eu
export LC_ALL=C
LOG="[PROD MIGRATE]"
MIGRATIONS_DIR="${MIGRATIONS_DIR:-/app/migrations}"
SERVER_BIN="${SERVER_BIN:-/app/futbol-card-server}"

fail() { echo "$LOG ABORT: $1" >&2; exit 1; }

[ "${ENVIRONMENT:-}" = "production" ] || fail "ENVIRONMENT=production gerekli"
[ "${DEPLOY_STAGE:-}" = "production" ] || fail "DEPLOY_STAGE=production gerekli"
[ "${MONETIZATION_TEST_PROVIDERS:-false}" = "false" ] || fail "uretimde MONETIZATION_TEST_PROVIDERS acilamaz"
case "${DB_NAME:-}" in
  *staging*|*test*|"") fail "DB_NAME uretim veritabani degil" ;;
esac
for var in DB_HOST DB_PORT DB_NAME DB_USER DB_PASSWORD JWT_SECRET; do
  eval "value=\${$var:-}"
  [ -n "$value" ] || fail "eksik $var"
done

export PGHOST="$DB_HOST" PGPORT="$DB_PORT" PGDATABASE="$DB_NAME" PGUSER="$DB_USER"
export PGPASSWORD="$DB_PASSWORD" PGSSLMODE="${PGSSLMODE:-require}" PGCONNECT_TIMEOUT=15
q() { psql -X -v ON_ERROR_STOP=1 -tAc "$1"; }

# Gecmisi bilinmeyen dolu bir semanin uzerine asla kurulum yapilmaz
if [ "$(q "SELECT to_regclass('public.schema_migrations') IS NULL")" = "t" ]; then
  [ "$(q "SELECT COUNT(*) FROM pg_catalog.pg_tables WHERE schemaname='public'")" = "0" ] \
    || fail "veritabaninda tablo var ama migration gecmisi yok"
  q "CREATE TABLE public.schema_migrations(filename text primary key, sha256 text not null, applied_at timestamptz not null default now())" >/dev/null
  echo "$LOG Bos veritabani: ilk kurulum"
fi

# Uretim damgasi olan veritabanina staging/local damgali gecmis eklenmez
stage=none
if [ "$(q "SELECT to_regclass('public.app_environment') IS NOT NULL")" = "t" ]; then
  stage=$(q "SELECT stage FROM app_environment")
fi
case "$stage" in
  none|unset|production) ;;
  *) fail "veritabani '$stage' olarak damgali; uretim sunucusu baglanmaz" ;;
esac

count=0
applied=0
for file in "$MIGRATIONS_DIR"/[0-9][0-9][0-9]_*.sql; do
  [ -f "$file" ] || fail "migration dosyasi yok"
  name=$(basename "$file")
  hash=$(sha256sum "$file" | cut -d ' ' -f 1)
  previous=$(q "SELECT sha256 FROM public.schema_migrations WHERE filename='$name'")
  if [ -n "$previous" ]; then
    [ "$previous" = "$hash" ] || fail "uygulandiktan sonra degismis migration: $name"
  else
    echo "$LOG Uygulaniyor: $name"
    # -1: migration ve gecmis kaydi tek islemde; hata olursa ikisi de yazilmaz
    psql -X -v ON_ERROR_STOP=1 -q -1 -f "$file" \
      -c "INSERT INTO public.schema_migrations(filename, sha256) VALUES ('$name', '$hash')"
    applied=$((applied+1))
  fi
  count=$((count+1))
done
[ "$count" -ge 79 ] || fail "en az 79 migration bekleniyordu, $count bulundu"

# Kayitli olup imajda olmayan migration: eski imaj yeni veritabanina baglanmaz
missing=$(q "SELECT string_agg(filename, ',') FROM public.schema_migrations")
for name in $(echo "$missing" | tr ',' ' '); do
  [ -f "$MIGRATIONS_DIR/$name" ] || fail "veritabaninda olup imajda olmayan migration: $name (eski surum)"
done

# 073: bir kez 'production' yazilir, geri alinamaz; test saglayici kapanir
q "UPDATE app_environment SET stage='production' WHERE stage='unset'" >/dev/null
[ "$(q "SELECT stage FROM app_environment")" = "production" ] || fail "uretim damgasi yazilamadi"
[ "$(q "SELECT test_providers_permitted()")" = "f" ] || fail "test saglayici kapali degil"

# Oyun ozellikleri (sezon yolu, ekonomi V2, duello V4...) BIR KEZ acilir;
# para ve reklam ayarlari bu adimda acilmaz.
GAME_SQL="${GAME_SQL:-/app/production-enable-game.sql}"
[ -f "$GAME_SQL" ] || fail "oyun ozellikleri betigi yok: $GAME_SQL"
psql -X -v ON_ERROR_STOP=1 -q -f "$GAME_SQL" || fail "oyun ozellikleri acilamadi"
# Kozmetik magazasi BIR KEZ acilir; gercek para ve reklam acilmaz.
SHOP_SQL="${SHOP_SQL:-/app/production-enable-shop.sql}"
[ -f "$SHOP_SQL" ] || fail "magaza betigi yok: $SHOP_SQL"
psql -X -v ON_ERROR_STOP=1 -q -f "$SHOP_SQL" || fail "magaza acilamadi"
# Gercek parayla satin alma BIR KEZ acilir; reklam acilmaz.
IAP_SQL="${IAP_SQL:-/app/production-enable-iap.sql}"
[ -f "$IAP_SQL" ] || fail "satin alma betigi yok: $IAP_SQL"
psql -X -v ON_ERROR_STOP=1 -q -f "$IAP_SQL" || fail "satin alma acilamadi"
# Odullu reklamlar BIR KEZ acilir (orta duzey).
ADS_SQL="${ADS_SQL:-/app/production-enable-ads.sql}"
[ -f "$ADS_SQL" ] || fail "reklam betigi yok: $ADS_SQL"
psql -X -v ON_ERROR_STOP=1 -q -f "$ADS_SQL" || fail "reklamlar acilamadi"

q "SELECT (to_regprocedure('public.advance_simultaneous_matches()') IS NOT NULL AND to_regprocedure('public.sweep_timed_out_matches()') IS NOT NULL AND to_regclass('public.users') IS NOT NULL)" | grep -qx t \
  || fail "kritik sema eksik"

echo "$LOG Hazir: $count migration dogrulandi, $applied yeni uygulandi. Sunucu baslatiliyor."
exec "$SERVER_BIN"
