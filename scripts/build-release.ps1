param(
    [switch]$Apk,
    [int]$VersionCode = 0
)

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot "android-env.ps1")
$properties = Join-Path $root "keystore.properties"

if (-not (Test-Path $properties)) {
    throw "Falta keystore.properties. Ejecuta primero .\scripts\create-upload-keystore.ps1"
}

$task = if ($Apk) { ":app:assemblePlayRelease" } else { ":app:bundlePlayRelease" }
$gradleArgs = @($task)
if ($VersionCode -gt 0) { $gradleArgs += "-PversionCode=$VersionCode" }
$gradleArgs += "--stacktrace"

Push-Location $root
try {
    # Sin --no-daemon: el daemon de Gradle reutiliza la JVM y el cache entre builds.
    & ".\gradlew.bat" @gradleArgs
    if ($LASTEXITCODE -ne 0) { throw "La compilación release falló." }
}
finally {
    Pop-Location
    Restore-VidplayEnv $VidplayEnvBackup
}

if ($Apk) {
    $artifact = Join-Path $root "app\build\outputs\apk\play\release\app-play-release.apk"
} else {
    $artifact = Join-Path $root "app\build\outputs\bundle\playRelease\app-play-release.aab"
}
if (-not (Test-Path $artifact)) { throw "No se encontró el artefacto: $artifact" }
Write-Host "Artefacto release generado: $artifact"

$adsFile = Join-Path $root "ads.properties"
if (-not (Test-Path $adsFile)) {
    Write-Host ""
    Write-Host "AVISO: falta ads.properties. Este AAB compila con los anuncios DESACTIVADOS." -ForegroundColor Yellow
    Write-Host "Copia ads.properties.example a ads.properties, rellena tus IDs de AdMob y vuelve a compilar." -ForegroundColor Yellow
} else {
    # Solo cuentan las claves reales: los comentarios pueden mencionar los IDs
    # de prueba sin que el build los use.
    $adsText = (Get-Content $adsFile | Where-Object { $_ -notmatch "^\s*#" }) -join "`n"
    if ($adsText -match "3940256099942544") {
        Write-Host ""
        Write-Host "AVISO: ads.properties contiene los IDs de PRUEBA de Google." -ForegroundColor Yellow
        Write-Host "Este AAB solo sirve para Internal/Closed testing; no lo promociones a produccion." -ForegroundColor Yellow
    }
    if ($adsText -match "adTestMode\s*=\s*true") {
        Write-Host "AVISO: adTestMode=true; el tope de frecuencia esta desactivado en este build." -ForegroundColor Yellow
    }
    if ($adsText -match "adAnchorIndex\s*=\s*(?!6\b)\d+") {
        Write-Host "AVISO: adAnchorIndex distinto de 6; el anuncio no esta en la posicion de produccion." -ForegroundColor Yellow
    }
}
