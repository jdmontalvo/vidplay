$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot "android-env.ps1")
$adb = $VidplayAdb
$appApk = Join-Path $root "app\build\outputs\apk\play\debug\app-play-debug.apk"
$testApk = Join-Path $root "app\build\outputs\apk\androidTest\play\debug\app-play-debug-androidTest.apk"

try {
    if (-not (Test-Path $adb)) { throw "No se encontró adb en $adb" }

    if (-not (Test-Path $appApk) -or -not (Test-Path $testApk)) {
        Write-Host "Compilando APKs de debug y de tests..."
        Push-Location $root
        try {
            & ".\gradlew.bat" :app:assemblePlayDebug :app:assemblePlayDebugAndroidTest --stacktrace
            if ($LASTEXITCODE -ne 0) { throw "La compilación de los APK de prueba falló." }
        }
        finally {
            Pop-Location
        }
    }

    $devices = & $adb devices
    if ($devices -notmatch "\sdevice\s*$") {
        throw "No hay dispositivo conectado y autorizado. Conecta el teléfono por USB."
    }

    & $adb install -r $appApk
    if ($LASTEXITCODE -ne 0) { throw "No se pudo instalar el APK debug." }

    & $adb install -r $testApk
    if ($LASTEXITCODE -ne 0) { throw "No se pudo instalar el APK de tests." }

    & $adb shell am instrument -w -r `
        -e class com.jdmontalvo.vidcofre.VaultKeyManagerTest `
        com.jdmontalvo.vidcofre.test/androidx.test.runner.AndroidJUnitRunner

    if ($LASTEXITCODE -ne 0) { throw "Los tests instrumentados fallaron." }
    Write-Host "Tests instrumentados completados."
}
finally {
    Restore-VidplayEnv $VidplayEnvBackup
}
