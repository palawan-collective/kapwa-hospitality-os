/**
 * Demo-only entry points (the "Demo mock data" admin shortcut on the login
 * page) must never be reachable in a normal production build.
 *
 * Enabled when:
 *  - the Vite dev server is running (`import.meta.env.DEV`), or
 *  - the build was explicitly given `VITE_ENABLE_DEMO_ENTRY=true`
 *    (e.g. `vite build --mode demo` with a local, git-ignored `.env.demo`).
 *
 * Everything else — including the production deploy served at
 * os.merqato.digital — hides demo admin access. Verified state and the
 * 2026-12-29 security finding are recorded in KAPWA-PLATFORM-STATUS.md §0.
 */
export function isDemoEntryEnabled(
  isDevServer: boolean,
  enableFlag: string | boolean | undefined,
): boolean {
  if (isDevServer) return true;
  return enableFlag === 'true' || enableFlag === true;
}