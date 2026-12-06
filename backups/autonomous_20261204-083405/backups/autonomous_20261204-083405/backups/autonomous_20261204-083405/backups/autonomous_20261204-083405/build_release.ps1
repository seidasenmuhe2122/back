$ErrorActionPreference = 'Stop'

function Fail([string]$Message) {
    Write-Error $Message
    exit 1
}

$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $projectRoot

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { Fail 'Flutter SDK is not installed or is not on PATH.' }
if (-not (Get-Command java -ErrorAction SilentlyContinue)) { Fail 'Java is not installed or is not on PATH.' }
if (-not (Test-Path 'android/app/google-services.json')) { Fail 'Missing android/app/google-services.json for the configured Firebase Android app.' }
if (-not (Test-Path 'android/key.properties')) { Fail 'Missing android/key.properties. Configure your existing private Play upload keystore locally; never upload it to chat or include it in source ZIPs.' }

$keyProps = Get-Content 'android/key.properties' -Raw
foreach ($key in @('storeFile', 'storePassword', 'keyAlias', 'keyPassword')) {
    if ($keyProps -notmatch "(?m)^\s*$key\s*=") { Fail "android/key.properties is missing $key." }
}
$storeMatch = [regex]::Match($keyProps, '(?m)^\s*storeFile\s*=\s*(.+?)\s*$')
if (-not $storeMatch.Success) { Fail 'Unable to read the keystore path from android/key.properties.' }
$storePath = $storeMatch.Groups[1].Value.Trim().Trim('"').Trim("'")
if (-not (Test-Path (Join-Path 'android' $storePath)) -and -not (Test-Path $storePath)) { Fail 'The configured signing keystore file does not exist.' }

$adsEnabled = ($env:VEN_APP_ADS_ENABLED -eq 'true')
$admobAppId = if ($env:ADMOB_APP_ID) { $env:ADMOB_APP_ID.Trim() } else { '' }
if ($adsEnabled -and $admobAppId -notmatch '^ca-app-pub-\d{16}~\d{10}$') {
    Fail 'When VEN_APP_ADS_ENABLED=true, set ADMOB_APP_ID to the production AdMob App ID.'
}

Write-Host '1/5 Flutter dependencies'
flutter pub get
if ($LASTEXITCODE -ne 0) { Fail 'flutter pub get failed.' }

Write-Host '2/5 Static analysis'
flutter analyze
if ($LASTEXITCODE -ne 0) { Fail 'flutter analyze failed. Fix all reported issues before release.' }

Write-Host '3/5 Automated tests'
flutter test
if ($LASTEXITCODE -ne 0) { Fail 'flutter test failed. Fix all failing tests before release.' }

$adsDefine = "--dart-define=VEN_APP_ADS_ENABLED=$($adsEnabled.ToString().ToLower())"
$appIdDefine = "--dart-define=ADMOB_APP_ID=$admobAppId"
Write-Host '4/5 Signed Android App Bundle'
flutter build appbundle --release $adsDefine $appIdDefine
if ($LASTEXITCODE -ne 0) { Fail 'Signed AAB build failed.' }

Write-Host '5/5 Signed APK'
flutter build apk --release $adsDefine $appIdDefine
if ($LASTEXITCODE -ne 0) { Fail 'Signed APK build failed.' }

$artifacts = @('build/app/outputs/bundle/release/app-release.aab', 'build/app/outputs/flutter-apk/app-release.apk')
foreach ($artifact in $artifacts) {
    if (-not (Test-Path $artifact)) { Fail "Expected release artifact not found: $artifact" }
    Get-FileHash $artifact -Algorithm SHA256 | Format-Table -AutoSize
}
Write-Host 'Release build completed. Verify the AAB upload certificate against the Play Console upload certificate before uploading.'
