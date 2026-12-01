# Codex review — `wolfpackdata/dinosaur` PR #214

**Run:** `v3.1.2-20260831-1420` · **Reviewed:** `4f2a91c` (v3.1.2) · **Base:** `develop` @ `9b1c4d2`

**P0: 0 · P1: 1 · P2: 1 · P3: 0** — changes requested by convention (an open P1 blocks the merge).

## What matters most

`0042_split_species.sql` commits inside its batch loop, so a failure part-way leaves the table
split across two schemas — and the down-migration assumes an all-or-nothing forward run, so
rolling back that state discards the rows that *did* convert. Reproduced by killing the process
after the second chunk: 20k rows converted, 30k not, and `make db-rollback` then destroyed the
20k. This is the finding to act on before anything else; the second is a measured performance
regression that can wait.

## What was reviewed

The diff `9b1c4d2..4f2a91c` against `develop`, and the migration in full including its rollback,
since a migration's failure path is not visible from the diff alone.

## What was NOT covered

- **`app/assets` JavaScript** — unchanged by this PR and not read.
- **The migration at production scale.** It was exercised against a 50k-row local copy. The
  timing behaviour on a table two orders of magnitude larger is unknown, and chunk size was not
  tuned or tested.
- **Authentication paths** — this diff does not touch them.

Anything above is a gap in this review, not a statement that it is sound.
