<#
.SYNOPSIS
    Junction this repo's skills -- and the skills Codex shares with Claude from sibling
    repos -- into ~/.codex/skills so Codex can load them.

.DESCRIPTION
    Mirrors the discipline already used for Claude's skills: every entry under
    ~/.codex/skills is a DIRECTORY JUNCTION into a cloned repo, never a copy.

    A skill that travels as a copy rots. Two machines end up running quietly different
    versions of the same named skill, and nothing surfaces the divergence until one of
    them does the wrong thing. With junctions, `git pull` in this repo is the entire
    sync mechanism, and editing through the junction edits the repo -- though you should
    still edit the repo path directly so `git status` is where you expect it.

    Junctions need no elevation and no Developer Mode (unlike symlinks), and Codex's
    skills watcher follows them.

    Idempotent. An existing junction pointing at the right place is left alone. A REAL
    directory sitting where a junction belongs is never deleted -- that is a human's
    call, so the script reports it and moves on.

.PARAMETER SkillsRoot
    Where to create the junctions. Defaults to $CODEX_HOME\skills (~/.codex/skills).

.PARAMETER Prune
    Remove junctions under SkillsRoot that point into this repo -- or into one of the
    shared source roots below -- but no longer have a matching source directory (i.e. a
    skill was renamed or deleted upstream). Never touches junctions pointing elsewhere,
    and never touches real directories.

.EXAMPLE
    .\scripts\Link-CodexSkills.ps1
    .\scripts\Link-CodexSkills.ps1 -Prune -WhatIf
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string] $SkillsRoot,
    [switch] $Prune
)

$ErrorActionPreference = 'Stop'

$repoRoot   = Split-Path -Parent $PSScriptRoot
$sourceRoot = Join-Path $repoRoot 'skills'

if (-not (Test-Path -LiteralPath $sourceRoot)) {
    throw "No skills directory at '$sourceRoot'."
}

if ([string]::IsNullOrWhiteSpace($SkillsRoot)) {
    $codexHome = $env:CODEX_HOME
    if ([string]::IsNullOrWhiteSpace($codexHome)) { $codexHome = Join-Path $env:USERPROFILE '.codex' }
    $SkillsRoot = Join-Path $codexHome 'skills'
}

if (-not (Test-Path -LiteralPath $SkillsRoot)) {
    if ($PSCmdlet.ShouldProcess($SkillsRoot, 'Create skills root')) {
        New-Item -ItemType Directory -Path $SkillsRoot -Force | Out-Null
    }
}

function Get-LinkTarget {
    param([string] $Path)
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($null -eq $item) { return $null }
    if ($item.LinkType -eq 'Junction' -or $item.LinkType -eq 'SymbolicLink') {
        # PS 5.1 exposes Target as a collection.
        return @($item.Target)[0]
    }
    return $null
}

$sources = Get-ChildItem -LiteralPath $sourceRoot -Directory |
    Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md') }

if ($sources.Count -eq 0) {
    Write-Warning "No skills found under '$sourceRoot' (a skill is a directory containing SKILL.md)."
}

# --- Shared sources --------------------------------------------------------------
# Skills Codex SHARES with Claude, junctioned straight out of their own repos rather
# than copied (or restated) into this one. Repo skills-path -> the skill names to link
# from it. Only the named skills are linked -- a repo may carry skills that are not
# Codex's to load. The clone root is wherever THIS repo sits, so a machine that clones
# to somewhere other than c:\wp still resolves its siblings.
$cloneRoot = Split-Path -Parent $repoRoot
$sharedSources = @(
    @{
        Root   = Join-Path $cloneRoot 'wp-github-sop\.claude\skills'
        Skills = @('github-gitflow', 'create-github-issue', 'new-repo-bootstrap')
    }
)

$links = @()
foreach ($src in $sources) {
    $links += [pscustomobject]@{ Name = $src.Name; Source = $src.FullName }
}
foreach ($shared in $sharedSources) {
    if (-not (Test-Path -LiteralPath $shared.Root)) {
        Write-Warning ("Shared source root '{0}' not found -- clone that repo first. Its skills were NOT linked." -f $shared.Root)
        continue
    }
    foreach ($name in $shared.Skills) {
        $dir = Join-Path $shared.Root $name
        if (-not (Test-Path -LiteralPath (Join-Path $dir 'SKILL.md'))) {
            Write-Warning ("Shared skill '{0}' not found under '{1}' -- not linked." -f $name, $shared.Root)
            continue
        }
        $links += [pscustomobject]@{ Name = $name; Source = $dir }
    }
}

foreach ($src in $links) {
    $link = Join-Path $SkillsRoot $src.Name

    if (Test-Path -LiteralPath $link) {
        $target = Get-LinkTarget -Path $link
        if ($null -eq $target) {
            Write-Host ("[SKIP] {0} is a real directory, not a junction. Not touching it." -f $link) -ForegroundColor Yellow
            Write-Host ("       Move or delete it yourself, then re-run." -f $link) -ForegroundColor DarkGray
            continue
        }
        if ($target.TrimEnd('\') -ieq $src.Source.TrimEnd('\')) {
            Write-Host ("[ OK ] {0} -> {1}" -f $src.Name, $target)
            continue
        }
        if ($PSCmdlet.ShouldProcess($link, "Re-point junction to $($src.Source)")) {
            # Removing a junction removes the link, never the target's contents.
            & cmd.exe /c rmdir "`"$link`"" | Out-Null
            & cmd.exe /c mklink /J "`"$link`"" "`"$($src.Source)`"" | Out-Null
            Write-Host ("[MOVE] {0} re-pointed from {1}" -f $src.Name, $target) -ForegroundColor Cyan
        }
        continue
    }

    if ($PSCmdlet.ShouldProcess($link, "Junction to $($src.Source)")) {
        & cmd.exe /c mklink /J "`"$link`"" "`"$($src.Source)`"" | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "mklink failed for '$link' (exit $LASTEXITCODE)." }
        Write-Host ("[LINK] {0} -> {1}" -f $src.Name, $src.Source) -ForegroundColor Green
    }
}

if ($Prune) {
    # A junction is prunable when it points into a root this script owns -- this repo's
    # skills/ or one of the shared source roots -- and its source is no longer on the
    # link list (skill deleted or renamed upstream, or dropped from a shared list).
    # Junctions pointing anywhere else are never touched.
    $names      = $links | ForEach-Object { $_.Name }
    $ownedRoots = @($sourceRoot) + @($sharedSources | ForEach-Object { $_.Root })
    Get-ChildItem -LiteralPath $SkillsRoot -Directory -Force |
        Where-Object { $_.Name -notin $names } |
        ForEach-Object {
            $target = Get-LinkTarget -Path $_.FullName
            if ($null -eq $target) { return }
            $owned = $false
            foreach ($root in $ownedRoots) {
                # Separator-delimited descendant check, not a bare string prefix: a bare
                # prefix would classify '<repo>\skills-foreign\x' as under '<repo>\skills'
                # and prune a junction this script never owned.
                $rootPrefix = $root.TrimEnd('\') + '\'
                if ($target.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $owned = $true; break
                }
            }
            if ($owned) {
                if ($PSCmdlet.ShouldProcess($_.FullName, 'Prune stale junction')) {
                    & cmd.exe /c rmdir "`"$($_.FullName)`"" | Out-Null
                    Write-Host ("[PRUNE] {0} (source gone)" -f $_.Name) -ForegroundColor Magenta
                }
            }
        }
}

Write-Host ''
Write-Host 'Reminder: edit skills in the REPO, never through ~/.codex/skills.' -ForegroundColor DarkGray
