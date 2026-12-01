<#
.SYNOPSIS
    Publish this repo's global Codex contract to ~/.codex/AGENTS.md.

.DESCRIPTION
    `codex-home/AGENTS.md` in this repo is the source of truth for the instructions that
    bind Codex in EVERY repo on this machine. Codex reads it from $CODEX_HOME/AGENTS.md,
    so it has to be published there.

    Why a copy and not a junction, when every other shared thing here is a junction:
    Windows directory junctions cannot target a single file, and a file symlink needs
    Developer Mode or elevation. A hardlink would work but breaks the moment any editor
    saves via write-new-then-rename, which most do -- and it would break silently, which
    is the worst property a config file can have.

    So this is an explicit, verifiable copy: it records the source hash alongside the
    published file, and -Check tells you whether the machine has drifted from the repo.
    Run it after every `git pull` in this repo.

    THE SIZE GATE
    Codex truncates instruction files at `project_doc_max_bytes` (32,768 by default)
    with no warning of any kind -- the tail simply never reaches the model. A contract
    whose last section is the one that vanished is worse than no contract, so this
    script refuses to publish an oversized file rather than publishing a mutilated one.

.PARAMETER Check
    Report drift and exit non-zero if the published file differs from the repo. Writes
    nothing. Suitable for CI or a session-start hook.

.PARAMETER MaxBytes
    Truncation limit to enforce. Defaults to 32768, matching Codex's default. Raise it
    only if you have also raised `project_doc_max_bytes` in ~/.codex/config.toml.

.EXAMPLE
    .\scripts\Sync-CodexAgents.ps1
    .\scripts\Sync-CodexAgents.ps1 -Check
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch] $Check,
    [int]    $MaxBytes = 32768
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$source   = Join-Path $repoRoot 'codex-home\AGENTS.md'

if (-not (Test-Path -LiteralPath $source)) {
    throw "Source contract not found at '$source'."
}

$codexHome = $env:CODEX_HOME
if ([string]::IsNullOrWhiteSpace($codexHome)) { $codexHome = Join-Path $HOME '.codex' }
$target     = Join-Path $codexHome 'AGENTS.md'
$stampFile  = Join-Path $codexHome '.AGENTS.md.source-sha256'

$sourceItem = Get-Item -LiteralPath $source
$sourceHash = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash

Write-Host ("Source : {0} ({1} bytes)" -f $source, $sourceItem.Length)
Write-Host ("Target : {0}" -f $target)

# --- Size gate -------------------------------------------------------------------
if ($sourceItem.Length -gt $MaxBytes) {
    Write-Host ''
    Write-Host ("REFUSING TO PUBLISH: {0} bytes exceeds the {1}-byte limit." -f $sourceItem.Length, $MaxBytes) -ForegroundColor Red
    Write-Host 'Codex would silently drop everything past the limit. Move detail into a skill' -ForegroundColor Red
    Write-Host 'under skills/ and cite it from AGENTS.md instead of inlining it.' -ForegroundColor Red
    exit 1
}
Write-Host ("Size   : OK ({0} bytes / {1} limit, {2} headroom)" -f $sourceItem.Length, $MaxBytes, ($MaxBytes - $sourceItem.Length))

# --- Drift check -----------------------------------------------------------------
$published = $null
if (Test-Path -LiteralPath $target) {
    $published = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash
}

if ($published -eq $sourceHash) {
    Write-Host 'Status : in sync' -ForegroundColor Green
    exit 0
}

if ($Check) {
    if ($null -eq $published) {
        Write-Host 'Status : NOT PUBLISHED' -ForegroundColor Red
    } else {
        Write-Host 'Status : DRIFTED - the machine copy differs from the repo' -ForegroundColor Red
    }
    Write-Host 'Fix    : .\scripts\Sync-CodexAgents.ps1' -ForegroundColor Yellow
    exit 1
}

# --- Publish ----------------------------------------------------------------------
if (-not (Test-Path -LiteralPath $codexHome)) {
    throw "CODEX_HOME '$codexHome' does not exist. Install Codex first."
}

if ($null -ne $published) {
    $backup = Join-Path $codexHome ('AGENTS.md.bak-{0}' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    if ($PSCmdlet.ShouldProcess($target, "Back up to $backup")) {
        Copy-Item -LiteralPath $target -Destination $backup -Force
        Write-Host "Backed up existing -> $backup"
    }
}

if ($PSCmdlet.ShouldProcess($target, 'Publish AGENTS.md')) {
    Copy-Item -LiteralPath $source -Destination $target -Force
    Set-Content -LiteralPath $stampFile -Value $sourceHash -Encoding ascii
    Write-Host 'Status : PUBLISHED' -ForegroundColor Green
    Write-Host ("Hash   : {0}" -f $sourceHash)
}
