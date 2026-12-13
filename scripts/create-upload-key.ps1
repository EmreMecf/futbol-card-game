<#
.SYNOPSIS
  Google Play yükleme anahtarını (upload keystore) BİR KEZ oluşturur.

.DESCRIPTION
  Parolayı yalnız sen yazarsın: keytool sorar, betik parolayı görmez,
  saklamaz ve hiçbir yere göndermez. Var olan anahtarın üzerine YAZMAZ.
  Play Console'da bu uygulama için zaten bir yükleme sertifikası varsa
  yeni anahtar oluşturma; eski anahtarı kullan.

.EXAMPLE
  .\scripts\create-upload-key.ps1
#>
param([string] $Yol = (Join-Path $env:USERPROFILE 'futbolcard-upload.jks'))
$ErrorActionPreference = 'Stop'
function Stop-Betik([string] $mesaj) { Write-Host "HATA: $mesaj" -ForegroundColor Red; exit 1 }

$kok = Split-Path -Parent $PSScriptRoot
$tam = [IO.Path]::GetFullPath($Yol)
if ($tam.StartsWith($kok, [StringComparison]::OrdinalIgnoreCase)) { Stop-Betik 'Anahtar depo klasorunun DISINDA olmali.' }
if (Test-Path $tam) { Stop-Betik "Anahtar zaten var, uzerine yazilmaz: $tam" }
if (Test-Path (Join-Path $kok 'android\key.properties')) {
  Stop-Betik 'android\key.properties zaten var: mevcut bir anahtarin ayarli. Once onu kontrol et.'
}

$keytool = $null
if ($env:JAVA_HOME) { $aday = Join-Path $env:JAVA_HOME 'bin\keytool.exe'; if (Test-Path $aday) { $keytool = $aday } }
if (-not $keytool) { $keytool = (Get-Command keytool -ErrorAction SilentlyContinue).Source }
if (-not $keytool) {
  # PATH'te yoksa kurulu Java'lar (en yeni surum secilir)
  $keytool = @(
    "$env:ProgramFiles\Android\Android Studio\jbr\bin\keytool.exe"
    "$env:ProgramFiles\Eclipse Adoptium\*\bin\keytool.exe"
    "$env:ProgramFiles\Java\*\bin\keytool.exe"
    "$env:ProgramFiles\JetBrains\*\jbr\bin\keytool.exe"
    "${env:ProgramFiles(x86)}\JetBrains\*\jbr\bin\keytool.exe"
  ) | ForEach-Object { Get-Item $_ -ErrorAction SilentlyContinue } |
    Sort-Object { [version]('{0}.{1}' -f $_.VersionInfo.FileMajorPart, $_.VersionInfo.FileMinorPart) } -Descending |
    Select-Object -First 1 -ExpandProperty FullName
}
if (-not $keytool) { Stop-Betik 'keytool bulunamadi. JDK 17 kur ve JAVA_HOME ayarla.' }
Write-Host "keytool: $keytool"

Write-Host 'keytool simdi parola soracak. Parolada yalniz ASCII karakter kullan (en az 12).'
Write-Host 'PKCS12 anahtar deposunda anahtar parolasi, depo parolasiyla aynidir.'
& $keytool -genkeypair -v -storetype PKCS12 -keystore $tam -keyalg RSA -keysize 2048 -validity 10000 -alias upload
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $tam)) { Stop-Betik 'Anahtar olusturulamadi.' }

Write-Host ''
Write-Host 'Parmak izleri icin parolayi bir kez daha gir (SHA1 ve SHA256 satirlari):'
& $keytool -list -v -keystore $tam -alias upload | Select-String 'SHA1:|SHA256:'

Write-Host ''
Write-Host "TAMAM: $tam" -ForegroundColor Green
Write-Host @"
Simdi:
 1. Dosyayi ve parolayi IKI ayri guvenli yerde yedekle (parola yoneticisi + harici disk).
 2. Bilgisayarda derlemek icin android\key.properties.example -> android\key.properties.
 3. GitHub'da derlemek icin Settings > Environments > android-play:
      ANDROID_UPLOAD_KEY_ALIAS       = upload
      ANDROID_UPLOAD_STORE_PASSWORD  = parolan
      ANDROID_UPLOAD_KEY_PASSWORD    = ayni parola
      ANDROID_UPLOAD_KEYSTORE_BASE64 = su komut panoya kopyalar:
      [Convert]::ToBase64String([IO.File]::ReadAllBytes('$tam')) | Set-Clipboard
Anahtari, parolayi ve base64 metnini sohbete ya da depoya koyma.
"@
