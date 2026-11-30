param(
    [ValidateSet('debug', 'profile', 'release')]
    [string]$Mode = 'release',
    [switch]$Offline
)

$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$tools = Join-Path $projectRoot '.tools'
$flutterRoot = Join-Path $tools 'flutter'
$flutter = Join-Path $flutterRoot 'bin\flutter.bat'
$javaRoot = Join-Path $tools 'jdk\jdk-17.0.21.1+2'
$androidSdk = Join-Path $tools 'android-sdk'

foreach ($requiredPath in @($flutter, (Join-Path $javaRoot 'bin\java.exe'), (Join-Path $androidSdk 'platform-tools\adb.exe'))) {
    if (!(Test-Path -LiteralPath $requiredPath)) {
        throw "Required local build tool not found: $requiredPath"
    }
}

$env:APPDATA = Join-Path $tools 'appdata'
$env:LOCALAPPDATA = Join-Path $tools 'local-appdata'
$env:PUB_CACHE = Join-Path $tools 'pub-cache'
$env:GRADLE_USER_HOME = Join-Path $tools 'gradle-cache'
$env:ANDROID_USER_HOME = Join-Path $tools 'android-user'
$env:ANDROID_SDK_ROOT = $androidSdk
$env:ANDROID_HOME = $androidSdk
$env:JAVA_HOME = $javaRoot
$env:Path = "$(Join-Path $flutterRoot 'bin');$(Join-Path $javaRoot 'bin');$(Join-Path $androidSdk 'platform-tools');$env:Path"

$unixSocketTmp = Join-Path $tools 'tmp'
New-Item -ItemType Directory -Path $unixSocketTmp -Force | Out-Null
$socketOption = "-Djdk.net.unixdomain.tmpdir=$unixSocketTmp"
if ($env:JAVA_TOOL_OPTIONS -notlike '*-Djdk.net.unixdomain.tmpdir=*') {
    $env:JAVA_TOOL_OPTIONS = (@($env:JAVA_TOOL_OPTIONS, $socketOption) | Where-Object { $_ }) -join ' '
}

Push-Location (Join-Path $projectRoot 'android')
try {
    $pubArgs = @('pub', 'get')
    if ($Offline) { $pubArgs += '--offline' }
    & $flutter @pubArgs
    if ($LASTEXITCODE -ne 0) { throw "Flutter pub get failed with exit code $LASTEXITCODE" }

    & $flutter 'build' 'apk' "--$Mode" '--no-pub'
    if ($LASTEXITCODE -ne 0) { throw "Flutter APK build failed with exit code $LASTEXITCODE" }
} finally {
    Pop-Location
}
