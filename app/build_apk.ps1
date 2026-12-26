# Builds the release APK for Android phones (arm64).
# Output: build\app\outputs\flutter-apk\app-release.apk
# The first build is slow (Gradle/NDK/OpenCV); later builds reuse the caches.
# Override FLUTTER_BIN, JAVA_HOME, or ANDROID_HOME if the tools live elsewhere.

$ErrorActionPreference = "Stop"

$flutter = if ($env:FLUTTER_BIN) { $env:FLUTTER_BIN } else { "C:\src\flutter\bin\flutter.bat" }
$javaHome = if ($env:JAVA_HOME -and (Test-Path -LiteralPath (Join-Path $env:JAVA_HOME "bin\java.exe"))) { $env:JAVA_HOME } else { "C:\Program Files\Android\Android Studio\jbr" }
$androidSdk = if ($env:ANDROID_HOME -and (Test-Path -LiteralPath $env:ANDROID_HOME)) { $env:ANDROID_HOME } else { "C:\Users\mahmoud\AppData\Local\Android\Sdk" }

if (-not (Test-Path -LiteralPath $flutter)) { throw "Flutter not found at $flutter. Set FLUTTER_BIN." }
if (-not (Test-Path -LiteralPath (Join-Path $javaHome "bin\java.exe"))) { throw "Java not found at $javaHome. Set JAVA_HOME." }
if (-not (Test-Path -LiteralPath $androidSdk)) { throw "Android SDK not found at $androidSdk. Set ANDROID_HOME." }

$env:JAVA_HOME = $javaHome
$env:ANDROID_HOME = $androidSdk
$env:ANDROID_SDK_ROOT = $androidSdk

Set-Location -LiteralPath $PSScriptRoot
& $flutter build apk --release --target-platform android-arm64
if ($LASTEXITCODE -ne 0) { throw "Flutter build failed with exit code $LASTEXITCODE." }

$apk = Join-Path $PSScriptRoot "build\app\outputs\flutter-apk\app-release.apk"
if (Test-Path -LiteralPath $apk) {
    $size = [Math]::Round((Get-Item -LiteralPath $apk).Length / 1MB, 1)
    Write-Output "Built $apk ($size MB)"
}
