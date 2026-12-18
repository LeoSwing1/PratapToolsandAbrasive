# Master 40 — two Windows bugs in the Master 39 orphan check

Both were mine, both shipped untested on Windows, and together they broke `npm test` and
`npm run build` on the development machine. Vercel was unaffected: its builds run on Linux,
where both faults are invisible.

## 1. Every file in the project reported as an orphan

`scripts/check-orphans.mjs` found its entry points with:

```js
files.filter(f => ENTRY.test(f.split('/').pop()))
```

On Windows the paths are `src\app\page.tsx`. Splitting on a forward slash returns the whole
path as a single string, `ENTRY` matches nothing, **nothing seeds the walk**, and every one
of the 300-odd modules is unreachable by definition — so all of them were listed.

Fixed by splitting on both separators:

```js
export const isEntry = file => ENTRY.test(String(file).split(/[\\/]/).pop() ?? '');
```

`basename()` alone was rejected: it would fix Windows but still mishandle a Windows-style
path on a POSIX machine, and it would leave the bug impossible to test from Linux. The
regression test asserts both separator styles and runs anywhere.

## 2. `'true' is not recognized as an internal or external command`

The `clean:obsolete` script was:

```
node scripts/clean-obsolete.mjs && (node scripts/check-orphans.mjs || true)
```

`|| true` is POSIX. `cmd.exe` has no `true`, so the script failed — and because
`clean:obsolete` is the `pretest` and `prebuild` hook, `npm test` and `npm run build` both
failed on Windows before doing anything.

Replaced with a flag the script understands itself, so no shell idiom is involved:

```
node scripts/clean-obsolete.mjs && node scripts/check-orphans.mjs --report
```

`--report` prints what it finds and always exits 0. A bare run still exits 1, so it stays
usable as a gate. Two new scripts: `npm run check:orphans` and `npm run fix:orphans`.

A test now walks every npm script in package.json and fails on `|| true`, pipes, command
substitution, backticks, `export VAR=` and `2>&1` — anything that does not run unchanged on
cmd.exe, PowerShell and sh alike.

## Also

`check-orphans.mjs` now only runs its walk when invoked directly, so `isEntry` and
`findOrphans` can be imported by a test without the script executing and calling
`process.exit` on import.

## Verification

509 tests pass, `tsc --noEmit` clean, no orphaned modules.
