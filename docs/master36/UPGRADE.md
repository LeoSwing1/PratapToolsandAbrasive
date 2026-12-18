# Master 36 | Windows CMD

This is the complete project from Master 35 with storefront changes. Save any local code edits first. Stop the running Next.js server with Ctrl+C. Extract the ZIP directly into the existing project root and allow replacement of matching source files. Keep the existing .env.local, private uploads, local lockfile and Git branch. The archive has no outer directory.

## Verify locally

Open CMD and run the following commands one at a time. Stop if a command fails.

```cmd
cd /d C:\CURRENT-PROJECTS\pratap-ecom
node -v
node -p "require('./package.json').version"
if not exist node_modules\next\package.json npm install
node scripts\sync-migration-manifest.mjs --check
npm test
npm run typecheck
npm run build
npm start
```

Expect Node 22.16 or newer, version 1.0.0-master.36 and a current migration manifest at 63. The manifest check compares source files only. It does not query your database. Dependencies have not changed. If the existing dependencies are incomplete, run `npm install` before testing.

No additional database work is needed on a database already at 063. For an earlier database, review docs/master35/UPGRADE.md, verify the target and back it up before running the existing incremental migration command. Never run the fresh-install SQL against your existing database.

## Check the changes

Open http://localhost:3000 on a configured store. In Admin → Marketplace, enable motion and the logo reveal. Confirm your device allows motion. Load Home, refresh, open Shop and tap Home again. Each Home visit should have one short welcome. Shop uses a small logo during longer waits. Repeat with reduced motion enabled to confirm the reveal is skipped.

At 400 × 608 check the banner label below Search, the category arrows, two complete cards and the combo button. Test with a real, approved listing before opening checkout. Existing reference models stay enquiry-only until their commercial links are approved. Run `npm run preflight` separately with the existing local environment to verify launch readiness. Do not enable prepaid payments or provider automations as part of this UI upgrade.

## Deployment

Run `git status --short` and `git branch --show-current`. Review the changes before using your existing Vercel deployment workflow on the configured branch. Keep all secrets and private commercial material outside Git. Confirm the deployed commit and compare the same mobile viewport with the images under docs/master36/screens. Extracting locally does not update the deployed site.
