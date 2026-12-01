#Requires -Version 5.1
<#
.SYNOPSIS
    Compila el Punto de Venta para Windows y genera el instalador (.exe).

.DESCRIPTION
    Pasos que ejecuta:
      1) Lee la version desde pubspec.yaml.
      2) flutter build windows --release  (salvo -SkipBuild).
      3) Copia las DLL de Visual C++ (copia local, sin admin) junto al .exe.
      4) Compila installer\setup.iss con Inno Setup 6.
      5) Muestra la ruta del instalador generado.

    No borra ni mueve datos del usuario. Solo escribe en build\ e installer\output\.

.PARAMETER SkipBuild
    No recompila con Flutter; reutiliza el build de release que ya exista.

.PARAMETER Clean
    Ejecuta 'flutter clean' antes de compilar.

.PARAMETER SkipVCRuntime
    No copia las DLL de Visual C++. Usalo solo si el equipo destino ya tiene el
    Redistributable de VC++ instalado.

.EXAMPLE
    .\build_installer.ps1

.EXAMPLE
    .\build_installer.ps1 -Clean

.EXAMPLE
    .\build_installer.ps1 -SkipBuild
#>
[CmdletBinding()]
param(
    [switch]$SkipBuild,
    [switch]$Clean,
    [switch]$SkipVCRuntime
)

$ErrorActionPreference = 'Stop'

function Write-Step($text) { Write-Host "`n==> $text" -ForegroundColor Cyan }
function Write-Ok($text)   { Write-Host "    $text" -ForegroundColor Green }
function Write-Warn($text) { Write-Host "    $text" -ForegroundColor Yellow }

$root       = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$pubspec    = Join-Path $root 'pubspec.yaml'
$releaseDir = Join-Path $root 'build\windows\x64\runner\Release'
$exeName    = 'PuntoDeVenta.exe'
$issPath    = Join-Path $root 'installer\setup.iss'
$outputDir  = Join-Path $root 'installer\output'

if (-not (Test-Path $pubspec)) { throw "No se encontro pubspec.yaml en $root" }
if (-not (Test-Path $issPath)) { throw "No se encontro $issPath" }

# --- 1. Version desde pubspec.yaml ---------------------------------------
Write-Step 'Leyendo la version de pubspec.yaml'
$match = Select-String -Path $pubspec -Pattern '^\s*version:\s*([^\s#]+)' | Select-Object -First 1
if (-not $match) { throw 'No se pudo leer "version:" de pubspec.yaml' }
$fullVersion = $match.Matches[0].Groups[1].Value.Trim()
$appVersion  = ($fullVersion -split '\+')[0]
Write-Ok "pubspec = $fullVersion  ->  AppVersion del instalador = $appVersion"

# --- 2. Build de release -------------------------------------------------
if ($Clean) {
    Write-Step 'flutter clean'
    & flutter clean
    if ($LASTEXITCODE -ne 0) { throw 'flutter clean fallo' }
}

if ($SkipBuild) {
    Write-Step 'Omitiendo flutter build (-SkipBuild)'
    if (-not (Test-Path (Join-Path $releaseDir $exeName))) {
        throw "No hay build previo en $releaseDir"
    }
} else {
    Write-Step 'flutter build windows --release'
    & flutter build windows --release
    if ($LASTEXITCODE -ne 0) { throw 'flutter build windows --release fallo' }
}

if (-not (Test-Path (Join-Path $releaseDir $exeName))) {
    throw "No se encontro $exeName en $releaseDir"
}
Write-Ok "Build de release listo: $releaseDir"

# --- 3. DLL de Visual C++ (copia local) ----------------------------------
if ($SkipVCRuntime) {
    Write-Step 'Omitiendo la copia de DLL de VC++ (-SkipVCRuntime)'
} else {
    Write-Step 'Copiando las DLL de Visual C++ junto al ejecutable'

    $candidates = @()
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (Test-Path $vswhere) {
        $installs = & $vswhere -latest -products * -property installationPath 2>$null
        foreach ($vs in $installs) {
            if (-not $vs) { continue }
            $paths = Get-ChildItem (Join-Path $vs 'VC\Redist\MSVC') -Directory -ErrorAction SilentlyContinue |
                     ForEach-Object { Get-ChildItem (Join-Path $_.FullName 'x64') -Directory -Filter 'Microsoft.VC*.CRT' -ErrorAction SilentlyContinue }
            $candidates += $paths
        }
    }
    foreach ($base in @("${env:ProgramFiles(x86)}\Microsoft Visual Studio", "$env:ProgramFiles\Microsoft Visual Studio")) {
        $candidates += Get-ChildItem (Join-Path $base '*\*\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT') -Directory -ErrorAction SilentlyContinue
    }

    $crtDir = $candidates | Where-Object { $_ } | Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $crtDir) {
        throw 'No se encontro la carpeta VC++ Redist (x64\Microsoft.VC*.CRT). Instala el "Desktop development with C++" de Visual Studio, o usa -SkipVCRuntime.'
    }

    Write-Ok "Origen: $($crtDir.FullName)"
    $vcDlls = 'vcruntime140.dll', 'vcruntime140_1.dll', 'msvcp140.dll', 'msvcp140_1.dll', 'msvcp140_2.dll'
    foreach ($dll in $vcDlls) {
        $src = Join-Path $crtDir.FullName $dll
        if (Test-Path $src) {
            Copy-Item $src $releaseDir -Force
            Write-Ok "copiada $dll"
        } else {
            Write-Warn "no encontrada: $dll"
        }
    }
}

# --- 4. Inno Setup (ISCC.exe) --------------------------------------------
Write-Step 'Localizando Inno Setup (ISCC.exe)'
$iscc = $env:INNO_SETUP_ISCC
if (-not $iscc -or -not (Test-Path $iscc)) {
    $iscc = $null
    $uniRoots = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
                'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
                'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    $inno = Get-ItemProperty $uniRoots -ErrorAction SilentlyContinue |
            Where-Object { $_.DisplayName -like 'Inno Setup*' -and $_.InstallLocation } |
            Select-Object -First 1
    if ($inno) {
        $cand = Join-Path $inno.InstallLocation 'ISCC.exe'
        if (Test-Path $cand) { $iscc = $cand }
    }
}
if (-not $iscc) {
    foreach ($p in @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
                     "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
                     "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe")) {
        if (Test-Path $p) { $iscc = $p; break }
    }
}
if (-not $iscc) {
    throw 'No se encontro ISCC.exe. Instala Inno Setup 6 o define la variable INNO_SETUP_ISCC con la ruta a ISCC.exe.'
}
Write-Ok "ISCC: $iscc"

# --- 5. Compilar el instalador -------------------------------------------
Write-Step 'Compilando el instalador'
& $iscc "/DMyAppVersion=$appVersion" $issPath
if ($LASTEXITCODE -ne 0) { throw "Inno Setup fallo con codigo $LASTEXITCODE" }

# --- 6. Resultado --------------------------------------------------------
Write-Step 'Listo'
$setup = Get-ChildItem (Join-Path $outputDir '*.exe') -ErrorAction SilentlyContinue |
         Sort-Object LastWriteTime -Descending | Select-Object -First 1
if ($setup) {
    $mb = [math]::Round($setup.Length / 1MB, 2)
    Write-Host "    Instalador: $($setup.FullName)  ($mb MB)" -ForegroundColor Green
} else {
    Write-Warn "No se encontro ningun instalador en $outputDir"
}
