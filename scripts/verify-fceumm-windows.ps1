$ErrorActionPreference = "Stop"
$ScriptDir = $PSScriptRoot
$Root = (Resolve-Path (Join-Path $ScriptDir "..")).Path
$CoreSrc = if ($env:OUT_DIR) { $env:OUT_DIR } else { Join-Path $Root "dist\windows-x86_64" }
$receipt = Join-Path $CoreSrc "licenses\fceumm"
if ((Get-FileHash (Join-Path $ScriptDir "build-fceumm.sh")).Hash -ne (Get-FileHash (Join-Path $receipt "build-fceumm.sh")).Hash) {
    throw "Stale FCEUmm build. Run build-cores-windows.ps1 -Filter fceumm"
}
if ((Get-FileHash (Join-Path $Root "probes\fceumm-state-probe.c")).Hash -ne (Get-FileHash (Join-Path $receipt "fceumm-state-probe.c")).Hash) {
    throw "Stale FCEUmm probe. Run build-cores-windows.ps1 -Filter fceumm"
}
$expected = (Get-Content -Raw (Join-Path $receipt "core.sha256")).Trim()
if ((Get-FileHash (Join-Path $CoreSrc "fceumm_libretro.dll")).Hash -ne $expected) {
    throw "FCEUmm binary does not match its probe receipt"
}

$sourceHash = (Get-Content (Join-Path $receipt "build.txt"))[1]
if ((Get-FileHash (Join-Path $receipt "source.tgz")).Hash -ne $sourceHash) {
    throw "FCEUmm source bundle checksum mismatch"
}
