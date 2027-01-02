<#
.SYNOPSIS
Builds or fetches all 26 RetroBox Libretro cores (28 platforms) for Windows x86_64
from RetroBoxCore submodules and reviewed Buildbot locks into dist/windows-x86_64/.
#>
[CmdletBinding()]
param(
    [string]$Filter = "all",
    [switch]$FetchBuildbot,
    [switch]$BuildCitraVulkan,
    [switch]$BuildVita3k,
    [switch]$BuildCemu,
    [switch]$SkipJre,
    [switch]$CleanBuildDirs
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$Root      = (Resolve-Path (Join-Path $ScriptDir "..")).Path
$BuildRoot = Join-Path $Root "build\windows"
$OutDir    = if ($env:OUT_DIR) { $env:OUT_DIR } else { Join-Path $Root "dist\windows-x86_64" }
$JreOut    = Join-Path $OutDir "jre"
$ShouldClean = $CleanBuildDirs -or ($env:CLEAN_CORE_BUILD_DIRS -eq "1")

New-Item -ItemType Directory -Force -Path $BuildRoot, $OutDir | Out-Null

$GenesisPlusGxRev = if ($env:GENESIS_PLUS_GX_REV) { $env:GENESIS_PLUS_GX_REV } else { "5d0164bc3f6795c84bc1f0035554743d14604acc" }
$RuffleRev   = if ($env:RUFFLE_REV)   { $env:RUFFLE_REV }   else { "e7a2498f8791ad286e3772cf199814b1722bb75f" }
$FreeJ2meRev = if ($env:FREEJ2ME_REV) { $env:FREEJ2ME_REV } else { "eb4ac87e9a0b212ba701691eb67ee4892b2b1173" }
$Vita3kRev   = if ($env:VITA3K_REV)   { $env:VITA3K_REV }   else { "ce7eba3f2e15b0d300730075f2b0acb16af9495f" }
$CemuRev     = if ($env:CEMU_REV)     { $env:CEMU_REV }     else { "4276022ee50d1164c0c224b99d7dc9b1bca268cd" }
$PpssppRev   = if ($env:PPSSPP_REV)   { $env:PPSSPP_REV }   else { "7b4ddb426bbe9e287bb7f19b0cfaebb4ea0d41d8" }

function Invoke-Retry {
    param(
        [scriptblock]$Action,
        [string]$Label = "operation",
        [int]$MaxAttempts = 4
    )
    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        try {
            & $Action
            return
        } catch {
            if ($attempt -ge $MaxAttempts) { throw }
            $delay = $attempt * 5
            Write-Warning "$Label failed (attempt $attempt/$MaxAttempts): $($_.Exception.Message). Retrying in ${delay}s..."
            Start-Sleep -Seconds $delay
        }
    }
}

function Stage-Submodule {
    param(
        [string]$Name,
        [switch]$Recursive
    )
    $subDir = Join-Path $Root "cores\$Name"
    $dstDir = Join-Path $BuildRoot $Name
    $syncArgs = @($Name)
    if ($Recursive) { $syncArgs += "--recursive" }
    $hasGit = (Test-Path (Join-Path $subDir ".git"))
    if (-not $hasGit -or $Recursive) {
        Invoke-Retry -Label "sync submodule $Name" -Action {
            & git -C $Root submodule sync -- "cores/$Name" | Out-Null
            if ($Recursive) {
                & git -C $Root submodule update --init --recursive --depth=1 -- "cores/$Name" | Out-Host
                if ($LASTEXITCODE -ne 0) {
                    & git -C $Root submodule update --init --recursive -- "cores/$Name" | Out-Host
                }
            } else {
                & git -C $Root submodule update --init --depth=1 -- "cores/$Name" | Out-Host
            }
            if ($LASTEXITCODE -ne 0) { throw "submodule update failed for $Name" }
        }
    }
    if (Test-Path $dstDir) { Remove-Item -Recurse -Force $dstDir }
    New-Item -ItemType Directory -Force -Path $dstDir | Out-Null
    & robocopy $subDir $dstDir /E /XF .git /XD .git build-win build-windows-ninja /NFL /NDL /NJH /NJS /NC /NS | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "robocopy staging failed for $Name ($LASTEXITCODE)" }
    return $dstDir
}

