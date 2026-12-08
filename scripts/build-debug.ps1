$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot "android-env.ps1")

Push-Location $root
try {
    & ".\gradlew.bat" :app:assemblePlayDebug --stacktrace
    if ($LASTEXITCODE -ne 0) { throw "La compilación falló." }
}
finally {
    Pop-Location
    Restore-VidplayEnv $VidplayEnvBackup
}

$apk = Join-Path $root "app\build\outputs\apk\play\debug\app-play-debug.apk"
if (-not (Test-Path $apk)) { throw "No se encontró el APK: $apk" }

Write-Host "APK generado: $apk"
