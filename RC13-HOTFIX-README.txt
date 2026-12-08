PRATAP TOOLS RC13 — COMPILATION HOTFIX

For the RC13 release only. Stop the running app/worker if any. Back up the existing src folder before replacing files. Extract this ZIP directly into the existing project root and allow overwrite of the 11 src files. No database migrations, env files, credentials, package.json, lockfile or settings are included.

Run from the project root (Windows CMD):
  npm run typecheck
  npm run setup

The first command should identify any remaining TypeScript errors without running database setup. Only proceed to setup if it succeeds. The existing administrator and migrations are retained by the installer.

Changes: explicit null checks for required database records in checkout, shipping, notifications, automation and admin approval; explicit Supabase SSR cookie types. Strict TypeScript remains enabled. No suppressions.

Verification: all 152 original tests passed in an isolated patched RC13 tree. All 11 changed files syntax-transpiled without errors. Full dependency-backed TypeScript compilation and production build have not been verified in this environment.
