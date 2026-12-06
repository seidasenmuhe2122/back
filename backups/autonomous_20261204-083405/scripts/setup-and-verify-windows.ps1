[CmdletBinding()]
param(
    [switch]$SkipSdkInstall,
    [switch]$SkipAndroidSdkInstall,
    [switch]$SkipDjango,
    [switch]$SkipFirestoreRules,
    [switch]$SkipReleaseBuild
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$LogDir = Join-Path $ProjectRoot 'verification-output'
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$TranscriptPath = Join-Path $LogDir 'windows-verification-transcript.txt'
$Results = [System.Collections.Generic.List[object]]::new()

function Add-Result([string]$Name, [string]$Status, [string]$Details) {
    $Results.Add([pscustomobject]@{ Check = $Name; Status = $Status; Details = $Details })
    Write-Host ("[{0}] {1}: {2}" -f $Status, $Name, $Details) -ForegroundColor $(if ($Status -eq 'PASS') { 'Green' } elseif ($Status -eq 'BLOCKED') { 'Yellow' } else { 'Red' })
}

function Invoke-Check([string]$Name, [scriptblock]$Action) {
    Write-Host "`n===== $Name =====" -ForegroundColor Cyan
    try {
        & $Action
        if ($LASTEXITCODE -ne $null -and $LASTEXITCODE -ne 0) { throw "Exit code $LASTEXITCODE" }
        Add-Result $Name 'PASS' 'Command completed successfully.'
    } catch {
        Add-Result $Name 'FAIL' $_.Exception.Message
    }
}

function Require-Command([string]$Name, [string]$Hint) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "$Name is required but was not found. $Hint"
    }
}

