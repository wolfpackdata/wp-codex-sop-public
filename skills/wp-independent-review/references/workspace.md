# Workspace — the run folder, its manifest, and its limits

Reference for `wp-independent-review`, graduated from the retired `isolated-review-workspace`
skill. The envelope itself — `workspace-write` rooted at the run folder, a write above it
refused rather than asked — is defined by the `review` profile (`wp-codex-init` docs/05 and
docs/07); this file carries what to do inside it.

## A subfolder is not a sandbox

Folder isolation is **organization, not security**. The run folder keeps artifacts out of the
source tree and out of git; it does not protect the filesystem, network, credentials, shell
profile, or user-level config from code *executed* during installs, builds, tests, or repro
scripts — the review profile runs with network on, and anything a `postinstall` hook can reach,
it can reach from inside the run folder too.

So the trust decision is about the **code being run**, not the folder it runs in:

- Repos authored here (Ryan/Claude/Wolfpack) — installs, builds, and tests inside the run
  folder are fine; that is what `repo-copy/` is for. It is a **scratch area, not an artifact**:
  discarded with the run, never retained, and never part of the evidence pack (topic 08).
- **A third-party or untrusted repo defaults to static review only.** No installs, builds,
  tests, app startup, or repro scripts unless Ryan explicitly opts into a real boundary — a
  container, devcontainer, or WSL sandbox. Say in the summary which checks were static-only.

## Running a suite inside the envelope

The elevated Windows sandbox runs your commands as a **separate local account**, so it reaches
only toolchains installed **machine-scope** — a per-user Python, WinGet-user `uv`, or Store `pwsh`
does not resolve, however present it is for Ryan. The install rule and the error strings live in
`wp-codex-init` (docs/01, docs/06); `Verify-CodexSetup.ps1 -Envelope` probes it.

- **Probe before you plan.** `python --version`, `uv --version`, `pwsh -v` — whatever the suite
  needs. A miss is a finding about the machine, not the code: don't route around it.
- **Run in `repo-copy/`, never against the repository's own `.venv`.** The repository is
  unwritable (`__pycache__`, `.pytest_cache`, dbt `target/` all fail there), and its venv may point
  at an interpreter the sandbox cannot reach.
- **Every command's `workdir` is the run folder itself, never a folder inside it.** Reach
  `repo-copy/` by argument: `git -C repo-copy …`, `uv --directory repo-copy sync`,
  `uv --directory repo-copy run pytest`, and `uv --directory repo-copy run dbt parse --project-dir transform`
  (relative paths after `--directory` resolve inside `repo-copy/`). The sandbox grants write
  through a capability SID picked by the command's `workdir`. From a subfolder, the run folder
  gets a second SID, and the ACE for it doesn't reach folders that already exist. So
  `repo-copy/`, cloned from the run folder, becomes read-only to that command, and
  `uv sync` fails with `failed to create directory …\repo-copy\.venv: Access is denied. (os error 5)`
  (#52).
- **Keep `uv`'s cache in the run folder** — `$env:UV_CACHE_DIR = "$PWD\.uv-cache"`. The default
  cache under `%LOCALAPPDATA%` is readable but not writable from the sandbox.
- **Give suite commands a temp folder and a home folder inside the run folder.** In the same
  command as the suite, create them and point `TEMP`, `TMP` and `USERPROFILE` at them, for example
  `New-Item -ItemType Directory -Force .tmp, .home | Out-Null; $env:TEMP = $env:TMP = "$PWD\.tmp";
  $env:USERPROFILE = "$PWD\.home"`. The inherited values
  are the host user's folders, and the sandbox account can't use them:
  - pytest's `tmp_path` fails with `PermissionError`.
  - Code that probes `~` for write access can hang instead of failing. On Windows, `tempfile`
    retries a denied create as a name collision (dlt in #54).

  Leave them alone for `gh` and `git`, which read your real profile for auth and config.
- **Record why a check didn't run.** In `manifest.md`, *unreachable from the sandbox* (installed on
  the host, did not resolve here) is not *not installed* — say which, and name the tool. Earlier
  runs wrote "not installed" for both, which hid a machine defect behind a missing-tool excuse.

## Manifest format

Write `manifest.md` in the run folder before meaningful work, and append to it as work
proceeds:

```md
# Review Workspace Manifest

Run ID: <run-id>
Reviewed version: <version>
Repository: <owner/repo or path>
Branch: <branch>
Commit: <exact sha — the canonical source snapshot>
Comparison base: <base>

## Identity and verdict

reviewer_login: main-wolfpack     # what `gh api user --jq .login` actually printed

| Pass | review_id | verdict |
|---|---|---|
| review | <id returned by POST /repos/{owner}/{repo}/pulls/{n}/reviews> | APPROVE \| REQUEST_CHANGES |
| re-review | <id, only when a verification pass ran> | APPROVE \| REQUEST_CHANGES |

## Boundary

All commands, tests, installs, and generated files stay inside this run folder.

## Commands run

- <command> — <result> — <log path>
```

The commit SHA line is load-bearing: retention policy keeps no source copy, so the manifest's
SHA **is** the record of what was reviewed.

**The identity fields are written at two different moments.** `reviewer_login` goes in at the
preflight, **before the first write** — including when the preflight *fails*, where it records the
wrong login that stopped the run and the table stays empty because nothing was submitted. Each
row's `review_id` and `verdict` are filled straight from that submission's reviews API response.
Together they answer, from the evidence pack alone, who reviewed, what they concluded, and which
GitHub object carries it.

**One row per pass, in order — and the last row is the stage's verdict.** A re-review shares the
run folder with the review it verifies (`schemas/codex-verdicts.schema.json`), so one manifest can
carry two submissions; a single `review_id`/`verdict` pair repeated twice would let a reader take
the stale one and report a blocked stage over an `APPROVE`, or the reverse. A run with no
re-review has one row, and that is the normal shape.

## Secrets

- **Never copy secret-bearing files into the run folder** — `.env` files, credential files,
  SSH keys, cloud credentials, npm/pip tokens, browser profiles. When cloning into
  `repo-copy/`, exclude them along with the heavy transients (`node_modules/`, build output,
  caches, prior `.code-review-runs/`).
- **Redact token/key/password-shaped strings** from logs, evidence excerpts, `manifest.md`,
  and anything quoted in `findings.json` or `claude-summary.md`.

## End-of-run verification

Before finishing, run `git status` in the repository above the run folder and confirm nothing
changed outside it. If something did, report it plainly and do not revert it yourself — state
what happened and stop. Include the boundary result in `claude-summary.md`.
