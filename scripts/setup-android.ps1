# Instala un entorno Android nativo y portable en C:\Android.
#
# - JDK 17 (Temurin) en C:\Android\jdk-17
# - Android cmdline-tools en C:\Android\sdk\cmdline-tools\latest
# - platform-tools, platforms;android-36 y build-tools 35.0.0/36.0.0
#
# No modifica JAVA_HOME, ANDROID_HOME ni el PATH del usuario o del sistema.
# Los scripts de compilación configuran esas variables solo en su propio
# proceso (ver android-env.ps1). Tampoco hace falta ejecutarlo como admin.
#
# Uso:
#   .\scripts\setup-android.ps1
#   .\scripts\setup-android.ps1 -AndroidRoot "D:\Android"

param(
    [string]$AndroidRoot = "C:\Android"
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$root = Split-Path -Parent $PSScriptRoot
$jdkDir = Join-Path $AndroidRoot "jdk-17"
$sdkDir = Join-Path $AndroidRoot "sdk"
$sdkManager = Join-Path $sdkDir "cmdline-tools\latest\bin\sdkmanager.bat"
$tmpRoot = Join-Path $env:TEMP "vidplay-android-setup"

New-Item -ItemType Directory -Force -Path $tmpRoot | Out-Null

function Download-File {
    param([string]$Uri, [string]$OutFile)
    if (Test-Path $OutFile) { return }
    Write-Host "Descargando $Uri"
    Invoke-WebRequest -Uri $Uri -OutFile $OutFile -UseBasicParsing
}

function Expand-Zip {
    param([string]$Zip, [string]$Destination)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($Zip, $Destination)
}

function Clear-Directory {
    param([string]$Path)
    if (Test-Path $Path) { Remove-Item $Path -Recurse -Force }
}

# ---------------------------------------------------------------------------
# JDK 17
# ---------------------------------------------------------------------------
$javac = Join-Path $jdkDir "bin\javac.exe"
if (-not (Test-Path $javac)) {
    $jdkZip = Join-Path $tmpRoot "temurin17.zip"
    Download-File `
        -Uri "https://api.adoptium.net/v3/binary/latest/17/ga/windows/x64/jdk/hotspot/normal/eclipse" `
        -OutFile $jdkZip

    $extract = Join-Path $tmpRoot "jdk-extract"
    Clear-Directory $extract
    New-Item -ItemType Directory -Path $extract | Out-Null
    Write-Host "Extrayendo JDK 17..."
    Expand-Zip -Zip $jdkZip -Destination $extract

    $inner = Get-ChildItem $extract -Directory | Select-Object -First 1
    if (-not $inner -or -not (Test-Path (Join-Path $inner.FullName "bin\javac.exe"))) {
        throw "El ZIP del JDK no tiene la estructura esperada."
    }

    Clear-Directory $jdkDir
    Move-Item $inner.FullName $jdkDir
    Clear-Directory $extract
}

Write-Host ""
Write-Host "JDK 17: $jdkDir"
& (Join-Path $jdkDir "bin\java.exe") -version

# ---------------------------------------------------------------------------
# Android cmdline-tools
# ---------------------------------------------------------------------------
# Se usa la cmdline-tools clásica (sin el delegado "Android CLI" de la 24.0).
# El aviso de "SDK XML v4" es benigno: los paquetes fijados aquí se instalan igual.
if (-not (Test-Path $sdkManager)) {
    $toolsZip = Join-Path $tmpRoot "commandlinetools.zip"
    Download-File `
        -Uri "https://dl.google.com/android/repository/commandlinetools-win-11076708_latest.zip" `
        -OutFile $toolsZip

    $extract = Join-Path $tmpRoot "cmdline-extract"
    Clear-Directory $extract
    New-Item -ItemType Directory -Path $extract | Out-Null
    Write-Host "Extrayendo Android cmdline-tools..."
    Expand-Zip -Zip $toolsZip -Destination $extract

    $source = Join-Path $extract "cmdline-tools"
    if (-not (Test-Path (Join-Path $source "bin\sdkmanager.bat"))) {
        throw "El ZIP de cmdline-tools no tiene la estructura esperada."
    }

    New-Item -ItemType Directory -Force -Path (Join-Path $sdkDir "cmdline-tools") | Out-Null
    $latest = Join-Path $sdkDir "cmdline-tools\latest"
    Clear-Directory $latest
    Move-Item $source $latest
    Clear-Directory $extract
}

# sdkmanager necesita Java 17. Los cambios se restauran al terminar para no
# dejar JAVA_HOME/ANDROID_HOME modificados en la sesión de PowerShell.
$savedEnv = @{
    JAVA_HOME = $env:JAVA_HOME
    ANDROID_HOME = $env:ANDROID_HOME
    ANDROID_SDK_ROOT = $env:ANDROID_SDK_ROOT
    Path = $env:Path
}

$sdkExit = 0
try {
    $env:JAVA_HOME = $jdkDir
    $env:ANDROID_HOME = $sdkDir
    $env:ANDROID_SDK_ROOT = $sdkDir
    $env:Path = "$jdkDir\bin;$sdkDir\platform-tools;$env:Path"

    Write-Host ""
    Write-Host "Aceptando licencias del SDK..."
    1..100 | ForEach-Object { "y" } | & $sdkManager "--sdk_root=$sdkDir" --licenses | Out-Null

    Write-Host "Instalando platform-tools, android-36 y build-tools 35.0.0/36.0.0..."
    & $sdkManager "--sdk_root=$sdkDir" `
        "platform-tools" `
        "platforms;android-36" `
        "build-tools;35.0.0" `
        "build-tools;36.0.0"
    $sdkExit = $LASTEXITCODE
}
finally {
    foreach ($name in @("JAVA_HOME", "ANDROID_HOME", "ANDROID_SDK_ROOT")) {
        $value = $savedEnv[$name]
        if ($null -eq $value) {
            Remove-Item "Env:$name" -ErrorAction SilentlyContinue
        } else {
            Set-Item "Env:$name" $value
        }
    }
    $env:Path = $savedEnv["Path"]
}

if ($sdkExit -ne 0) {
    throw "sdkmanager falló con código $sdkExit."
}

$androidJar = Join-Path $sdkDir "platforms\android-36\android.jar"
$aapt2 = Join-Path $sdkDir "build-tools\36.0.0\aapt2.exe"
$aapt2Legacy = Join-Path $sdkDir "build-tools\35.0.0\aapt2.exe"
if (-not (Test-Path $androidJar)) { throw "No se instaló platforms;android-36." }
if (-not (Test-Path $aapt2)) { throw "No se instaló build-tools;36.0.0." }
if (-not (Test-Path $aapt2Legacy)) { throw "No se instaló build-tools;35.0.0." }

# ---------------------------------------------------------------------------
# local.properties (ignorado por Git)
# ---------------------------------------------------------------------------
$localProperties = Join-Path $root "local.properties"
$escapedSdk = $sdkDir.Replace("\", "\\").Replace(":", "\:")
if (-not (Test-Path $localProperties)) {
    "sdk.dir=$escapedSdk" | Set-Content -Path $localProperties -Encoding Ascii
    Write-Host "Creado local.properties -> $sdkDir"
} else {
    Write-Host "local.properties ya existe; no se modifica."
}

Write-Host ""
Write-Host "Entorno Android listo."
Write-Host "  JDK: $jdkDir"
Write-Host "  SDK: $sdkDir"
Write-Host ""
Write-Host "No se han tocado las variables de entorno del sistema."
Write-Host "Los scripts de compilación configuran JAVA_HOME y ANDROID_HOME solo"
Write-Host "mientras se ejecutan."
Write-Host ""
Write-Host "Siguiente paso: .\scripts\build-debug.ps1"
