#!/usr/bin/env bash
# Dereceli bot dengesini üç yapay oyuncu tarzıyla ölçer (bot_denge.sql).
# Kullanım: PSQL=psql DB=silinebilir_yerel_db PARCA=8 N=25 bash tool/ekonomi/bot_denge.sh
# Seviye ve tarz başına maç = PARCA x N. Tohumlar sabit: koşum yinelenebilir.
set -euo pipefail
PSQL="${PSQL:-psql}"; : "${DB:?silinebilir yerel veritabanı adı gerekli}"; PARCA="${PARCA:-8}"; N="${N:-25}"
export PGCLIENTENCODING=UTF8
kok="$(cd "$(dirname "$0")" && pwd)"; gecici="$(mktemp -d)"; trap 'rm -rf "$gecici"' EXIT
sira=0; isler=()
for tarz in rastgele guclu saklayan; do
  sira=$((sira + 1))
  ( for ((p = 1; p <= PARCA; p++)); do
      "$PSQL" -d "$DB" -Xq -v ON_ERROR_STOP=1 -v tarz="$tarz" -v n="$N" -v surum=$((990 + sira)) -v tohum="0.$((100 + p))" -f - < "$kok/bot_denge.sql"
    done ) > "$gecici/$tarz" & isler+=($!)
done
for i in "${isler[@]}"; do wait "$i"; done
tr -d '\r' < <(cat "$gecici"/*) | awk -F'|' '
  $1 == "M" { k = $2 "|" $3; m[k]++; g[k] += $4; b[k] += $5; f[k] += $6; p[k] += $7 }
  $1 == "K" { k = $2 "|" $3; n[k]++; N[$3]++; if ($7 != "none") { t[k]++; T[$3]++ } if ($6 < 1) { e[k]++; E[$3]++ }
              if ($4 == 4) { d[k]++; D[$3]++; if ($5 == 1) { x[k]++; X[$3]++ } } }
  END {
    print "tarz|seviye|mac|oyuncu_kazanma_%|±95|berabere_%|guc_farki|puan|karar|taktik_%|enerjisiz_%|4_adayda_en_guclu_%"
    for (k in m) { o = g[k] / m[k]; printf "%s|%d|%.1f|%.1f|%.1f|%.2f|%.1f|%d|%.1f|%.1f|%.1f\n", k, m[k], 100*o, 196*sqrt(o*(1-o)/m[k]), 100*b[k]/m[k], f[k]/m[k], p[k]/m[k], n[k], 100*t[k]/n[k], 100*e[k]/n[k], 100*x[k]/d[k] | "sort" }
    close("sort")
    for (l in N) printf "HEPSI|%s|karar %d|taktik %.1f|4 adayda en guclu %.1f (n=%d)\n", l, N[l], 100*T[l]/N[l], 100*X[l]/D[l], D[l] | "sort"
  }'
