#!/usr/bin/env bash
# =====================================================================
# ANDROID AÇILIŞ TESTİ (emülatörde, CI)
# =====================================================================
# Kullanım:  bash scripts/android-acilis-testi.sh <apk yolu>
#
# APK'yı çalışan emülatöre kurar, uygulamayı açar, 30 sn bekler ve:
#   * uygulama hâlâ çalışıyor mu (süreç var mı),
#   * çökme günlüğü (crash buffer: Java istisnası ya da yerel çökme),
#   * hata düzeyindeki günlük ve Flutter günlüğü
# toplar. Sonuç GitHub "annotation" olarak yazılır: günlükler girişsiz
# görülemediği için çökme satırları herkese açık hata notunda görünür.
# Çökme ya da kapanma varsa çıkış kodu 1.
# =====================================================================
set -u

APK="$1"
PKG="com.futbolcard.futbol_card"
CIKTI="${CIKTI:-acilis-ciktisi}"
mkdir -p "$CIKTI"

# GitHub annotation metni: % ve satır sonları kodlanır, uzunluk sınırlı
not_yaz() { # $1 = error|warning|notice, $2 = başlık, stdin = metin
  local metin
  metin="$(head -c 3500 | python3 -c 'import sys; print(sys.stdin.read().replace("%","%25").replace("\r","").replace("\n","%0A"), end="")')"
  echo "::$1 title=$2::$metin"
}

API="$(adb shell getprop ro.build.version.sdk | tr -d '\r')"
ABI="$(adb shell getprop ro.product.cpu.abi | tr -d '\r')"
echo "Emülatör: API $API, $ABI"

if ! adb install -r "$APK" > "$CIKTI/kurulum.txt" 2>&1; then
  not_yaz error "APK kurulamadi (API $API)" < "$CIKTI/kurulum.txt"
  exit 1
fi

adb logcat -c
adb shell am start -W -n "$PKG/.MainActivity" > "$CIKTI/baslatma.txt" 2>&1
sleep 30

PID="$(adb shell pidof "$PKG" | tr -d '\r')"
adb logcat -d -b crash > "$CIKTI/cokme.txt" 2>&1
adb logcat -d '*:E' > "$CIKTI/hatalar.txt" 2>&1
adb logcat -d -s flutter:V > "$CIKTI/flutter.txt" 2>&1
adb logcat -d > "$CIKTI/tam_gunluk.txt" 2>&1
adb exec-out screencap -p > "$CIKTI/ekran.png" 2>/dev/null || true

# Uygulamaya ait çökme satırları (başka süreçlerin gürültüsü ayıklanır)
grep -n -A45 -E "FATAL EXCEPTION|Process: $PKG|Fatal signal|>>> $PKG <<<|Abort message" \
  "$CIKTI/cokme.txt" > "$CIKTI/uygulama_cokmesi.txt" 2>/dev/null || true

if [[ -s "$CIKTI/uygulama_cokmesi.txt" ]]; then
  not_yaz error "COKME (API $API, $ABI)" < "$CIKTI/uygulama_cokmesi.txt"
  grep -E "flutter|Flutter|E/" "$CIKTI/flutter.txt" | tail -30 | not_yaz warning "Flutter gunlugu (API $API)"
  exit 1
fi

if [[ -z "$PID" ]]; then
  # Çökme kaydı yok ama süreç kapanmış: hata günlüğünün uygulamayla ilgili kısmı
  grep -iE "$PKG|AndroidRuntime|flutter|libc|DEBUG|ActivityManager" "$CIKTI/hatalar.txt" | tail -60 \
    | not_yaz error "Uygulama kapandi, cokme kaydi yok (API $API, $ABI)"
  exit 1
fi

echo "Uygulama 30 sn sonra çalışıyor (PID $PID)"
tail -25 "$CIKTI/flutter.txt" | not_yaz notice "Acildi (API $API, $ABI) - Flutter gunlugu"
exit 0