Start-Transcript -Path $TranscriptPath -Append | Out-Null
try {
    Set-Location $ProjectRoot
    Write-Host "VEN APP toolchain bootstrap and verification" -ForegroundColor Cyan
    Write-Host "Project: $ProjectRoot"

    if (-not $SkipSdkInstall) {
        if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
            throw 'winget is unavailable. Install/update Microsoft App Installer, then rerun this script.'
        }
        if (-not (Get-Command java -ErrorAction SilentlyContinue)) {
            winget install --id EclipseAdoptium.Temurin.21.JDK --exact --accept-package-agreements --accept-source-agreements
        }
        if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
            winget install --id OpenJS.NodeJS.LTS --exact --accept-package-agreements --accept-source-agreements
        }
        if (-not (Get-Command py -ErrorAction SilentlyContinue)) {
            winget install --id Python.Python.3.13 --exact --accept-package-agreements --accept-source-agreements
        }
        # Refresh PATH after winget installs so this process can see newly installed tools.
        $env:Path = @(
            [Environment]::GetEnvironmentVariable('Path', 'Machine'),
            [Environment]::GetEnvironmentVariable('Path', 'User'),
            $env:Path
        ) -join ';'
        if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
            $FlutterHome = Join-Path $env:LOCALAPPDATA 'Programs\flutter'
            $FlutterZip = Join-Path $env:TEMP 'venapp-flutter-stable.zip'
            $ReleaseJson = Invoke-RestMethod 'https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json'
            $Release = $ReleaseJson.releases | Where-Object { $_.channel -eq 'stable' -and $_.archive -like '*.zip' } | Select-Object -First 1
            if (-not $Release) { throw 'Could not identify the official stable Flutter SDK archive.' }
            $FlutterUrl = "https://storage.googleapis.com/flutter_infra_release/releases/$($Release.archive)"
            Write-Host "Downloading Flutter $($Release.version) from the official Flutter archive..."
            Invoke-WebRequest -Uri $FlutterUrl -OutFile $FlutterZip
            if ($Release.sha256) {
                $ActualHash = (Get-FileHash $FlutterZip -Algorithm SHA256).Hash.ToLowerInvariant()
                if ($ActualHash -ne $Release.sha256.ToLowerInvariant()) { throw 'Flutter SDK SHA-256 verification failed.' }
            }
            $ExtractRoot = Join-Path $env:TEMP 'venapp-flutter-extract'
            Remove-Item $ExtractRoot -Recurse -Force -ErrorAction SilentlyContinue
            Expand-Archive -Path $FlutterZip -DestinationPath $ExtractRoot -Force
            New-Item -ItemType Directory -Force -Path (Split-Path $FlutterHome -Parent) | Out-Null
            Remove-Item $FlutterHome -Recurse -Force -ErrorAction SilentlyContinue
            Move-Item (Join-Path $ExtractRoot 'flutter') $FlutterHome
            $env:Path = "$FlutterHome\bin;$env:Path"
            [Environment]::SetEnvironmentVariable('Path', "$FlutterHome\bin;" + [Environment]::GetEnvironmentVariable('Path', 'User'), 'User')
        }
        if (-not (Get-Command firebase -ErrorAction SilentlyContinue)) {
            npm install --global firebase-tools
            if ($LASTEXITCODE -ne 0) { throw 'Firebase CLI installation failed.' }
            $env:Path = @(
                [Environment]::GetEnvironmentVariable('Path', 'Machine'),
                [Environment]::GetEnvironmentVariable('Path', 'User'),
                $env:Path
            ) -join ';'
        }
    }

    Require-Command 'java' 'Install JDK 21.'
    Require-Command 'node' 'Install Node.js LTS.'
    Require-Command 'npm' 'Install Node.js LTS.'
    Require-Command 'flutter' 'Install Flutter stable and add flutter\bin to PATH.'
    Require-Command 'firebase' 'Run npm install --global firebase-tools.'

    if (-not $SkipAndroidSdkInstall) {
        $SdkRoot = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
        New-Item -ItemType Directory -Force -Path $SdkRoot | Out-Null
        $SdkManager = Get-ChildItem (Join-Path $SdkRoot 'cmdline-tools') -Filter sdkmanager.bat -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $SdkManager) {
            $CmdlineZip = Join-Path $env:TEMP 'venapp-android-commandlinetools.zip'
            $CmdlineUrl = 'https://dl.google.com/android/repository/commandlinetools-win-13114758_latest.zip'
            Invoke-WebRequest -Uri $CmdlineUrl -OutFile $CmdlineZip
            $TempTools = Join-Path $env:TEMP 'venapp-android-tools'
            Remove-Item $TempTools -Recurse -Force -ErrorAction SilentlyContinue
            Expand-Archive -Path $CmdlineZip -DestinationPath $TempTools -Force
            $Latest = Join-Path $SdkRoot 'cmdline-tools\latest'
            New-Item -ItemType Directory -Force -Path $Latest | Out-Null
            Copy-Item (Join-Path $TempTools 'cmdline-tools\*') $Latest -Recurse -Force
            $SdkManager = Join-Path $Latest 'bin\sdkmanager.bat'
        }
        $env:ANDROID_HOME = $SdkRoot
        $env:ANDROID_SDK_ROOT = $SdkRoot
        $env:Path = "$SdkRoot\platform-tools;$SdkRoot\cmdline-tools\latest\bin;$env:Path"
        & $SdkManager --sdk_root=$SdkRoot 'platform-tools' 'platforms;android-36' 'build-tools;36.0.0' 'ndk;28.2.13676358'
        if ($LASTEXITCODE -ne 0) { throw 'Android SDK package installation failed.' }
        1..100 | ForEach-Object { 'y' } | & $SdkManager --sdk_root=$SdkRoot --licenses | Out-Null
        [Environment]::SetEnvironmentVariable('ANDROID_HOME', $SdkRoot, 'User')
        [Environment]::SetEnvironmentVariable('ANDROID_SDK_ROOT', $SdkRoot, 'User')
    }

    Invoke-Check 'Flutter SDK and Dart version' { flutter --version }
    Invoke-Check 'Flutter doctor' { flutter doctor -v }
    Invoke-Check 'Flutter dependency resolution' { flutter pub get }
    Invoke-Check 'Dart formatting check' { dart format --output=none --set-exit-if-changed lib test }
    Invoke-Check 'Flutter static analysis' { flutter analyze }
    Invoke-Check 'Complete Flutter unit/widget test suite' { flutter test --reporter expanded }

    if (-not $SkipDjango) {
        $Python = $null
        foreach ($Version in @('3.13', '3.12')) {
            & py -$Version --version 2>$null
            if ($LASTEXITCODE -eq 0) { $Python = "py -$Version"; break }
        }
        if (-not $Python) { throw 'Python 3.12+ is required. Install Python 3.12 or 3.13.' }
        if (-not (Test-Path '.venv\Scripts\python.exe')) { Invoke-Expression "$Python -m venv .venv" }
        $VenvPython = Join-Path $ProjectRoot '.venv\Scripts\python.exe'
        Invoke-Check 'Install Django/runtime dependencies' { & $VenvPython -m pip install --upgrade pip; if ($LASTEXITCODE -ne 0) { throw 'pip upgrade failed' }; & $VenvPython -m pip install -r requirements.txt }
        Invoke-Check 'Django runtime system checks' { & $VenvPython manage.py check }
        Invoke-Check 'Django complete test suite' { & $VenvPython manage.py test --verbosity 2 }
        Invoke-Check 'Django migration drift check' { & $VenvPython manage.py makemigrations --check --dry-run }
    }

    if (-not $SkipFirestoreRules) {
        Push-Location (Join-Path $ProjectRoot 'firestore-tests')
        try {
            Invoke-Check 'Install Firestore rules test dependencies' { npm install }
            Invoke-Check 'Firestore Security Rules Emulator suite' { firebase emulators:exec --project ven-app-eefd2 --only firestore 'npm test' }
        } finally { Pop-Location }
    }

    if (-not $SkipReleaseBuild) {
        $SigningFile = Join-Path $ProjectRoot 'android\key.properties'
        if (Test-Path $SigningFile) {
            Invoke-Check 'Signed Android APK release build' { flutter build apk --release }
            Invoke-Check 'Signed Android App Bundle release build' { flutter build appbundle --release }
        } else {
            Add-Result 'Signed APK/AAB' 'BLOCKED' 'android/key.properties and the owner-controlled upload keystore are not present. Copy them locally; never send them in chat or include them in the ZIP.'
            Invoke-Check 'Android debug APK build' { flutter build apk --debug }
        }
    }

    $Results | Format-Table -AutoSize | Out-String -Width 220 | Tee-Object -FilePath (Join-Path $LogDir 'verification-summary.txt')
    $Failed = @($Results | Where-Object { $_.Status -eq 'FAIL' }).Count
    $Blocked = @($Results | Where-Object { $_.Status -eq 'BLOCKED' }).Count
    Write-Host "`nResults: $(@($Results | Where-Object Status -eq 'PASS').Count) PASS, $Failed FAIL, $Blocked BLOCKED"
    Write-Host "Logs: $LogDir"
    if ($Failed -gt 0) { exit 1 }
} finally {
    Stop-Transcript | Out-Null
}
