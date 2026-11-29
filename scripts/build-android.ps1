<#
.SYNOPSIS
  Android derlemesi: staging APK, mağaza AAB ya da debug APK.

.EXAMPLE
  .\scripts\build-android.ps1 -Tur staging
  .\scripts\build-android.ps1 -Tur magaza -ApiUrl https://api.ornek.com
  .\scripts\build-android.ps1 -Tur debug

.NOTES
  Gerekli: Java 17+, Android SDK Platform 37, Flutter. Eksikse derlemeye
  başlamadan söyler. Gizli değer almaz; yayın anahtarı android/key.properties
  dosyasından okunur (depoya girmez).
  Ayrıntı: docs/DERLEME_REHBERI.md
#>
param(
  [ValidateSet('staging', 'magaza', 'debug')] [string] $Tur = 'staging',
  [string] $ApiUrl = '',
  [string] $GoogleWebClientId = '',
  [string] $GoogleIosClientId = ''
)
$ErrorActionPreference = 'Stop'
$kok = Split-Path -Parent $PSScriptRoot
Set-Location $kok

function Stop-Derleme([string] $mesaj) { Write-Host "HATA: $mesaj" -ForegroundColor Red; exit 1 }

# Staging adresi ve Google istemci kimlikleri CI ile aynı (herkese açık değerler)
if ($Tur -eq 'staging') {
  if (-not $ApiUrl) { $ApiUrl = 'https://futbol-card-staging-api-lzq3.onrender.com' }
  if (-not $GoogleWebClientId) { $GoogleWebClientId = '438252320232-herv722ro3g44n91rsjs65j76fhhankb.apps.googleusercontent.com' }
  if (-not $GoogleIosClientId) { $GoogleIosClientId = '438252320232-f8a1sodjhq4lddij8kgnnslpu4a24hvb.apps.googleusercontent.com' }
}
if ($Tur -eq 'debug' -and -not $ApiUrl) { $ApiUrl = 'http://10.0.2.2:8080' }
if ($Tur -ne 'debug') {
  if (-not $ApiUrl) { Stop-Derleme '-ApiUrl gerekli (https://...).' }
  if ($ApiUrl -notmatch '^https://' -or $ApiUrl -match '://(localhost|127\.0\.0\.1|10\.0\.2\.2)') {
    Stop-Derleme "Yayin derlemesi herkese acik bir https adresi ister: $ApiUrl"
  }
}

# --- Araclar ---
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { Stop-Derleme 'flutter bulunamadi.' }
$javaKok = $env:JAVA_HOME
$java = if ($javaKok) { Join-Path $javaKok 'bin\java.exe' } else { (Get-Command java -ErrorAction SilentlyContinue).Source }
if (-not $java -or -not (Test-Path $java)) { Stop-Derleme 'Java bulunamadi. JDK 17 kur ve JAVA_HOME ayarla.' }
$eski = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
$surumMetni = (& $java -version 2>&1 | Out-String)
$ErrorActionPreference = $eski
if ($surumMetni -notmatch 'version "(\d+)(\.(\d+))?') { Stop-Derleme "Java surumu okunamadi: $surumMetni" }
$ana = [int]$Matches[1]; if ($ana -eq 1) { $ana = [int]$Matches[3] }
if ($ana -lt 17) { Stop-Derleme "Java $ana bulundu; Gradle 9 Java 17+ ister. JAVA_HOME'u JDK 17'ye ayarla." }
$sdk = $env:ANDROID_HOME
if (-not $sdk) { $sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
if (-not (Test-Path (Join-Path $sdk 'platforms'))) { Stop-Derleme "Android SDK bulunamadi: $sdk" }
if (-not (Get-ChildItem (Join-Path $sdk 'platforms') -Directory | Where-Object { $_.Name -match '^android-(3[7-9]|[4-9]\d)' })) {
  Stop-Derleme 'Android SDK Platform 37 yok. Android Studio > SDK Manager ya da: sdkmanager "platforms;android-37.0"'
}

# --- Imza ---
if ($Tur -eq 'magaza') {
  $anahtar = Join-Path $kok 'android\key.properties'
  if (-not (Test-Path $anahtar)) { Stop-Derleme 'android/key.properties yok. Magaza paketi yukleme anahtariyla imzalanmali (key.properties.example).' }
  $icerik = Get-Content $anahtar -Raw
  if ($icerik -match 'BURAYA_|<sen>') { Stop-Derleme 'key.properties icindeki ornek degerler doldurulmamis.' }
}

# Surum tek kaynaktan: pubspec.yaml
if ((Get-Content pubspec.yaml -Raw) -notmatch '(?m)^version:\s*([0-9.]+)\+(\d+)') { Stop-Derleme 'pubspec.yaml surumu okunamadi.' }
$surum = $Matches[1]; $yapi = $Matches[2]
if (-not (Test-Path .env)) { Copy-Item .env.example .env }

Write-Host "Surum $surum+$yapi, tur $Tur, API $ApiUrl, Java $ana"
Push-Location packages/shared_models
dart pub get; if ($LASTEXITCODE -ne 0) { Stop-Derleme 'shared_models pub get' }
dart run build_runner build --delete-conflicting-outputs; if ($LASTEXITCODE -ne 0) { Stop-Derleme 'build_runner' }
Pop-Location
flutter pub get; if ($LASTEXITCODE -ne 0) { Stop-Derleme 'flutter pub get' }

$tanim = @("--dart-define=API_BASE_URL=$ApiUrl", "--dart-define=APP_VERSION=$surum")
if ($GoogleWebClientId) { $tanim += "--dart-define=GOOGLE_WEB_CLIENT_ID=$GoogleWebClientId" }
if ($GoogleIosClientId) { $tanim += "--dart-define=GOOGLE_IOS_CLIENT_ID=$GoogleIosClientId" }

switch ($Tur) {
  'debug' { flutter build apk --debug @tanim; $cikti = 'build\app\outputs\flutter-apk\app-debug.apk' }
  'staging' { flutter build apk --release @tanim; $cikti = 'build\app\outputs\flutter-apk\app-release.apk' }
  'magaza' { flutter build appbundle --release @tanim; $cikti = 'build\app\outputs\bundle\release\app-release.aab' }
}
if ($LASTEXITCODE -ne 0) { Stop-Derleme 'Derleme basarisiz (yukaridaki cikti).' }
if (-not (Test-Path $cikti)) { Stop-Derleme "Cikti bulunamadi: $cikti" }
Write-Host ("TAMAM: {0} ({1:N1} MB)" -f (Resolve-Path $cikti), ((Get-Item $cikti).Length / 1MB)) -ForegroundColor Green
if ($Tur -eq 'staging') { Write-Host 'Not: key.properties yoksa APK debug anahtariyla imzalanir; magazaya yuklenemez.' }