function Invoke-PatchFile([string]$WorkDir, [string]$PatchFile) {
    if (-not (Test-Path $PatchFile)) { throw "Missing patch: $PatchFile" }
    $relative = [IO.Path]::GetRelativePath($Root, $WorkDir).Replace('\', '/')
    & git -C $Root apply --ignore-space-change "--directory=$relative" $PatchFile
    if ($LASTEXITCODE -ne 0) { throw "patch failed: $PatchFile" }
}

$FreeJ2mePatch = Join-Path $Root "patches\freej2me\freej2me-hide-dock.patch"
if (Test-Path $FreeJ2mePatch) {
    $patchBody = Get-Content -Raw $FreeJ2mePatch
    if ($patchBody -notmatch "#ifdef __APPLE__") {
        throw "Refusing to build FreeJ2ME for Windows: freej2me-hide-dock.patch must guard UIElement with #ifdef __APPLE__"
    }
}

$BuildbotCores = @(
    "melonds_libretro.dll",
    "gambatte_libretro.dll",
    "mgba_libretro.dll",
    "snes9x_libretro.dll",
    "mednafen_pce_libretro.dll",
    "fbneo_libretro.dll",
    "mame2003_plus_libretro.dll",
    "pcsx_rearmed_libretro.dll",
    "ppsspp_libretro.dll",
    "citra_libretro.dll",
    "mednafen_wswan_libretro.dll",
    "mednafen_ngp_libretro.dll",
    "mednafen_pcfx_libretro.dll",
    "mednafen_saturn_libretro.dll",
    "stella2014_libretro.dll",
    "mupen64plus_next_libretro.dll",
    "parallel_dc_libretro.dll",
    "picodrive_libretro.dll",
    "dolphin_libretro.dll",
    "pcsx2_libretro.dll"
)

if ($Filter -in @("all", "fceumm", "fceumm_libretro.dll")) {
    $bash = if ($env:RETROBOX_MSYS_BASH) { $env:RETROBOX_MSYS_BASH } else { "C:\msys64\usr\bin\bash.exe" }
    if (-not (Test-Path $bash)) { throw "FCEUmm requires MSYS2 MINGW64" }
    Push-Location $Root
    try {
        $licOut = Join-Path $OutDir "licenses"
        & $bash -c "export PATH=/mingw64/bin:/usr/bin:`$PATH; unset CC; bash scripts/build-fceumm.sh windows `"$($OutDir -replace '\\','/')`" `"$($licOut -replace '\\','/')`""
        if ($LASTEXITCODE -ne 0) { throw "FCEUmm build or state probe failed" }
    } finally {
        Pop-Location
    }
    if ($Filter -ne "all") { return }
}

if ($FetchBuildbot) {
    Write-Host "[cores-win] Verifying pinned x86_64 cores from Libretro buildbot -> $OutDir"
    foreach ($dll in $BuildbotCores) {
        if ($Filter -ne "all" -and ($dll -notlike "*$Filter*")) { continue }
        if ($BuildCitraVulkan -and $dll -eq "citra_libretro.dll") { continue }
        & python (Join-Path $ScriptDir "core_inputs.py") $dll $OutDir
        if ($LASTEXITCODE -ne 0) { throw "Core verification failed: $dll" }
        Write-Host "  + $dll"
    }
}

if ($BuildCitraVulkan -and ($Filter -eq "all" -or $Filter -eq "citra")) {
    $citraDir = Stage-Submodule -Name "citra" -Recursive
    Set-Content -Path (Join-Path $citraDir "GIT-COMMIT") -Value "ffd1281b76c0bc1ef3f71c711eed8f2a2b8d1ad3" -Encoding Ascii
    Set-Content -Path (Join-Path $citraDir "GIT-TAG") -Value "ffd1281b7" -Encoding Ascii
    Push-Location $citraDir
    try {
        foreach ($p in @("macos-vulkan","queue","validation","savestate","devicelost","d16rg8","swshaders","reload3ds","resscale","hwasync","syncpresent","android-resize")) {
            Invoke-PatchFile $citraDir (Join-Path $Root "patches\citra\citra-libretro-$p.patch")
        }
        $cmakeArgs = @(
            "-S", ".", "-B", "build-win",
            "-DCMAKE_POLICY_VERSION_MINIMUM=3.5", "-DCMAKE_BUILD_TYPE=Release",
            "-DENABLE_LIBRETRO=ON", "-DENABLE_QT=OFF", "-DENABLE_SDL2=OFF",
            "-DENABLE_WEB_SERVICE=OFF", "-DENABLE_SCRIPTING=OFF",
            "-DENABLE_OPENAL=OFF", "-DENABLE_LIBUSB=OFF", "-DENABLE_CUBEB=OFF",
            "-DENABLE_TESTS=OFF", "-DENABLE_OPT=OFF"
        )
        if (Get-Command ninja.exe -ErrorAction SilentlyContinue) {
            $cmakeArgs += @("-G", "Ninja")
        }
        & cmake @cmakeArgs
        if ($LASTEXITCODE -ne 0) { throw "cmake configure citra_libretro failed" }
        & cmake --build build-win --config Release --target citra_libretro --parallel
        if ($LASTEXITCODE -ne 0) { throw "cmake build citra_libretro failed" }
        $builtDll = Get-ChildItem -Path "build-win" -Recurse -Filter "citra_libretro.dll" | Select-Object -First 1
        if (-not $builtDll) { throw "citra_libretro.dll missing after build" }
        Copy-Item -Force $builtDll.FullName (Join-Path $OutDir "citra_libretro.dll")
    } finally { Pop-Location }
    if ($ShouldClean) { Remove-Item -Recurse -Force $citraDir -ErrorAction SilentlyContinue }
}

if ($Filter -eq "all" -or $Filter -eq "genesis_plus_gx") {
    $gpgxDir = Stage-Submodule -Name "genesis_plus_gx"
    Invoke-PatchFile $gpgxDir (Join-Path $Root "patches\genesis_plus_gx\genesis-plus-gx-sms-gg-tile-cache.patch")
    Push-Location $gpgxDir
    $prevPath = $env:Path
    $prevMsystem = $env:MSYSTEM
    $prevChere = $env:CHERE_INVOKING
    $prevMsysPathType = $env:MSYS2_PATH_TYPE
    try {
        $jobs = (Get-CimInstance Win32_ComputerSystem).NumberOfLogicalProcessors
        $msysBash = "C:\msys64\usr\bin\bash.exe"
        $shortRev = $GenesisPlusGxRev.Substring(0, 7)
        if ((Test-Path $msysBash) -and (Test-Path "C:\msys64\mingw64\bin\gcc.exe")) {
            $env:MSYSTEM = "MINGW64"
            $env:CHERE_INVOKING = "1"
            $env:MSYS2_PATH_TYPE = "minimal"
            & $msysBash -lc "export PATH=/mingw64/bin:/usr/bin:`$PATH; unset CC CXX CFLAGS CXXFLAGS LDFLAGS INCLUDE LIB; make -f Makefile.libretro platform=win 'GIT_VERSION=`" $shortRev`"' -j$jobs"
            if ($LASTEXITCODE -ne 0) { throw "genesis_plus_gx MSYS2 MINGW64 make build failed with $LASTEXITCODE" }
        } else {
            $makeCmd = (Get-Command make.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source
            if (-not $makeCmd) { throw "MSYS2 bash/make.exe not found; genesis_plus_gx requires MSYS2 MINGW64 toolchain." }
            if (Test-Path "C:\msys64\mingw64\bin\gcc.exe") { $env:Path = "C:\msys64\mingw64\bin;C:\msys64\usr\bin;$env:Path" }
            & $makeCmd "-f" "Makefile.libretro" "platform=win" "-j$jobs"
            if ($LASTEXITCODE -ne 0) { throw "genesis_plus_gx make build failed with $LASTEXITCODE" }
        }
        Copy-Item -Force "genesis_plus_gx_libretro.dll" (Join-Path $OutDir "genesis_plus_gx_libretro.dll")
        Write-Host "  + genesis_plus_gx_libretro.dll"
    } finally {
        $env:Path = $prevPath
        if ($null -ne $prevMsystem) { $env:MSYSTEM = $prevMsystem } else { Remove-Item Env:\MSYSTEM -ErrorAction SilentlyContinue }
        if ($null -ne $prevChere) { $env:CHERE_INVOKING = $prevChere } else { Remove-Item Env:\CHERE_INVOKING -ErrorAction SilentlyContinue }
        if ($null -ne $prevMsysPathType) { $env:MSYS2_PATH_TYPE = $prevMsysPathType } else { Remove-Item Env:\MSYS2_PATH_TYPE -ErrorAction SilentlyContinue }
        Pop-Location
    }
    if ($ShouldClean) { Remove-Item -Recurse -Force $gpgxDir -ErrorAction SilentlyContinue }
}

if ($Filter -eq "all" -or $Filter -eq "ruffle") {
    $ruffleDir = Stage-Submodule -Name "ruffle" -Recursive
    Invoke-PatchFile $ruffleDir (Join-Path $Root "patches\ruffle\ruffle-libretro-wgpu-core-vulkan.patch")
    Invoke-PatchFile $ruffleDir (Join-Path $Root "patches\ruffle\ruffle-libretro-navigator.patch")
    Invoke-PatchFile $ruffleDir (Join-Path $Root "patches\ruffle\ruffle-libretro-audio.patch")
    Push-Location $ruffleDir
    $prevRustflags = $env:RUSTFLAGS
    $prevVcpkgRoot = $env:VCPKG_ROOT
    $prevVcpkgCache = $env:VCPKG_DEFAULT_BINARY_CACHE
    $prevPath = $env:Path
    $prevMsystem = $env:MSYSTEM
    try {
        $env:RUSTFLAGS = ""
        Remove-Item Env:\VCPKG_ROOT -ErrorAction SilentlyContinue
        Remove-Item Env:\VCPKG_DEFAULT_BINARY_CACHE -ErrorAction SilentlyContinue
        Remove-Item Env:\MSYSTEM -ErrorAction SilentlyContinue
        $env:Path = (($env:Path -split ';') | Where-Object { $_ -and $_ -notlike "*\msys64\*" -and $_ -notlike "*\Strawberry\c\*" }) -join ';'
        Invoke-Retry -Label "cargo build ruffle_libretro" -Action {
            cargo build --release -p ruffle_libretro
            if ($LASTEXITCODE -ne 0) { throw "cargo build ruffle_libretro failed with $LASTEXITCODE" }
        }
        Copy-Item -Force "target\release\ruffle_libretro.dll" (Join-Path $OutDir "ruffle_libretro.dll")
    } finally {
        $env:Path = $prevPath
        if ($null -ne $prevMsystem) { $env:MSYSTEM = $prevMsystem } else { Remove-Item Env:\MSYSTEM -ErrorAction SilentlyContinue }
        if ($null -ne $prevRustflags) { $env:RUSTFLAGS = $prevRustflags } else { Remove-Item Env:\RUSTFLAGS -ErrorAction SilentlyContinue }
        if ($null -ne $prevVcpkgRoot) { $env:VCPKG_ROOT = $prevVcpkgRoot }
        if ($null -ne $prevVcpkgCache) { $env:VCPKG_DEFAULT_BINARY_CACHE = $prevVcpkgCache }
        Pop-Location
    }
    if ($ShouldClean) { Remove-Item -Recurse -Force $ruffleDir -ErrorAction SilentlyContinue }
}

if ($Filter -eq "all" -or $Filter -eq "freej2me") {
    $j2meDir = Stage-Submodule -Name "freej2me"
    Invoke-PatchFile $j2meDir (Join-Path $Root "patches\freej2me\freej2me-jdk9-compat.patch")
    Invoke-PatchFile $j2meDir (Join-Path $Root "patches\freej2me\freej2me-hide-dock.patch")
    $prevPath = $env:Path
    try {
        if (Test-Path "C:\msys64\mingw64\bin\gcc.exe") {
            $env:Path = "C:\msys64\mingw64\bin;C:\msys64\usr\bin;$env:Path"
        }
        $mingwMake = $null
        if (Test-Path "C:\msys64\mingw64\bin\mingw32-make.exe") {
            $mingwMake = "C:\msys64\mingw64\bin\mingw32-make.exe"
        } elseif (Test-Path "C:\msys64\usr\bin\make.exe") {
            $mingwMake = "C:\msys64\usr\bin\make.exe"
        } else {
            $mingwMake = (Get-Command mingw32-make.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source
        }
        if (-not $mingwMake) {
            throw "mingw32-make.exe / MSYS2 make.exe not found; install MSYS2 MinGW64"
        }
        & $mingwMake -C (Join-Path $j2meDir "src\libretro") "platform=win" "CC=gcc -std=gnu17" "CXX=g++" "LDFLAGS=-static -lm"
        if ($LASTEXITCODE -ne 0) { throw "freej2me native DLL build failed with $LASTEXITCODE" }
        Copy-Item -Force (Join-Path $j2meDir "src\libretro\freej2me_libretro.dll") (Join-Path $OutDir "freej2me_libretro.dll")

        $antCmd = (Get-Command ant -ErrorAction SilentlyContinue | Select-Object -First 1).Source
        if ($antCmd) {
            Push-Location $j2meDir
            try {
                & $antCmd
                if ($LASTEXITCODE -ne 0) { throw "ant freej2me-lr.jar build failed with $LASTEXITCODE" }
                $jarPath = Join-Path $j2meDir "build\freej2me-lr.jar"
                if (-not (Test-Path $jarPath)) { throw "freej2me-lr.jar missing after ant build" }
                Copy-Item -Force $jarPath (Join-Path $OutDir "freej2me-lr.jar")
            } finally { Pop-Location }
        } else {
            Write-Warning "ant not found; skipped freej2me-lr.jar build."
        }
    } finally { $env:Path = $prevPath }
    if ($ShouldClean) { Remove-Item -Recurse -Force $j2meDir -ErrorAction SilentlyContinue }
}

if ($Filter -eq "vita3k" -or ($BuildVita3k -and $Filter -eq "all")) {
    $vita3kDir = Stage-Submodule -Name "vita3k" -Recursive
    python "$ScriptDir/stage-vita-ffmpeg.py" $vita3kDir
    if ($LASTEXITCODE -ne 0) { throw "Cannot resolve Vita3K FFmpeg revision" }
    Push-Location $vita3kDir
    $prevPath = $env:Path
    $prevMsystem = $env:MSYSTEM
    try {
        Remove-Item Env:\MSYSTEM -ErrorAction SilentlyContinue
        $env:Path = (($env:Path -split ';') | Where-Object { $_ -and $_ -notlike "*\msys64\*" -and $_ -notlike "*\Strawberry\c\*" }) -join ';'
        if (Test-Path "C:\Program Files\NASM\nasm.exe") {
            $env:Path = "C:\Program Files\NASM;$env:Path"
        }
        if (Test-Path "C:\Strawberry\perl\bin\perl.exe") {
            $env:Path = "C:\Strawberry\perl\bin;$env:Path"
        }
        if (-not (Get-Command nasm.exe -ErrorAction SilentlyContinue)) {
            throw "nasm.exe not found in PATH; install NASM for Vita3K static OpenSSL."
        }
        $vcpkgRoot = if ($env:VCPKG_ROOT) { $env:VCPKG_ROOT } elseif ($env:VCPKG_INSTALLATION_ROOT) { $env:VCPKG_INSTALLATION_ROOT } elseif (Test-Path "C:\vcpkg") { "C:\vcpkg" } else { "" }
        if ($vcpkgRoot -and (Test-Path (Join-Path $vcpkgRoot ".git")) -and (Test-Path "vcpkg.json")) {
            $vcpkgJson = Get-Content -Raw "vcpkg.json" | ConvertFrom-Json
            $baseline = $vcpkgJson.'builtin-baseline'
            if ($baseline) {
                & git -C $vcpkgRoot cat-file -e "$baseline^{commit}" 2>$null
                if ($LASTEXITCODE -ne 0) {
                    Invoke-Retry -Label "git fetch vcpkg baseline" -Action {
                        & git -C $vcpkgRoot fetch --depth=1 origin $baseline
                        if ($LASTEXITCODE -ne 0) {
                            & git -C $vcpkgRoot fetch origin
                            if ($LASTEXITCODE -ne 0) { throw "vcpkg baseline fetch failed" }
                        }
                    }
                }
            }
        }
        $cmakeArgs = @("--preset", "windows-ninja", "-DBUILD_LIBRETRO=ON")
        if ($env:VITA3K_USE_LTO -ne "1") {
            $cmakeArgs += "-DUSE_LTO=NEVER"
        }
        if ($vcpkgRoot) {
            $toolchain = Join-Path $vcpkgRoot "scripts\buildsystems\vcpkg.cmake"
            if (Test-Path $toolchain) {
                $cmakeArgs += @("-DCMAKE_TOOLCHAIN_FILE=$toolchain", "-DVCPKG_TARGET_TRIPLET=x64-windows-static-md")
            }
        }
        $perlExe = (Get-Command perl.exe -ErrorAction SilentlyContinue | Where-Object { $_.Source -notlike "*\Git\*" -and $_.Source -notlike "*\msys64\*" } | Select-Object -First 1).Source
        if (-not $perlExe -and (Test-Path "C:\Strawberry\perl\bin\perl.exe")) { $perlExe = "C:\Strawberry\perl\bin\perl.exe" }
        if ($perlExe) { $cmakeArgs += "-DPERL_EXECUTABLE=$perlExe" }
        Invoke-Retry -Label "cmake configure vita3k_libretro" -Action {
            & cmake @cmakeArgs
            if ($LASTEXITCODE -ne 0) { throw "cmake configure vita3k_libretro failed ($LASTEXITCODE)" }
        }
        $vita3kJobs = if ($env:VITA3K_JOBS) { $env:VITA3K_JOBS } else { [Math]::Min(4, [Math]::Max(1, (Get-CimInstance Win32_ComputerSystem).NumberOfLogicalProcessors)) }
        & cmake --build build\windows-ninja --config Release --target vita3k_libretro --parallel $vita3kJobs
        if ($LASTEXITCODE -ne 0) { throw "cmake build vita3k_libretro failed" }
        $builtDll = Get-ChildItem -Path "build\windows-ninja" -Recurse -Filter "vita3k_libretro.dll" | Select-Object -First 1
        if (-not $builtDll) { throw "vita3k_libretro.dll missing after build" }
        Copy-Item -Force $builtDll.FullName (Join-Path $OutDir "vita3k_libretro.dll")
        Write-Host "  + vita3k_libretro.dll"
    } finally {
        $env:Path = $prevPath
        if ($null -ne $prevMsystem) { $env:MSYSTEM = $prevMsystem } else { Remove-Item Env:\MSYSTEM -ErrorAction SilentlyContinue }
        Pop-Location
    }
    if ($ShouldClean) { Remove-Item -Recurse -Force $vita3kDir -ErrorAction SilentlyContinue }
}

if ($Filter -eq "cemu" -or ($BuildCemu -and $Filter -eq "all")) {
    $cemuDir = Stage-Submodule -Name "cemu" -Recursive
    Push-Location $cemuDir
    $prevPath = $env:Path
    $prevMsystem = $env:MSYSTEM
    $prevChere = $env:CHERE_INVOKING
    $prevMsysPathType = $env:MSYS2_PATH_TYPE
    try {
        Invoke-PatchFile $cemuDir (Join-Path $Root "patches\cemu\cemu-libretro-04-addon-titles.patch")
        Invoke-PatchFile $cemuDir (Join-Path $Root "patches\cemu\cemu-libretro-06-runtime-mods.patch")
        Invoke-PatchFile $cemuDir (Join-Path $Root "patches\cemu\cemu-libretro-07-shader-warmup.patch")
        $jobs = (Get-CimInstance Win32_ComputerSystem).NumberOfLogicalProcessors
        $msysBash = "C:\msys64\usr\bin\bash.exe"
        if ((Test-Path $msysBash) -and (Test-Path "C:\msys64\mingw64\bin\gcc.exe")) {
            $env:MSYSTEM = "MINGW64"
            $env:CHERE_INVOKING = "1"
            $env:MSYS2_PATH_TYPE = "minimal"
            & $msysBash -lc "export PATH=/mingw64/bin:/usr/bin:`$PATH; unset CC CXX CFLAGS CXXFLAGS LDFLAGS INCLUDE LIB; make platform=win -j$jobs"
            if ($LASTEXITCODE -ne 0) { throw "parallel-gx2 MSYS2 MINGW64 make build failed with $LASTEXITCODE" }
        } else {
            $makeCmd = (Get-Command make.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source
            if (-not $makeCmd) { throw "MSYS2 bash/make.exe not found; parallel-gx2 requires MSYS2 MINGW64 toolchain." }
            if (Test-Path "C:\msys64\mingw64\bin\gcc.exe") { $env:Path = "C:\msys64\mingw64\bin;C:\msys64\usr\bin;$env:Path" }
            & $makeCmd "platform=win" "-j$jobs"
            if ($LASTEXITCODE -ne 0) { throw "parallel-gx2 make build failed with $LASTEXITCODE" }
        }
        $builtDll = Get-ChildItem -Path "." -Depth 1 -File | Where-Object { $_.Name -in @("parallel_gx2_libretro.dll", "cemu_libretro.dll") } | Select-Object -First 1
        if (-not $builtDll) { throw "parallel_gx2_libretro.dll missing after build" }
        Copy-Item -Force $builtDll.FullName (Join-Path $OutDir "cemu_libretro.dll")
        Write-Host "  + cemu_libretro.dll"
    } finally {
        $env:Path = $prevPath
        if ($null -ne $prevMsystem) { $env:MSYSTEM = $prevMsystem } else { Remove-Item Env:\MSYSTEM -ErrorAction SilentlyContinue }
        if ($null -ne $prevChere) { $env:CHERE_INVOKING = $prevChere } else { Remove-Item Env:\CHERE_INVOKING -ErrorAction SilentlyContinue }
        if ($null -ne $prevMsysPathType) { $env:MSYS2_PATH_TYPE = $prevMsysPathType } else { Remove-Item Env:\MSYS2_PATH_TYPE -ErrorAction SilentlyContinue }
        Pop-Location
    }
    if ($ShouldClean) { Remove-Item -Recurse -Force $cemuDir -ErrorAction SilentlyContinue }
}

$PpssppAssetsOut = Join-Path $OutDir "PPSSPP\assets"
if (-not (Test-Path $PpssppAssetsOut)) {
    $ppssppSub = Join-Path $Root "cores\ppsspp"
    if (-not (Test-Path (Join-Path $ppssppSub "assets"))) {
        & git -C $Root submodule update --init --depth=1 -- "cores/ppsspp" | Out-Host
    }
    New-Item -ItemType Directory -Force -Path (Join-Path $OutDir "PPSSPP") | Out-Null
    Copy-Item -Recurse -Force (Join-Path $ppssppSub "assets") $PpssppAssetsOut
}

if (-not $SkipJre) {
    $javaHome = $env:JAVA_HOME
    $jlink = if ($javaHome) { Join-Path $javaHome "bin\jlink.exe" } else { (Get-Command jlink.exe -ErrorAction SilentlyContinue).Source }
    if ($jlink -and (Test-Path $jlink)) {
        Write-Host "[cores-win] Building trimmed JRE with jlink -> $JreOut"
        if (Test-Path $JreOut) { Remove-Item -Recurse -Force $JreOut }
        & $jlink `
            --add-modules java.base,java.desktop,java.logging,java.naming `
            --strip-debug --no-man-pages --no-header-files --compress=zip-6 `
            --output $JreOut
        if ($LASTEXITCODE -ne 0) { throw "jlink failed with exit $LASTEXITCODE" }
    } else {
        Write-Warning "jlink.exe not found; set JAVA_HOME to JDK 17+ to bundle trimmed JRE."
    }
}

if ($Filter -eq "all") {
    $expectedList = $BuildbotCores + @("fceumm_libretro.dll", "genesis_plus_gx_libretro.dll", "ruffle_libretro.dll", "freej2me_libretro.dll")
    if ($BuildVita3k) { $expectedList += "vita3k_libretro.dll" }
    if ($BuildCemu) { $expectedList += "cemu_libretro.dll" }
    $missingCores = @()
    foreach ($dll in $expectedList) {
        if (-not (Test-Path (Join-Path $OutDir $dll))) { $missingCores += $dll }
    }
    if ($missingCores.Count -gt 0) {
        throw "Missing expected Windows core(s): $($missingCores -join ', ')"
    }
    Write-Host "[cores-win] Verified $($expectedList.Count) Windows core(s) under $OutDir"
}

$LicOut = Join-Path $OutDir "licenses"
if (Test-Path $LicOut) {
    Get-ChildItem -LiteralPath $LicOut -Force | Where-Object { $_.Name -ne "fceumm" } | Remove-Item -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $LicOut | Out-Null
$RootLicense = Join-Path $Root "LICENSE"
if (Test-Path $RootLicense) { Copy-Item -Force $RootLicense (Join-Path $LicOut "RetroBox-LICENSE") }
$ThirdParty = Join-Path $Root "THIRD_PARTY.md"
if (Test-Path $ThirdParty) { Copy-Item -Force $ThirdParty (Join-Path $LicOut "THIRD_PARTY.md") }
$FreeBiosReadme = Join-Path $Root "assets\freebios\README.txt"
if (Test-Path $FreeBiosReadme) { Copy-Item -Force $FreeBiosReadme (Join-Path $LicOut "freebios-README.txt") }
foreach ($repo in Get-ChildItem -Path (Join-Path $Root "cores") -Directory -ErrorAction SilentlyContinue) {
    $files = Get-ChildItem -Path $repo.FullName -Depth 2 -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^(LICENSE|COPYING)' }
    foreach ($lf in $files) {
        $dstDir = Join-Path $LicOut $repo.Name
        New-Item -ItemType Directory -Force -Path $dstDir | Out-Null
        Copy-Item -Force $lf.FullName (Join-Path $dstDir $lf.Name)
    }
}
Set-Content -Path (Join-Path $LicOut "CORES-PROVENANCE.txt") -Encoding Ascii -Value @"
RetroBox Windows x86_64 core provenance (26 cores / 28 platforms, managed by RetroBoxCore):
- FCEUmm: libretro/libretro-fceumm (see fceumm/build.txt and source.tgz)
- Genesis Plus GX: https://github.com/libretro/Genesis-Plus-GX (+ patches/genesis_plus_gx/genesis-plus-gx-sms-gg-tile-cache.patch)
- Buildbot cores pinned by manifests/core-inputs-v1.json: https://buildbot.libretro.com/nightly/windows/x86_64/latest/
- Citra fork base: https://github.com/libretro/citra @ ffd1281b76c0bc1ef3f71c711eed8f2a2b8d1ad3
  Patches: patches/citra/citra-libretro-{macos-vulkan,queue,validation,savestate,devicelost,d16rg8,swshaders,reload3ds,resscale,hwasync,syncpresent,android-resize}.patch
- Ruffle: https://github.com/JesseTG/ruffle_libretro (+ patches/ruffle/ruffle-libretro-{wgpu-core-vulkan,navigator,audio}.patch)
- FreeJ2ME: https://github.com/hex007/freej2me (+ patches/freej2me/freej2me-{jdk9-compat,hide-dock}.patch)
- Vita3K (PS Vita): https://github.com/WizzardSK/vita3k-libretro (branch libretro)
- ParaLLEl GX2 / Cemu (Wii U): https://github.com/libretro/parallel-gx2 (branch libretro, MSYS2 MINGW64)
  Patches: patches/cemu/cemu-libretro-{04-addon-titles,06-runtime-mods,07-shader-warmup}.patch
"@

$AllowedSystemDlls = @(
    "kernel32.dll", "user32.dll", "gdi32.dll", "advapi32.dll", "shell32.dll",
    "ole32.dll", "oleaut32.dll", "ws2_32.dll", "wsock32.dll", "winmm.dll", "opengl32.dll",
    "d3d9.dll", "d3d11.dll", "d3d12.dll", "d3dcompiler_47.dll", "dxgi.dll",
    "dwmapi.dll", "vulkan-1.dll", "imm32.dll", "comdlg32.dll", "version.dll",
    "setupapi.dll", "cfgmgr32.dll", "bcrypt.dll", "crypt32.dll", "wintrust.dll", "shlwapi.dll",
    "iphlpapi.dll", "userenv.dll", "dbghelp.dll", "psapi.dll", "rpcrt4.dll",
    "secur32.dll", "winhttp.dll", "powrprof.dll", "avrt.dll", "dsound.dll",
    "xinput1_4.dll", "xinput1_3.dll", "xinput9_1_0.dll", "mf.dll", "mfplat.dll",
    "mfreadwrite.dll", "mfuuid.dll", "ntdll.dll", "usp10.dll", "uxtheme.dll",
    "ksuser.dll", "netapi32.dll", "ucrtbase.dll", "msvcrt.dll", "vcruntime140.dll",
    "vcruntime140_1.dll", "msvcp140.dll", "api-ms-win-*", "ext-ms-*"
)
$dumpbin = (Get-Command dumpbin.exe -ErrorAction SilentlyContinue).Source
if ($dumpbin) {
    foreach ($dll in Get-ChildItem -Path $OutDir -Filter "*.dll" -ErrorAction SilentlyContinue) {
        $deps = & $dumpbin /NOLOGO /DEPENDENTS $dll.FullName | Select-String -Pattern "^\s+([A-Za-z0-9_.\-]+\.dll)\s*$"
        foreach ($m in $deps) {
            $dep = $m.Matches[0].Groups[1].Value.ToLowerInvariant()
            $ok = $false
            foreach ($pat in $AllowedSystemDlls) {
                if ($dep -like $pat) { $ok = $true; break }
            }
            $isOsSystem32 = Test-Path (Join-Path $env:SystemRoot "System32\$dep")
            if ($dep -like "libstdc++*" -or $dep -like "libgcc_s*" -or $dep -like "libwinpthread*") {
                $isOsSystem32 = $false
            }
            if (-not $ok -and -not $isOsSystem32 -and -not (Test-Path (Join-Path $OutDir $dep))) {
                throw "Core $($dll.Name) has disallowed unbundled runtime dependency: $dep"
            }
        }
    }
    Write-Host "[cores-win] DLL dependency audit passed."
}
