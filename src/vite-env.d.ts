/// <reference types="vite/client" />

interface ImportMetaEnv {
  /** Set to "true" in a local .env.demo to also show the demo admin entry
   *  in an explicit demo build. Never enable in production. */
  readonly VITE_ENABLE_DEMO_ENTRY?: string;
}
