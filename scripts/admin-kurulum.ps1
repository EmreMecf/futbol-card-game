# Yönetim paneli kurulumu (069) — tek seferlik, Windows PowerShell.
#
# Çalıştır:  powershell -ExecutionPolicy Bypass -File scripts\admin-kurulum.ps1
#
# Gizli değerler (veritabanı adresi, ADMIN_SECRET_KEY, panel parolası) ekrana
# yazılmaz, dosyaya kaydedilmez; iş bitince ortam değişkenleri silinir.
# Ön koşul: Render → veritabanı → Networking'de bu bilgisayarın IP'si izinli.

$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..\server')

function Read-Gizli([string]$soru) {
  $s = Read-Host $soru -AsSecureString
  $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
  try { return [Runtime.InteropServices.Marshal]::PtrToStringAuto($b) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}

Write-Host '== 1/4 Dart paketleri' -ForegroundColor Cyan
dart pub get | Out-Null

Write-Host ''
Write-Host '== 2/4 ADMIN_SECRET_KEY' -ForegroundColor Cyan
Write-Host 'Render''a daha önce ADMIN_SECRET_KEY eklediysen aynı değeri yapıştır.'
Write-Host 'Eklemediysen boş bırakıp Enter''a bas: yeni anahtar üretilir.'
$anahtar = Read-Gizli 'ADMIN_SECRET_KEY'
if ([string]::IsNullOrWhiteSpace($anahtar)) {
  $bayt = New-Object byte[] 32
  [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bayt)
  $anahtar = [Convert]::ToBase64String($bayt)
  Set-Clipboard -Value $anahtar
  Write-Host ''
  Write-Host 'Yeni anahtar PANOYA KOPYALANDI (ekranda gösterilmez).' -ForegroundColor Yellow
  Write-Host 'Şimdi: Render → futbol-card-api → Environment → Add Environment Variable'
  Write-Host '  Key: ADMIN_SECRET_KEY    Value: Ctrl+V    → Save'
  Write-Host 'Ayrıca şifre yöneticine kaydet (kaybolursa bu betiği yeniden çalıştırırsın).'
  Read-Host 'Render''a ekleyip kaydedince Enter''a bas'
  Set-Clipboard -Value ' '
}

Write-Host ''
Write-Host '== 3/4 Veritabanı' -ForegroundColor Cyan
Write-Host 'Render → futbol-card-prod-db → Connect → External Database URL → kopyala simgesi.'
$url = Read-Gizli 'External Database URL (yapıştır)'
$m = [regex]::Match($url.Trim(), '^postgres(?:ql)?://([^:]+):([^@]+)@([^:/]+)(?::(\d+))?/([^?]+)')
if (-not $m.Success) { throw 'Adres tanınmadı. External Database URL''i (postgresql://... ile başlayan) yapıştır.' }
if ($m.Groups[3].Value -notmatch '\.') { throw 'Bu iç (Internal) adres. External Database URL gerekli; önce Networking''de IP izni ver.' }

$env:ENVIRONMENT = 'production'
$env:DB_USER = [Uri]::UnescapeDataString($m.Groups[1].Value)
$env:DB_PASSWORD = [Uri]::UnescapeDataString($m.Groups[2].Value)
$env:DB_HOST = $m.Groups[3].Value
$env:DB_PORT = $(if ($m.Groups[4].Success) { $m.Groups[4].Value } else { '5432' })
$env:DB_NAME = $m.Groups[5].Value
$env:ADMIN_SECRET_KEY = $anahtar
$url = $null

try {
  Write-Host ''
  Write-Host '== 4/4 Yönetici hesabı' -ForegroundColor Cyan
  $oyuncu = Read-Host 'Oyundaki kullanıcı adın'
  $giris = Read-Host 'Panel giriş adı (ör. emre)'
  Write-Host 'Şimdi panel parolası sorulacak (en az 12 karakter, oyun parolandan farklı).'
  dart run bin/admin_setup.dart $oyuncu $giris owner
  if ($LASTEXITCODE -ne 0) { throw "Kurulum başarısız (kod $LASTEXITCODE)." }
  Write-Host ''
  Write-Host 'Yukarıdaki "Anahtar:" değerini doğrulama uygulamasına ekle; bir daha gösterilmez.' -ForegroundColor Yellow
  Write-Host 'Sonra: https://api.futbolcardarena.com/admin'
  Write-Host 'Unutma: Render → veritabanı → Networking''deki IP kuralını sil.'
}
finally {
  Remove-Item Env:DB_PASSWORD, Env:ADMIN_SECRET_KEY, Env:DB_HOST, Env:DB_USER, Env:DB_NAME, Env:DB_PORT, Env:ENVIRONMENT -ErrorAction SilentlyContinue
  $anahtar = $null
}
