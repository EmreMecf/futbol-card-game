#!/usr/bin/env bash
# =====================================================================
# iOS DERLEMESI (yalniz macOS + Xcode 26)
# =====================================================================
#   bash scripts/build-ios.sh kontrol                      # imzasiz derleme
#   API_URL=https://api.ornek.com bash scripts/build-ios.sh magaza
#
# magaza: imzali IPA. Xcode'da Runner > Signing & Capabilities altinda
# ekibini sec (Automatically manage signing) ya da EXPORT_OPTIONS ile
# ExportOptions.plist ver. Gizli deger bu betige yazilmaz.
# Ayrinti: docs/DERLEME_REHBERI.md
# =====================================================================
set -euo pipefail
cd "$(dirname "$0")/.."
hata() { echo "HATA: $*" >&2; exit 1; }
TUR="${1:-kontrol}"
STAGING=https://futbol-card-staging-api-lzq3.onrender.com
API_URL="${API_URL:-}"
GOOGLE_WEB_CLIENT_ID="${GOOGLE_WEB_CLIENT_ID:-}"
GOOGLE_IOS_CLIENT_ID="${GOOGLE_IOS_CLIENT_ID:-}"
APPLE_SIGN_IN_IOS="${APPLE_SIGN_IN_IOS:-false}"

[ "$(uname -s)" = "Darwin" ] || hata "iOS yalniz macOS'ta derlenir."
command -v flutter >/dev/null || hata "flutter bulunamadi."
command -v xcodebuild >/dev/null || hata "Xcode bulunamadi."
case "$TUR" in
  kontrol) API_URL="${API_URL:-$STAGING}" ;;
  magaza)  [[ "$API_URL" == https://* ]] || hata "API_URL=https://... gerekli."
           [[ "$API_URL" =~ ://(localhost|127\.0\.0\.1|10\.0\.2\.2) ]] && hata "Yerel adresle yayin derlenmez." ;;
  *) hata "Tur: kontrol | magaza" ;;
esac

SATIR="$(grep -E '^version:' pubspec.yaml | head -1 | awk '{print $2}')"
SURUM="${SATIR%+*}"; YAPI="${BUILD_NUMBER:-${SATIR#*+}}"
[ -f .env ] || cp .env.example .env
echo "Surum $SURUM+$YAPI, tur $TUR, API $API_URL"
(cd packages/shared_models && dart pub get && dart run build_runner build --delete-conflicting-outputs)
flutter pub get

TANIM=(--dart-define=API_BASE_URL="$API_URL" --dart-define=APP_VERSION="$SURUM"
       --dart-define=APPLE_SIGN_IN_IOS="$APPLE_SIGN_IN_IOS")
[ -n "$GOOGLE_WEB_CLIENT_ID" ] && TANIM+=(--dart-define=GOOGLE_WEB_CLIENT_ID="$GOOGLE_WEB_CLIENT_ID")
[ -n "$GOOGLE_IOS_CLIENT_ID" ] && TANIM+=(--dart-define=GOOGLE_IOS_CLIENT_ID="$GOOGLE_IOS_CLIENT_ID")

if [ "$TUR" = kontrol ]; then
  flutter build ios --release --no-codesign "${TANIM[@]}"
  test -d build/ios/iphoneos/Runner.app || hata "Runner.app uretilmedi."
  test -f build/ios/iphoneos/Runner.app/PrivacyInfo.xcprivacy || hata "Gizlilik bildirimi pakete girmedi."
  echo "TAMAM: build/ios/iphoneos/Runner.app (imzasiz; telefona kurulamaz)"
else
  SECENEK=()
  [ -n "${EXPORT_OPTIONS:-}" ] && SECENEK=(--export-options-plist="$EXPORT_OPTIONS")
  flutter build ipa --release --build-name="$SURUM" --build-number="$YAPI" ${SECENEK[@]+"${SECENEK[@]}"} "${TANIM[@]}"
  ls -l build/ios/ipa/*.ipa || hata "IPA uretilmedi."
fi
