# Entorno Android local para VidCofre.
#
# Este archivo se "dot-sourcea" desde los scripts de compilación. Configura
# JAVA_HOME, ANDROID_HOME y PATH SOLO dentro del proceso de PowerShell que
# ejecuta la compilación; no modifica las variables del usuario ni del sistema.
# Así el resto de aplicaciones del equipo siguen usando su Java habitual.

$ErrorActionPreference = "Stop"

$VidplayAndroidRoot = "C:\Android"
$VidplayJdk = Join-Path $VidplayAndroidRoot "jdk-17"
$VidplaySdk = Join-Path $VidplayAndroidRoot "sdk"

$VidplayJavac = Join-Path $VidplayJdk "bin\javac.exe"
$VidplayAndroidJar = Join-Path $VidplaySdk "platforms\android-36\android.jar"

if (-not (Test-Path $VidplayJavac)) {
    throw "No se encontró el JDK 17 en $VidplayJdk. Ejecuta primero .\scripts\setup-android.ps1"
}
if (-not (Test-Path $VidplayAndroidJar)) {
    throw "No se encontró Android SDK 36 en $VidplaySdk. Ejecuta primero .\scripts\setup-android.ps1"
}

# Guarda el estado original para que los scripts puedan restaurarlo al terminar.
$VidplayEnvBackup = @{
    JAVA_HOME = $env:JAVA_HOME
    ANDROID_HOME = $env:ANDROID_HOME
    ANDROID_SDK_ROOT = $env:ANDROID_SDK_ROOT
    Path = $env:Path
}

function Restore-VidplayEnv {
    param([hashtable]$Backup)

    foreach ($name in @("JAVA_HOME", "ANDROID_HOME", "ANDROID_SDK_ROOT")) {
        $value = $Backup[$name]
        if ($null -eq $value) {
            Remove-Item "Env:$name" -ErrorAction SilentlyContinue
        } else {
            Set-Item "Env:$name" $value
        }
    }
    $env:Path = $Backup["Path"]
}

$env:JAVA_HOME = $VidplayJdk
$env:ANDROID_HOME = $VidplaySdk
$env:ANDROID_SDK_ROOT = $VidplaySdk
$env:Path = "$VidplayJdk\bin;$VidplaySdk\platform-tools;$env:Path"

$VidplayAdb = Join-Path $VidplaySdk "platform-tools\adb.exe"
