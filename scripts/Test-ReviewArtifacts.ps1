<#
.SYNOPSIS
    Validate a code-review run folder against the handoff contract. Exits non-zero on any
    violation.

.DESCRIPTION
    The handoff between Codex and Claude is a small set of files in one run folder, and they
    are the only thing that crosses between two models that share no session. A schema nobody
    runs is just more prose, so this script is the executable half of `schemas/`.

    `codex-verdicts.json` is checked only when it exists: a first-pass review has nothing to
    verify yet, and a run folder without one is valid. When it IS there, the rules that matter
    most are the ones no single-file schema can state -- that a verdict names a finding that
    was really raised, at a severity that really blocks, against a disposition that was really
    claimed -- so those are cross-file checks below rather than schema keywords.

    It reads the JSON Schema files themselves rather than restating their rules, because two
    copies of one contract drift and the copy nearer the work wins. Implemented here is the
    subset those schemas actually use: type, required, properties, items, enum, const,
    pattern, minimum, minLength, minItems, additionalProperties:false, allOf, anyOf,
    if/then, and one custom `format`, iso8601-instant (any other format is an annotation and
    is ignored, as JSON Schema 2020-12 specifies).

    What it deliberately does NOT check is anything about the review's quality. A finding can
    satisfy every rule here and still be worthless. The schema's job is to stop the failure
    that is invisible -- a consumer's filter matching nothing because one side wrote
    `severity: "high"` and the other expected `P1`.

    It requires PowerShell 7.5 or later, and refuses to run on Windows PowerShell 5.1 on
    purpose. 5.1 would PASS the example run -- but for the wrong reason: its ConvertFrom-Json
    leaves ISO-8601 strings alone, while pwsh 7's coerces them to [datetime] unless told not
    to (#37). A validator whose verdict depends on which shell launched it is worse than one
    that always fails, so there is one supported edition, and it is the one that needs the
    fix.

.PARAMETER RunFolder
    The run folder to validate, e.g. .code-review-runs/v3.1.2-20260831-1420.

.PARAMETER SchemaDir
    Where the schemas live. Defaults to `schemas/` beside this script's repo root.

.PARAMETER RequireResponse
    Also require claude-review-response.json. Off by default, because between the review and
    the response there is a legitimate window where it does not exist yet.

.PARAMETER SelfTest
    Run this script against built-in fixtures instead of a run folder, and assert the verdict
    each one must get. It exists for the aggregate checks: a rule that says a contradictory
    findings.json must FAIL cannot be demonstrated by any real run folder, because a real one
    is not supposed to contain the contradiction. Fixtures are written to a temporary folder
    and removed afterwards; nothing in the repository is touched.

.EXAMPLE
    .\scripts\Test-ReviewArtifacts.ps1 -RunFolder ..\wp-codex-init\.code-review-runs\v0.1.0-20260830-1553

.EXAMPLE
    Get-ChildItem .code-review-runs -Directory | ForEach-Object {
        .\scripts\Test-ReviewArtifacts.ps1 -RunFolder $_.FullName
    }

.EXAMPLE
    .\scripts\Test-ReviewArtifacts.ps1 -SelfTest
#>
#Requires -Version 7.5
[CmdletBinding(DefaultParameterSetName = 'Validate')]
param(
    [Parameter(Mandatory = $true, ParameterSetName = 'Validate')]
    [string] $RunFolder,

    [string] $SchemaDir,

    [Parameter(ParameterSetName = 'Validate')]
    [switch] $RequireResponse,

    [Parameter(Mandatory = $true, ParameterSetName = 'SelfTest')]
    [switch] $SelfTest
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($SchemaDir)) {
    $SchemaDir = Join-Path (Split-Path -Parent $PSScriptRoot) 'schemas'
}

# Every JSON file -- artifact or schema -- is read through here, and the one option that
# matters is -DateKind String.
#
# ConvertFrom-Json on PowerShell 7 turns any string that LOOKS like an ISO-8601 timestamp
# into a [datetime] on the way in. The schemas ask only for `"type": "string"`, so
# `responded_at`, `re_review_requested_at` and `verified_at` -- written exactly to the
# documented shape -- reached Get-NodeKind as DateTime, fell through every `-is` test to
# 'unknown', and this validator failed its own schemas/example-run and every correctly
# formed response artifact in the org (#37; two more packs in wp-github-sop #157 and #161).
# The JSON on disk was right; the in-memory representation was not. And because Windows
# PowerShell 5.1 does NOT coerce, two operators ran the same validator on the same pack and
# got opposite verdicts -- which is why the script now requires one edition.
#
# Measured on pwsh 7.6.6 before choosing: `-AsHashtable` does NOT help (the values inside
# the hashtable are still DateTime), `-DateTimeKind` does not exist, and `-DateKind String`
# (7.5+) is the one that leaves the strings alone.
function Read-JsonDocument {
    param([Parameter(Mandatory = $true)] [string] $Path)
    Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json -DateKind String
}

# ---------------------------------------------------------------------------------
# A tiny JSON Schema subset. Everything returns violations as strings carrying a JSON
# pointer, so a failure names the field rather than the file.
# ---------------------------------------------------------------------------------

function Get-NodeKind {
    param($Node)
    if ($null -eq $Node)                        { return 'null' }
    if ($Node -is [bool])                       { return 'boolean' }
    if ($Node -is [string])                     { return 'string' }
    if ($Node -is [int] -or $Node -is [long])   { return 'integer' }
    if ($Node -is [double] -or $Node -is [decimal]) {
        # PowerShell parses 3 and 3.0 alike; treat a whole double as an integer so a count
        # written 0.0 is not rejected for a reason nobody would guess.
        if ([math]::Floor([double]$Node) -eq [double]$Node) { return 'integer' }
        return 'number'
    }
    if ($Node -is [System.Collections.IDictionary]) { return 'object' }
    if ($Node -is [System.Management.Automation.PSCustomObject]) { return 'object' }
    if ($Node -is [System.Collections.IEnumerable])  { return 'array' }
    return 'unknown'
}

# CASE-SENSITIVE ON PURPOSE. JSON keys are, and PowerShell's are not: `$obj.PSObject.Properties['P1']`
# happily returns a property spelled `p1`, and a hashtable lookup is case-insensitive too. Left
# alone, that makes the whole validator certify a document a case-sensitive consumer -- jq, Python,
# any JSON library -- cannot read: `severity_counts.P1` resolves to nothing while this script
# reports the count is present and correct (PR #36, finding PR36-001). Every membership test in
# this file goes through here, so fixing it here fixes `required`, `properties`, and
# `additionalProperties` at once.
function Get-NodeProperty {
    param($Node, [string] $Name)
    if ($null -eq $Node) { return @{ Found = $false; Value = $null } }
    if ($Node -is [System.Collections.IDictionary]) {
        foreach ($k in $Node.Keys) {
            if ("$k" -ceq $Name) { return @{ Found = $true; Value = $Node[$k] } }
        }
        return @{ Found = $false; Value = $null }
    }
    foreach ($p in $Node.PSObject.Properties) {
        if ($p.Name -ceq $Name) { return @{ Found = $true; Value = $p.Value } }
    }
    @{ Found = $false; Value = $null }
}

function Get-NodePropertyNames {
    param($Node)
    if ($Node -is [System.Collections.IDictionary]) { return @($Node.Keys) }
    @($Node.PSObject.Properties | ForEach-Object { $_.Name })
}

# `format: iso8601-instant` -- a timestamp that names a moment that really exists (#43).
#
# The schemas' timestamp `pattern` bounds every field (month 01-12, hour 00-23, offset at most
# +/-14:00, ...), but no regex knows that February has 28 or 29 days, so `2026-02-30T15:05Z`
# would still pass on shape alone. This builds the [DateTimeOffset] the string names and lets
# .NET say whether that instant exists: a real calendar day, 00-23 hours, 00-59 minutes and
# seconds (no leap second 60), and an offset of whole minutes within +/-14:00. The forms
# accepted are exactly the ones the pattern documents -- `Z`, `+hh:mm` and `+hhmm`, optional
# seconds and fraction -- matched against ASCII digits to the true end of the string (`\z`, not
# `$`, which in .NET also matches before a trailing newline).
#
# Why a constructor and not ParseExact: one ParseExact format per documented form (seconds or
# not, fraction or not, colon in the offset or not) is eight formats that must be kept in step
# with the pattern by hand; capturing the fields once and constructing the value is one rule.
function Test-Iso8601Instant {
    param([string] $Value)
    $m = [regex]::Match($Value,
        '^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2})(?::([0-9]{2})(?:\.[0-9]+)?)?(?:Z|([+-])([0-9]{2}):?([0-9]{2}))\z')
    if (-not $m.Success) { return $false }
    try {
        $offset = [TimeSpan]::Zero
        if ($m.Groups[7].Success) {
            $offset = [TimeSpan]::new([int]$m.Groups[8].Value, [int]$m.Groups[9].Value, 0)
            if ($m.Groups[7].Value -eq '-') { $offset = $offset.Negate() }
        }
        $sec = if ($m.Groups[6].Success) { [int]$m.Groups[6].Value } else { 0 }
        # The written date and the offset are checked apart (#68): one DateTimeOffset of both
        # also demands that the UTC instant fall in 0001-9999, which rejects 0001-01-01T00:00+14:00
        # and 9999-12-31T23:59-14:00 although the schema's year domain (0001-9999, local date)
        # admits them. Year 0000 is out of range for [DateTime], matching the pattern.
        [void][DateTime]::new([int]$m.Groups[1].Value, [int]$m.Groups[2].Value, [int]$m.Groups[3].Value,
                              [int]$m.Groups[4].Value, [int]$m.Groups[5].Value, $sec)
        [void][DateTimeOffset]::new(2000, 1, 1, 0, 0, 0, $offset)
        $true
    } catch {
        $false
    }
}

function Test-SchemaNode {
    <#
        Returns an array of violation strings. Empty means valid.
        $Quiet suppresses nothing -- it exists so anyOf/if can probe a branch without the
        caller seeing the probe's failures.
    #>
    param($Node, $Schema, [string] $Path = '')

    $v = @()
    if ($null -eq $Schema) { return $v }

    $kind = Get-NodeKind $Node
    $here = if ([string]::IsNullOrEmpty($Path)) { '(root)' } else { $Path }

    # --- type ---------------------------------------------------------------------
    $t = Get-NodeProperty $Schema 'type'
    if ($t.Found) {
        $allowed = @($t.Value)
        # "integer" satisfies a "number" declaration; nothing else widens.
        $match = $allowed | Where-Object { $_ -eq $kind -or ($_ -eq 'number' -and $kind -eq 'integer') }
        if (-not $match) {
            return @("$here : expected type $($allowed -join '|'), got $kind")
        }
    }

    # --- const / enum -------------------------------------------------------------
    $c = Get-NodeProperty $Schema 'const'
    if ($c.Found -and $Node -ne $c.Value) {
        $v += "$here : expected the constant '$($c.Value)', got '$Node'"
    }
    $e = Get-NodeProperty $Schema 'enum'
    if ($e.Found) {
        $opts = @($e.Value)
        if ($opts -notcontains $Node) {
            $v += "$here : '$Node' is not one of $($opts -join ', ')"
        }
    }

    # --- strings ------------------------------------------------------------------
    if ($kind -eq 'string') {
        $pat = Get-NodeProperty $Schema 'pattern'
        # -cnotmatch: JSON Schema patterns are case-sensitive, and -notmatch is not, so an
        # uppercase sha used to satisfy ^[0-9a-f]{7,40}$ (#67).
        if ($pat.Found -and $Node -cnotmatch $pat.Value) {
            $v += "$here : '$Node' does not match $($pat.Value)"
        }
        $fmt = Get-NodeProperty $Schema 'format'
        if ($fmt.Found -and $fmt.Value -ceq 'iso8601-instant' -and -not (Test-Iso8601Instant $Node)) {
            $v += "$here : '$Node' is not a real instant -- the date, time or offset cannot exist (format iso8601-instant)"
        }
        $ml = Get-NodeProperty $Schema 'minLength'
        if ($ml.Found -and $Node.Length -lt [int]$ml.Value) {
            $v += "$here : $($Node.Length) characters, minimum $($ml.Value) -- too short to be useful to a reader"
        }
    }

    # --- numbers ------------------------------------------------------------------
    if ($kind -eq 'integer' -or $kind -eq 'number') {
        $mn = Get-NodeProperty $Schema 'minimum'
        if ($mn.Found -and [double]$Node -lt [double]$mn.Value) {
            $v += "$here : $Node is below the minimum $($mn.Value)"
        }
    }

    # --- arrays -------------------------------------------------------------------
    if ($kind -eq 'array') {
        $mi = Get-NodeProperty $Schema 'minItems'
        $count = @($Node).Count
        if ($mi.Found -and $count -lt [int]$mi.Value) {
            $v += "$here : $count item(s), minimum $($mi.Value)"
        }
        $items = Get-NodeProperty $Schema 'items'
        if ($items.Found) {
            $i = 0
            foreach ($el in @($Node)) {
                $v += Test-SchemaNode -Node $el -Schema $items.Value -Path "$Path[$i]"
                $i++
            }
        }
    }

    # --- objects ------------------------------------------------------------------
    if ($kind -eq 'object') {
        $req = Get-NodeProperty $Schema 'required'
        if ($req.Found) {
            foreach ($name in @($req.Value)) {
                $got = Get-NodeProperty $Node $name
                if (-not $got.Found) { $v += "$here : missing required field '$name'" }
            }
        }
        $props = Get-NodeProperty $Schema 'properties'
        if ($props.Found) {
            foreach ($name in (Get-NodePropertyNames $props.Value)) {
                $got = Get-NodeProperty $Node $name
                if ($got.Found) {
                    $sub = (Get-NodeProperty $props.Value $name).Value
                    $v += Test-SchemaNode -Node $got.Value -Schema $sub -Path "$Path/$name"
                }
            }
            $ap = Get-NodeProperty $Schema 'additionalProperties'
            if ($ap.Found -and $ap.Value -eq $false) {
                $known = Get-NodePropertyNames $props.Value
                foreach ($name in (Get-NodePropertyNames $Node)) {
                    # -cnotcontains, for the reason given on Get-NodeProperty: a key that differs
                    # only in case is a DIFFERENT key to every JSON consumer, so it is an
                    # unexpected field here rather than a match.
                    if ($known -cnotcontains $name) {
                        $v += "$here : unexpected field '$name' (additionalProperties is false)"
                    }
                }
            }
        }
    }

    # --- allOf / anyOf / if-then ---------------------------------------------------
    $all = Get-NodeProperty $Schema 'allOf'
    if ($all.Found) {
        foreach ($sub in @($all.Value)) {
            $v += Test-SchemaNode -Node $Node -Schema $sub -Path $Path
        }
    }
    $any = Get-NodeProperty $Schema 'anyOf'
    if ($any.Found) {
        $branchOk = $false
        $branchMsgs = @()
        foreach ($sub in @($any.Value)) {
            $r = Test-SchemaNode -Node $Node -Schema $sub -Path $Path
            if (@($r).Count -eq 0) { $branchOk = $true; break }
            $branchMsgs += $r
        }
        if (-not $branchOk) {
            $v += "$here : satisfied none of the alternatives -- $($branchMsgs -join ' | ')"
        }
    }
    $iff = Get-NodeProperty $Schema 'if'
    if ($iff.Found) {
        $cond = Test-SchemaNode -Node $Node -Schema $iff.Value -Path $Path
        if (@($cond).Count -eq 0) {
            $thn = Get-NodeProperty $Schema 'then'
            if ($thn.Found) {
                $v += Test-SchemaNode -Node $Node -Schema $thn.Value -Path $Path
            }
        }
    }

    $v
}

# ---------------------------------------------------------------------------------
# Legacy hints. The contract post-dates seven real run folders, and two field names
# changed. Reporting those as bare "missing required field" would send someone hunting
# for data that is present under an older name -- so name the migration instead.
# ---------------------------------------------------------------------------------
function Get-LegacyHint {
    param($Doc, [string] $Kind)

    $hints = @()
    if ($Kind -eq 'findings') {
        $sha = Get-NodeProperty $Doc 'reviewed_sha'
        $ver = Get-NodeProperty $Doc 'reviewed_version'
        if (-not $sha.Found -and $ver.Found -and "$($ver.Value)" -match '^[0-9a-f]{40}$') {
            $hints += "legacy: 'reviewed_version' holds a commit sha -- rename it to 'reviewed_sha' (reviewed_version is now the human version string, e.g. v3.1.2)"
        }
        $counts = Get-NodeProperty $Doc 'severity_counts'
        if ($counts.Found) {
            $names = Get-NodePropertyNames $counts.Value
            if ($names -contains 'open_P0') {
                $hints += "legacy: severity_counts uses 'open_P0..open_P3' -- the contract keys are 'P0'..'P3', and they already mean open findings"
            }
        }
        $nc = Get-NodeProperty $Doc 'not_covered'
        if (-not $nc.Found) {
            $hints += "legacy: no 'not_covered' -- earlier runs stated their gaps only in claude-summary.md, where nothing can check them"
        }
    }
    if ($Kind -eq 'response') {
        $d = Get-NodeProperty $Doc 'dispositions'
        if ($d.Found) {
            foreach ($item in @($d.Value)) {
                $n = Get-NodeProperty $item 'note'
                $r = Get-NodeProperty $item 'reason'
                if ($n.Found -and -not $r.Found) {
                    $hints += "legacy: dispositions use 'note' -- the contract field is 'reason'"
                    break
                }
            }
        }
    }
    $hints
}

# ---------------------------------------------------------------------------------

function Test-ArtifactFile {
    param([string] $Path, [string] $SchemaPath, [string] $Kind, [switch] $Required)

    $name = Split-Path -Leaf $Path
    if (-not (Test-Path -LiteralPath $Path)) {
        if ($Required) {
            Write-Host ("  [FAIL] {0} -- not found" -f $name) -ForegroundColor Red
            return $false
        }
        Write-Host ("  [SKIP] {0} -- not written yet" -f $name) -ForegroundColor DarkGray
        return $true
    }

    try {
        $doc = Read-JsonDocument -Path $Path
    } catch {
        Write-Host ("  [FAIL] {0} -- not valid JSON: {1}" -f $name, $_.Exception.Message) -ForegroundColor Red
        return $false
    }

    $schema = Read-JsonDocument -Path $SchemaPath
    $violations = @(Test-SchemaNode -Node $doc -Schema $schema)
    $hints = @(Get-LegacyHint -Doc $doc -Kind $Kind)

    if ($violations.Count -eq 0) {
        Write-Host ("  [ OK ] {0}" -f $name) -ForegroundColor Green
    } else {
        Write-Host ("  [FAIL] {0} -- {1} violation(s)" -f $name, $violations.Count) -ForegroundColor Red
        foreach ($x in $violations) { Write-Host ("         {0}" -f $x) -ForegroundColor DarkGray }
    }
    foreach ($h in $hints) { Write-Host ("         {0}" -f $h) -ForegroundColor Yellow }

    ($violations.Count -eq 0)
}

# ---------------------------------------------------------------------------------
# The findings.json aggregate, checked against the records under it. This runs on EVERY
# run folder, which is the whole point: the cross-file block below holds the same idea for
# codex-verdicts.json's open_p0_p1, but it returns early when that file is absent -- the
# normal state of every FIRST pass, and therefore of the pass on which severity_counts and
# review_result are first published. schemas/README.md says severity_counts is the field a
# consumer filters on to decide whether a merge is blocked, and findings.json is canonical;
# a `pass` sitting above a P1 record is exactly the quiet failure that pairing was written
# to prevent, so it is caught where the aggregate is written rather than one pass later.
# ---------------------------------------------------------------------------------
function Test-FindingsAggregate {
    param([string] $RunFolder)

    $findingsPath = Join-Path $RunFolder 'findings.json'
    if (-not (Test-Path -LiteralPath $findingsPath)) { return $true }

    try {
        $doc = Read-JsonDocument -Path $findingsPath
    } catch {
        # Test-ArtifactFile already reported the parse failure; saying it twice reads as two
        # problems.
        return $true
    }

    $problems = @()

    $counted = @{ 'P0' = 0; 'P1' = 0; 'P2' = 0; 'P3' = 0 }
    $unrated = 0
    foreach ($f in @($doc.findings)) {
        if ($null -eq $f) { continue }
        $sev = "$($f.severity)"
        if ($counted.ContainsKey($sev)) { $counted[$sev]++ } else { $unrated++ }
    }
    if ($unrated -gt 0) {
        $problems += "$unrated finding(s) carry no P0-P3 severity, so no aggregate over them can be trusted"
    }

    # Legacy key spellings fail the schema in Test-ArtifactFile and are hinted at there; this
    # check needs the contract keys, so it says what it could not compare rather than reading
    # a $null as a zero and passing.
    $declared = Get-NodeProperty $doc 'severity_counts'
    if (-not $declared.Found -or $null -eq $declared.Value) {
        $problems += "severity_counts is missing, so the counts a consumer filters on cannot be checked against findings[]"
    } else {
        foreach ($sev in @('P0', 'P1', 'P2', 'P3')) {
            $slot = Get-NodeProperty $declared.Value $sev
            if (-not $slot.Found -or (Get-NodeKind $slot.Value) -ne 'integer') {
                $problems += "severity_counts has no integer '$sev' -- the contract keys are 'P0'..'P3'"
                continue
            }
            if ([int]$slot.Value -ne $counted[$sev]) {
                $problems += "severity_counts.$sev is $($slot.Value), but findings[] contains $($counted[$sev]) $sev finding(s) -- the aggregate disagrees with the canonical records under it"
            }
        }
    }

    # review_result and the blocking count are one statement made twice. The schema fixes the
    # vocabulary; only this can say the word chosen matches the findings.
    $blocking = $counted['P0'] + $counted['P1']
    $result = "$($doc.review_result)"
    if ($result -eq 'pass') {
        if ($blocking -gt 0) {
            $problems += "review_result is 'pass', but findings[] contains $blocking open P0/P1 finding(s) -- a blocking finding cannot ship under a passing result"
        }
    } elseif ($result -eq 'fail' -or $result -eq 'changes_requested_by_convention') {
        if ($blocking -eq 0) {
            $problems += "review_result is '$result', which the schema defines as at least one open P0 or P1, but findings[] contains none"
        }
    }

    if ($problems.Count -eq 0) {
        Write-Host '  [ OK ] findings.json aggregate' -ForegroundColor Green
        return $true
    }
    Write-Host ("  [FAIL] findings.json aggregate -- {0} violation(s)" -f $problems.Count) -ForegroundColor Red
    foreach ($x in $problems) { Write-Host ("         {0}" -f $x) -ForegroundColor DarkGray }
    $false
}

# ---------------------------------------------------------------------------------
# Cross-file checks. A schema can say a verdict's id LOOKS like a finding id; only this
# can say it IS one. These run when codex-verdicts.json exists, and only then -- a
# first-pass review has nothing to verify, and a run folder without one is valid.
# ---------------------------------------------------------------------------------
function Test-CrossFile {
    param([string] $RunFolder)

    $verdictsPath = Join-Path $RunFolder 'codex-verdicts.json'
    if (-not (Test-Path -LiteralPath $verdictsPath)) {
        Write-Host '  [SKIP] cross-file checks -- no codex-verdicts.json, so nothing has been verified yet' -ForegroundColor DarkGray
        return $true
    }

    $findingsPath = Join-Path $RunFolder 'findings.json'
    $responsePath = Join-Path $RunFolder 'claude-review-response.json'

    if (-not (Test-Path -LiteralPath $responsePath)) {
        Write-Host '  [FAIL] cross-file -- codex-verdicts.json with no claude-review-response.json' -ForegroundColor Red
        Write-Host '         Verdicts verify dispositions, and there are none in this folder to verify.' -ForegroundColor DarkGray
        return $false
    }

    try {
        $verdictsDoc = Read-JsonDocument -Path $verdictsPath
        $findingsDoc = Read-JsonDocument -Path $findingsPath
        $responseDoc = Read-JsonDocument -Path $responsePath
    } catch {
        # The per-file pass already reported whichever file failed to parse; saying it twice
        # would read as two problems.
        Write-Host '  [SKIP] cross-file checks -- a file above did not parse' -ForegroundColor DarkGray
        return $true
    }

    $problems = @()

    $severityById = @{}
    foreach ($f in @($findingsDoc.findings)) {
        if ($null -ne $f -and $null -ne $f.id) { $severityById["$($f.id)"] = "$($f.severity)" }
    }
    $dispositionById = @{}
    foreach ($d in @($responseDoc.dispositions)) {
        if ($null -ne $d -and $null -ne $d.id) { $dispositionById["$($d.id)"] = $d }
    }

    # findings.json is canonical, so both of the other files are measured against it -- not
    # against each other, and never only one of them. A response copied in from a different
    # run is the case that otherwise slips through: its dispositions look answerable, and the
    # verdicts then verify claims made about code nobody in this folder reviewed.
    $findingsRun = "$($findingsDoc.review_run)"
    $fSha = "$($findingsDoc.reviewed_sha)"
    foreach ($other in @(
        @{ Name = 'codex-verdicts.json';          Run = "$($verdictsDoc.run_id)"; Sha = "$($verdictsDoc.reviewed_sha)" },
        @{ Name = 'claude-review-response.json';  Run = "$($responseDoc.run_id)"; Sha = "$($responseDoc.reviewed_sha)" }
    )) {
        if ($other.Run -ne $findingsRun) {
            $problems += "$($other.Name) names run '$($other.Run)'; findings.json's review_run is '$findingsRun' -- these are not one run"
        }
        $oSha = $other.Sha
        if ($oSha.Length -gt 0 -and $fSha.Length -gt 0 -and -not ($fSha.StartsWith($oSha) -or $oSha.StartsWith($fSha))) {
            $problems += "$($other.Name)'s reviewed_sha '$oSha' is not the sha findings.json was made against ('$fSha')"
        }
    }

    $seen = @{}
    foreach ($v in @($verdictsDoc.verdicts)) {
        if ($null -eq $v) { continue }
        $id = "$($v.id)"

        if ($seen.ContainsKey($id)) {
            $problems += "finding '$id' has more than one verdict -- one verdict per finding, or a reader cannot tell which is current"
        }
        $seen[$id] = $true

        if (-not $severityById.ContainsKey($id)) {
            $problems += "verdict references finding id '$id', which is not in findings.json"
            continue
        }

        $sev = $severityById[$id]
        if ($sev -eq 'P2' -or $sev -eq 'P3') {
            $problems += "verdict references finding '$id', which findings.json rates $sev -- verdicts are P0/P1 only; a P2 or P3 is accepted or scheduled in writing, without spending a model cycle"
        }
        if ("$($v.severity)" -ne $sev) {
            $problems += "verdict '$id' says severity $($v.severity); findings.json says $sev"
        }

        if (-not $dispositionById.ContainsKey($id)) {
            $problems += "verdict '$id' has no disposition in claude-review-response.json -- there is no claim for it to verify"
        } else {
            $claimed = "$($dispositionById[$id].disposition)"
            if ("$($v.disposition_checked)" -ne $claimed) {
                $problems += "verdict '$id' checks disposition '$($v.disposition_checked)'; claude-review-response.json records '$claimed'"
            }
        }

        if ($null -ne $v.new_finding -and $null -ne $v.new_finding.id) {
            $nid = "$($v.new_finding.id)"
            if ($severityById.ContainsKey($nid)) {
                $problems += "verdict '$id' carries new_finding '$nid', but that id is already a finding in findings.json -- a defect the fix introduced needs a fresh id"
            }
        }
    }

    # Completeness. Severity comes from findings.json and never from the disposition's copy of
    # it: a response that downrates a P1 to P2, by accident or otherwise, would otherwise excuse
    # itself from the very check that makes a blocking fix verifiable.
    foreach ($d in @($responseDoc.dispositions)) {
        if ($null -eq $d) { continue }
        $id = "$($d.id)"

        if (-not $severityById.ContainsKey($id)) {
            $problems += "claude-review-response.json disposes of '$id', which is not a finding in findings.json"
            continue
        }

        $sev = $severityById[$id]
        if ("$($d.severity)" -ne $sev) {
            $problems += "disposition '$id' says severity $($d.severity); findings.json says $sev -- the copy is wrong, and it is the copy a naive completeness check would trust"
        }
        if (($sev -eq 'P0' -or $sev -eq 'P1') -and "$($d.disposition)" -eq 'fixed' -and -not $seen.ContainsKey($id)) {
            $problems += "$sev finding '$id' is dispositioned 'fixed' with no verdict -- a blocking fix nobody checked, which is the gap this file exists to close"
        }
    }

    # The aggregate cannot disagree with the records under it. It is the field a consumer
    # filters on to decide whether the merge is blocked, so an open_p0_p1 of 0 sitting above a
    # not-fixed verdict is exactly the quiet failure this contract was written to prevent.
    if ($null -ne $verdictsDoc.open_p0_p1) {
        $stillOpen = 0
        foreach ($v in @($verdictsDoc.verdicts)) {
            if ($null -eq $v) { continue }
            if ("$($v.verdict)" -ne 'confirmed-fixed') { $stillOpen++ }
        }
        if ([int]$verdictsDoc.open_p0_p1 -ne $stillOpen) {
            $problems += "open_p0_p1 is $($verdictsDoc.open_p0_p1), but $stillOpen verdict(s) are not 'confirmed-fixed' -- the count a consumer filters on disagrees with the verdicts it summarises"
        }
    }

    if ($problems.Count -eq 0) {
        Write-Host '  [ OK ] cross-file checks' -ForegroundColor Green
        return $true
    }
    Write-Host ("  [FAIL] cross-file checks -- {0} violation(s)" -f $problems.Count) -ForegroundColor Red
    foreach ($x in $problems) { Write-Host ("         {0}" -f $x) -ForegroundColor DarkGray }
    $false
}

# ---------------------------------------------------------------------------------

# ---------------------------------------------------------------------------------
# Self-test. The aggregate rules say a contradictory findings.json must FAIL, and no real
# run folder can demonstrate that -- a real one is not supposed to hold the contradiction.
# So the fixtures live here, beside the rule they pin, and the script asserts its own exit
# code against each. Nothing in the repository is written: fixtures go to a temp folder and
# are removed on the way out.
# ---------------------------------------------------------------------------------
if ($SelfTest) {
    function New-Fixture {
        param([string] $Root, [string] $Name, [string] $Result, [hashtable] $Counts, [string[]] $Severities,
              [switch] $LowercaseCountKeys, [string] $ReviewedSha = '1111111111111111111111111111111111111111')

        $dir = Join-Path $Root $Name
        New-Item -ItemType Directory -Path $dir -Force | Out-Null

        $findings = @()
        $i = 0
        foreach ($sev in $Severities) {
            $i++
            $findings += [ordered]@{
                id                = ('ST-{0:d3}' -f $i)
                title             = "Fixture finding $i"
                file              = 'src/example.txt'
                line              = 1
                severity          = $sev
                confidence        = 'high'
                failure_scenario  = 'A fixture scenario, present so the record is well formed.'
            }
        }

        $doc = [ordered]@{
            schema_version  = '1.2'
            review_run      = $Name
            repository      = 'wolfpackdata/example'
            reviewed_sha    = $ReviewedSha
            status          = 'complete'
            review_result   = $Result
            severity_counts = $(if ($LowercaseCountKeys) {
                                    [ordered]@{ p0 = $Counts.P0; p1 = $Counts.P1; p2 = $Counts.P2; p3 = $Counts.P3 }
                                } else {
                                    [ordered]@{ P0 = $Counts.P0; P1 = $Counts.P1; P2 = $Counts.P2; P3 = $Counts.P3 }
                                })
            findings        = @($findings)
            not_covered     = @('Nothing else was examined; this is a fixture.')
        }

        $doc | ConvertTo-Json -Depth 8 |
            Set-Content -LiteralPath (Join-Path $dir 'findings.json') -Encoding UTF8
        "# Fixture`r`n`r`n## What was not covered`r`n`r`nEverything; this is a fixture." |
            Set-Content -LiteralPath (Join-Path $dir 'claude-summary.md') -Encoding UTF8
        $dir
    }

    # name, review_result, declared counts, actual severities in findings[], expected exit
    $cases = @(
        @{ Name = 'clean-pass'; Result = 'pass'; Counts = @{P0=0;P1=0;P2=0;P3=0}; Sev = @();
           Expect = 0; Why = 'no findings, zero counts, pass -- the ordinary clean run' },
        @{ Name = 'honest-block'; Result = 'changes_requested_by_convention'; Counts = @{P0=0;P1=1;P2=0;P3=0}; Sev = @('P1');
           Expect = 0; Why = 'one P1, counted, and a result that says it blocks' },
        @{ Name = 'aggregate-contradiction'; Result = 'pass'; Counts = @{P0=0;P1=0;P2=0;P3=0}; Sev = @('P1');
           Expect = 1; Why = 'THE REGRESSION: a P1 record under a pass and a zeroed count' },
        @{ Name = 'miscount-nonblocking'; Result = 'pass'; Counts = @{P0=0;P1=0;P2=5;P3=0}; Sev = @('P2');
           Expect = 1; Why = 'a count that overstates the records, with nothing blocking' },
        @{ Name = 'result-overstates'; Result = 'fail'; Counts = @{P0=0;P1=0;P2=1;P3=0}; Sev = @('P2');
           Expect = 1; Why = "a 'fail' with no P0/P1 under it" },
        @{ Name = 'lowercase-count-keys'; Result = 'changes_requested_by_convention'; Counts = @{P0=0;P1=1;P2=0;P3=0}; Sev = @('P1'); Lower = $true;
           Expect = 1; Why = 'counts spelled p0..p3 -- arithmetically right, unreadable to a case-sensitive consumer' },
        @{ Name = 'uppercase-sha'; Result = 'pass'; Counts = @{P0=0;P1=0;P2=0;P3=0}; Sev = @(); Sha = ('ABCDEF0123' * 4);
           Expect = 1; Why = 'reviewed_sha in uppercase -- the schema pattern ^[0-9a-f]{40}$ is case-sensitive (#67)' }
    )

    $root = Join-Path ([System.IO.Path]::GetTempPath()) ("wp-review-selftest-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $root -Force | Out-Null

    Write-Host ''
    Write-Host 'Self-test: the aggregate rules, against fixtures' -ForegroundColor Cyan
    Write-Host '---------------------------------------------------------------'

    # The example run, and the timestamp coercion that made this validator fail it (#37).
    # schemas/example-run is the documented shape, so it must pass with -RequireResponse --
    # and it is asserted HERE, not merely shipped, so the validator failing its own fixture
    # is caught by this self-test rather than discovered mid-review. Two mutations of it must
    # still fail: a timestamp that is not a string (`type` catches it), and a string that is
    # not a timestamp (`type` cannot; the schemas' `pattern` is what does). A string with the
    # right punctuation that names no real instant must fail too (#43) -- in all three timestamp
    # fields, and including a 30 February that only `format: iso8601-instant` can catch -- while
    # every form the pattern documents must still pass. The anchor text is checked to have
    # matched, because a mutation that silently changed nothing would "pass" as a copy of the
    # example.
    $exampleRun = Join-Path $SchemaDir 'example-run'
    $resp = 'claude-review-response.json'
    $verd = 'codex-verdicts.json'
    $stampAnchor  = '"responded_at": "2026-08-31T15:05:00-07:00"'
    $reqAnchor    = '"re_review_requested_at": "2026-08-31T15:12:00-07:00"'
    $verAnchor    = '"verified_at": "2026-08-31T16:20:00-07:00"'
    function New-StampCase([string] $Name, [string] $File, [string] $Anchor, [string] $Value, [int] $Expect, [string] $Why) {
        $field = $Anchor.Split('"')[1]
        @{ Name = $Name; File = $File; Anchor = $Anchor; Replacement = ('"{0}": {1}' -f $field, $Value);
           Expect = $Expect; Why = $Why }
    }
    $tsCases = @(
        @{ Name = 'example-run'; Replacement = $null;
           Expect = 0; Why = 'the documented shape, validated with -RequireResponse' },
        (New-StampCase 'timestamp-not-a-string' $resp $stampAnchor '12345' 1 'responded_at is a number'),
        (New-StampCase 'timestamp-not-a-date' $resp $stampAnchor '"not-a-date"' 1 'responded_at is a string, but not an ISO-8601 timestamp'),
        (New-StampCase 'timestamp-impossible' $resp $stampAnchor '"2026-02-30T25:61+99:99"' 1 'responded_at has the shape of a timestamp, but no such day, hour, minute or offset (#43)'),
        (New-StampCase 'timestamp-impossible-day-only' $resp $stampAnchor '"2026-02-30T15:05:00-07:00"' 1 'responded_at is 30 February: every field in range, so only the format check can catch it'),
        (New-StampCase 'timestamp-not-a-leap-year' $resp $stampAnchor '"2025-02-29T15:05:00-07:00"' 1 'responded_at is 29 February in a year with no such day'),
        (New-StampCase 'timestamp-offset-too-wide' $resp $stampAnchor '"2026-08-31T15:05:00+14:30"' 1 'responded_at has an offset beyond +14:00'),
        (New-StampCase 'timestamp-leap-second' $resp $stampAnchor '"2026-08-31T15:05:60-07:00"' 1 'responded_at has second 60'),
        (New-StampCase 'timestamp-trailing-newline' $resp $stampAnchor '"2026-08-31T15:05:00-07:00\n"' 1 'responded_at carries a trailing newline that a .NET `$` anchor lets through'),
        (New-StampCase 'rereview-impossible' $resp $reqAnchor '"2026-02-30T25:61+99:99"' 1 're_review_requested_at names no real instant (#43)'),
        (New-StampCase 'verified-impossible' $verd $verAnchor '"2026-02-30T25:61+99:99"' 1 "codex-verdicts.json's verified_at names no real instant (#43)"),
        (New-StampCase 'timestamp-utc-z' $resp $stampAnchor '"2026-08-31T22:05:00Z"' 0 'the Z form still passes'),
        (New-StampCase 'timestamp-fraction' $resp $stampAnchor '"2026-08-31T22:05:00.123+00:00"' 0 'seconds with a fraction still pass'),
        (New-StampCase 'timestamp-compact-offset' $resp $stampAnchor '"2026-08-31T15:05-0700"' 0 'no seconds and a +hhmm offset still pass'),
        (New-StampCase 'timestamp-leap-day-max-offset' $resp $stampAnchor '"2024-02-29T00:00:00+14:00"' 0 'a real 29 February at the widest offset still passes'),
        (New-StampCase 'timestamp-year-zero' $resp $stampAnchor '"0000-01-01T00:00:00Z"' 1 'responded_at is in year 0000, outside the 0001-9999 domain (#68)'),
        (New-StampCase 'timestamp-year-one-max-offset' $resp $stampAnchor '"0001-01-01T00:00:00+14:00"' 0 'the first day of year 1 passes, even at an offset whose UTC instant is before it (#68)'),
        (New-StampCase 'timestamp-year-9999-min-offset' $resp $stampAnchor '"9999-12-31T23:59:59-14:00"' 0 'the last second of year 9999 passes, even at an offset whose UTC instant is after it (#68)')
    )

    $failed = 0
    try {
        foreach ($c in $cases) {
            $dir = New-Fixture -Root $root -Name $c.Name -Result $c.Result -Counts $c.Counts -Severities $c.Sev `
                                -LowercaseCountKeys:([bool]$c.Lower) `
                                -ReviewedSha $(if ($c.Sha) { $c.Sha } else { '1111111111111111111111111111111111111111' })
            & $PSCommandPath -RunFolder $dir -SchemaDir $SchemaDir *> $null
            $actual = $LASTEXITCODE
            if ($actual -eq $c.Expect) {
                Write-Host ("  [ OK ] {0} -- exit {1}; {2}" -f $c.Name, $actual, $c.Why) -ForegroundColor Green
            } else {
                Write-Host ("  [FAIL] {0} -- expected exit {1}, got {2}; {3}" -f $c.Name, $c.Expect, $actual, $c.Why) -ForegroundColor Red
                $failed++
            }
        }

        Write-Host ''
        Write-Host 'Self-test: the example run, and its timestamps' -ForegroundColor Cyan
        Write-Host '---------------------------------------------------------------'
        foreach ($c in $tsCases) {
            $dir = Join-Path $root $c.Name
            Copy-Item -LiteralPath $exampleRun -Destination $dir -Recurse
            if ($null -ne $c.Replacement) {
                $rp = Join-Path $dir $c.File
                $before = [System.IO.File]::ReadAllText($rp)
                if (-not $before.Contains($c.Anchor)) {
                    throw "Self-test fixture '$($c.Name)': the example's $($c.File) no longer reads $($c.Anchor); update the anchor."
                }
                [System.IO.File]::WriteAllText($rp, $before.Replace($c.Anchor, $c.Replacement))
            }
            & $PSCommandPath -RunFolder $dir -SchemaDir $SchemaDir -RequireResponse *> $null
            $actual = $LASTEXITCODE
            if ($actual -eq $c.Expect) {
                Write-Host ("  [ OK ] {0} -- exit {1}; {2}" -f $c.Name, $actual, $c.Why) -ForegroundColor Green
            } else {
                Write-Host ("  [FAIL] {0} -- expected exit {1}, got {2}; {3}" -f $c.Name, $c.Expect, $actual, $c.Why) -ForegroundColor Red
                $failed++
            }
        }
    } finally {
        Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
    }

    $total = $cases.Count + $tsCases.Count
    Write-Host ''
    if ($failed -eq 0) {
        Write-Host ("Self-test passed: {0}/{0} cases." -f $total) -ForegroundColor Green
        exit 0
    }
    Write-Host ("Self-test FAILED: {0} of {1} cases." -f $failed, $total) -ForegroundColor Red
    exit 1
}

if (-not (Test-Path -LiteralPath $RunFolder -PathType Container)) {
    Write-Host "Run folder not found: $RunFolder" -ForegroundColor Red
    exit 2
}
foreach ($s in @('findings.schema.json', 'claude-review-response.schema.json', 'codex-verdicts.schema.json')) {
    if (-not (Test-Path -LiteralPath (Join-Path $SchemaDir $s))) {
        Write-Host "Schema not found: $(Join-Path $SchemaDir $s)" -ForegroundColor Red
        exit 2
    }
}

Write-Host ''
Write-Host ("Handoff contract: {0}" -f (Resolve-Path -LiteralPath $RunFolder)) -ForegroundColor Cyan
Write-Host '---------------------------------------------------------------'

$ok = $true
$ok = (Test-ArtifactFile -Path (Join-Path $RunFolder 'findings.json') `
                         -SchemaPath (Join-Path $SchemaDir 'findings.schema.json') `
                         -Kind 'findings' -Required) -and $ok

$ok = (Test-ArtifactFile -Path (Join-Path $RunFolder 'claude-review-response.json') `
                         -SchemaPath (Join-Path $SchemaDir 'claude-review-response.schema.json') `
                         -Kind 'response' -Required:$RequireResponse) -and $ok

# codex-verdicts.json is never required. Its absence means the re-review has not happened --
# which is the normal state of every run folder until it does.
$ok = (Test-ArtifactFile -Path (Join-Path $RunFolder 'codex-verdicts.json') `
                         -SchemaPath (Join-Path $SchemaDir 'codex-verdicts.schema.json') `
                         -Kind 'verdicts') -and $ok

# Runs on every folder, before the cross-file block -- see the header above it. The
# aggregate is published on the first pass, so it is checked on the first pass.
$ok = (Test-FindingsAggregate -RunFolder $RunFolder) -and $ok

$ok = (Test-CrossFile -RunFolder $RunFolder) -and $ok

# claude-summary.md has no schema -- it is prose for a human. Its one machine-checkable
# property is that it exists and says what was not covered, which is the section a reader
# most needs and an author most easily omits.
$summary = Join-Path $RunFolder 'claude-summary.md'
if (Test-Path -LiteralPath $summary) {
    $text = Get-Content -LiteralPath $summary -Raw -Encoding UTF8
    if ($text -match '(?im)not\s+(covered|reviewed|examined)|out\s+of\s+scope') {
        Write-Host '  [ OK ] claude-summary.md' -ForegroundColor Green
    } else {
        Write-Host '  [FAIL] claude-summary.md -- no "what was not covered" section' -ForegroundColor Red
        Write-Host '         An unstated gap reads as a clean bill of health.' -ForegroundColor DarkGray
        $ok = $false
    }
} else {
    Write-Host '  [FAIL] claude-summary.md -- not found' -ForegroundColor Red
    $ok = $false
}

Write-Host ''
if ($ok) {
    Write-Host 'Contract satisfied.' -ForegroundColor Green
    exit 0
}
Write-Host 'Contract violated.' -ForegroundColor Red
exit 1
