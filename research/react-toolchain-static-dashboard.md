# React toolchain for a static, locally served Dashboard

Research for [React toolchain for a static, locally served Dashboard](https://github.com/jensdenbraber/ProjectLars/issues/81), on the map [Dashboard technology plan](https://github.com/jensdenbraber/ProjectLars/issues/80). Feeds [Toolchain and repo layout for the fresh Dashboard](https://github.com/jensdenbraber/ProjectLars/issues/85).

**Question:** For a fresh React + TypeScript single-page app, served as static files from a Raspberry Pi with no internet, what does a current (late 2026), well-maintained toolchain look like? Covers the build tool (and whether a framework adds anything), routing for four screens (Overview + three Areas), testing, linting and formatting, MQTT over WebSockets in the browser, and the browser targets of the Panel and Phones.

**Researched:** 2026-11-28. Versions, release dates, `engines` and `peerDependencies` come from the npm registry (`npm view`) on that day; each is linked to its npm page. Everything else comes from the project's own docs, release notes, changelogs, issues or source. One claim was checked by building: [mqtt.js under Vite 8](#build-check-mqttjs-under-vite-8).

**Facts only.** Nothing here picks a tool; that happens in [Toolchain and repo layout for the fresh Dashboard](https://github.com/jensdenbraber/ProjectLars/issues/85).

---

## Answer in brief

| Area | Options found (version, date) | Status | What matters for this Dashboard |
|---|---|---|---|
| **Build tool** | **Vite 8.4.0** (2026-11-26) | Active; 8.4 gets regular patches | Named first in React's "from scratch" guide. Rolldown bundler, Oxc transforms. Node 20.19+ / 22.12+. Output is one `index.html` plus hashed assets. |
| | Parcel 2.16.4, Rsbuild 2.3.5 | Active | Also named by React's docs. Not researched further. |
| | Create React App (`react-scripts` 5.0.1, 2022) | Deprecated 2025-02-14 | What today's Dashboard uses. |
| **Framework (optional)** | React Router 8.5.3 framework mode, `ssr: false` | Stable | Renders `index.html` at build time; routes must be SSR-safe; the server must rewrite all URLs to `index.html`; no hash routing in this mode. |
| | Next.js 16.4.6, `output: 'export'` | Stable | One HTML file per route; Turbopack, not Vite; no rewrites, redirects or headers in static export. |
| | TanStack Start 1.169.x, SPA mode | 1.0 stable since 2026-10-13 | Writes `/_shell.html`; the server must rewrite 404s to it; needs Vite 8. |
| **Routing** | **React Router 8.5.3** (2026-11-24) | v8 since 2026-06-17; yearly majors | Declarative, Data and Framework modes. `HashRouter` (Declarative) and `createHashRouter` (Data) need no server rewrites. Node 22.22+, React 19.2.7+. `react-router-dom` is gone. |
| | TanStack Router 1.170.46 (2026-10-22) | v1 | Type-safe routes and search params; hash history "if your server doesn't support rewrites". |
| | wouter 3.13.0 (2026-09-30) | Active | 2.1 KB gzipped, `useHashLocation`. |
| **Testing** | **Vitest 5.1.2** (2026-11-25) | Active | Reads `vite.config.*`. Node 22.12+. Default environment `node`; `jsdom` 31 or `happy-dom` 21 for the DOM. |
| | Vitest Browser Mode + Playwright 1.65.1, `vitest-browser-react` 2.3.0 | Stable since Vitest 4.0 | Vitest's docs call it "the recommended approach for component testing". |
| | Testing Library: `@testing-library/react` 16.3.3, `jest-dom` 8.0.0 | Active | `jest-dom` 8 supports Vitest 5 only. |
| **Lint** | **Oxlint 1.95.0** | 1.0 stable since 2025-06 | Default linter of Vite's `react-ts` template since 2026-06. JS plugins alpha. |
| | ESLint 10.16.0 + typescript-eslint 8.74.0 | Active | typescript-eslint supports TypeScript only up to 6.0.x, not 7. |
| | Biome 2.6.9 | Active | Lint and format in one; React rules switch on when `react` is a dependency. |
| **Format** | Prettier 3.10.1 | Active (4.0 still alpha) | |
| | Oxfmt 0.80.0 | Beta since 2026-02 | v1.0 is a Q4 2026 goal. |
| | Biome 2.6.9 | Active | |
| **TypeScript** | 7.0.2 (Go port), 6.0.3 | 7.0 since 2026-07-08 | 7.0 has no API; tools that import `typescript` (typescript-eslint) need TS 6 next to it. Vite's template uses TS 7 with Oxlint, TS 6 with ESLint. |
| **MQTT** | **mqtt (MQTT.js) 5.16.1** (2026-10-14) | Maintained | `import mqtt from 'mqtt'` builds under Vite 8 with no polyfill plugin; `import { connect } from 'mqtt'` fails to build (fix merged, not yet released). 5.16.0 fixed six advisories; today's lockfile has 5.1.3. |
| | Eclipse Paho JS 1.1.0 (2018), u8-mqtt 0.6.7 (2026-01) | Paho dormant; u8-mqtt pre-1.0, one maintainer | |
| **Browser targets** | Vite 8 default: Chrome/Edge 111, Firefox 114, Safari/iOS 16.4 | | Panel Chromium on current Raspberry Pi OS is 156 (bullseye stays at 126). iOS 18, 26 and 27 still get updates. Chrome on Android needs Android 10+. The default target already covers all of them; Vite adds no polyfills. |

---

## 1. Build tool

### What React's docs recommend

| Fact | Source |
|---|---|
| "If you want to build a new app or website with React, we recommend starting with a framework." The page lists Next.js (App Router), React Router (v7) and Expo, plus TanStack Start (Beta) and RedwoodSDK as up-and-coming. | [react.dev: Creating a React App](https://react.dev/learn/creating-a-react-app) |
| "All the frameworks on this page support client-side rendering (CSR), single-page apps (SPA), and static-site generation (SSG). These apps can be deployed to a CDN or static hosting service without a server." | [react.dev: Creating a React App](https://react.dev/learn/creating-a-react-app) |
| Starting from scratch uses a build tool: Vite (`npm create vite@latest my-app -- --template react-ts`), Parcel or Rsbuild. It names React Router and TanStack Router for routing. The trade-off: "going this route is often the same as building your own adhoc framework." | [react.dev: Build a React app from scratch](https://react.dev/learn/build-a-react-app-from-scratch) |
| "Since the build tool you select only supports single page apps (SPAs), you'll need to implement other rendering patterns like server-side rendering (SSR), static site generation (SSG)…" yourself. | [react.dev: Build a React app from scratch](https://react.dev/learn/build-a-react-app-from-scratch) |
| Create React App was deprecated for new apps on 2025-02-14, because it "currently has no active maintainers". It continues "in maintenance mode". Rule of thumb from the same post: "if your app needs routing, you would probably benefit from a framework." | [react.dev blog: Sunsetting Create React App](https://react.dev/blog/2025/02/14/sunsetting-create-react-app) |
| `react-scripts` (what today's Dashboard builds with) was last published as 5.0.1 on 2022-04-12. | [npm: react-scripts](https://www.npmjs.com/package/react-scripts) |
| React 19.3 is the current line (19.3.0 on 2026-09-09; 19.3.1 on npm 2026-10-14). | [react.dev/versions](https://react.dev/versions), [npm: react](https://www.npmjs.com/package/react) |

### Vite

| Fact | Source |
|---|---|
| Latest is 8.4.0, released 2026-11-26. | [vite.dev blog: Vite 8.4](https://vite.dev/blog/announcing-vite8-4), [npm: vite](https://www.npmjs.com/package/vite) |
| Vite 8.0 (2026-03-12) ships Rolldown as its "single, unified, Rust-based bundler", replacing esbuild (dev) and Rollup (build). Vite 8 is about 15 MB larger to install than Vite 7, partly because Lightning CSS became a regular dependency. | [vite.dev blog: Announcing Vite 8](https://vite.dev/blog/announcing-vite8) |
| "Vite requires Node.js version 20.19+, 22.12+." | [vite.dev guide](https://vite.dev/guide/), [npm: vite](https://www.npmjs.com/package/vite) |
| Supported versions: regular patches for 8.4; important fixes and security patches backported to 7.3 and 8.3; security patches only to 6.4 and 8.2. Majors come "usually every year" and "generally align with Node.js EOL schedule". | [vite.dev/releases](https://vite.dev/releases) |
| React templates: `react`, `react-compiler`, `react-ts`, `react-compiler-ts`. | [vite.dev guide](https://vite.dev/guide/) |
| `create-vite` 9.4.0's `react-ts` template: React 19.3.1, `@vitejs/plugin-react` 6.3.0, Vite 8.4.0, TypeScript ~7.0.2, `oxlint` ^1.94.0; scripts `"build": "tsc -b && vite build"`, `"lint": "oxlint"`. | [create-vite template-react-ts/package.json](https://github.com/vitejs/vite/blob/main/packages/create-vite/template-react-ts/package.json) |
| `@vitejs/plugin-react` 6 uses Oxc for the React Refresh transform; "Babel is no longer a dependency". It requires Vite 8 (peer `vite ^8.0.0`). React Compiler is opt-in: `react({ compiler: true })` ("Native React Compiler support is experimental") or a Babel preset. | [vite.dev blog: Announcing Vite 8](https://vite.dev/blog/announcing-vite8), [plugin-react README](https://github.com/vitejs/vite-plugin-react/blob/main/packages/plugin-react/README.md), [npm: @vitejs/plugin-react](https://www.npmjs.com/package/@vitejs/plugin-react) |
| The template's README: "The React Compiler is not enabled on this template because of its impact on dev & build performances." `@vitejs/plugin-react-swc` (4.3.3, SWC-based) is the other official plugin. | [template-react-ts README](https://github.com/vitejs/vite/blob/main/packages/create-vite/template-react-ts/README.md), [npm: @vitejs/plugin-react-swc](https://www.npmjs.com/package/@vitejs/plugin-react-swc) |
| "Vite only performs transpilation on `.ts` files and does **NOT** perform type checking." For builds, run `tsc --noEmit` alongside. `isolatedModules: true` is required. | [vite.dev: Features → TypeScript](https://vite.dev/guide/features) |
| Build output goes to `dist`. "`vite preview` is intended for previewing the build locally and not meant as a production server." | [vite.dev: Deploying a Static Site](https://vite.dev/guide/static-deploy) |
| With an unknown deploy path, set `base: './'` so "all generated URLs [are] relative to each file". | [vite.dev: Building for Production](https://vite.dev/guide/build) |
| Vite+ 1.8.0 (MIT, CLI `vp`) is "one tool combining Vite, Rolldown, Vitest, tsdown, Oxlint, Oxfmt, and Vite Task". | [viteplus.dev](https://viteplus.dev/), [npm: vite-plus](https://www.npmjs.com/package/vite-plus) |

### Does a framework add anything over a plain Vite SPA?

What each option produces for a static server on the Pi, and what it asks of that server:

| | Plain Vite SPA | React Router framework mode, SPA mode | Next.js static export | TanStack Start, SPA mode |
|---|---|---|---|---|
| **Version** | Vite 8.4.0 | React Router 8.5.3 | Next.js 16.4.6 | `@tanstack/react-start` 1.169.7 |
| **Bundler** | Vite (Rolldown) | Vite 7+ | Turbopack (default since 16) or webpack | Vite 8+ or Rsbuild |
| **Static output** | `dist/index.html` + assets | `build/client/index.html` + assets; the root route is rendered at build time | `out/`, one HTML file per route | `/_shell.html` + assets |
| **Server must rewrite deep links?** | Only with history routing; hash routing needs nothing | Yes: "direct all URLs to the `index.html`" | Yes: map `/route` to `route.html` (nginx `try_files` example in the docs) | Yes: rewrite 404s to `/_shell.html` |
| **Hash routing** | Any router's hash mode | `HashRouter` / `createHashRouter`: "Not available with Framework" | Not documented | Not documented for Start |
| **What it adds** | Nothing; you pick the router and the patterns | Type-safe `href` and route modules, route code splitting (`splitRouteModules` on by default in v8), optional pre-rendering per route | HTML per route, Server Components at build time | Type-safe routing from TanStack Router, optional prerendering |
| **Constraints** | | Needs `@react-router/node`; routes must be SSR-safe (no `window` during the first render); only the root route may have a `loader`, unless a route is pre-rendered | No rewrites, redirects, headers, proxy, Server Actions, ISR, default image loader, or dynamic routes without `generateStaticParams` | Server functions need a server; slower first paint than prerendered HTML |
| **Sources** | [vite.dev: static deploy](https://vite.dev/guide/static-deploy), [TanStack Router: history types](https://tanstack.com/router/latest/docs/framework/react/guide/history-types) | [reactrouter.com: SPA Mode](https://reactrouter.com/how-to/spa), [reactrouter.com: Modes](https://reactrouter.com/start/modes), [HashRouter](https://reactrouter.com/api/declarative-routers/HashRouter), [createHashRouter](https://reactrouter.com/api/data-routers/createHashRouter), [CHANGELOG v8.0.0](https://github.com/remix-run/react-router/blob/main/CHANGELOG.md#v800) | [nextjs.org: Static Exports](https://nextjs.org/docs/app/guides/static-exports), [Next.js 16 blog](https://nextjs.org/blog/next-16) | [TanStack Start: SPA mode](https://tanstack.com/start/latest/docs/framework/react/guide/spa-mode), [TanStack Start 1.0 blog](https://tanstack.com/blog/tanstack-start-1-0), [npm: @tanstack/react-start](https://www.npmjs.com/package/@tanstack/react-start) |

More framework facts:

| Fact | Source |
|---|---|
| React Router's own guidance: "Every mode supports any architecture and deployment target, so the question isn't really about if you want SSR, SPA, etc. It's about how much you want to do yourself." Declarative mode suits a data layer that "skips pending states (like local first, background data replication/sync) or has its own abstractions for them". | [reactrouter.com: Picking a Mode](https://reactrouter.com/start/modes) |
| Next.js 16 needs Node 20.9+ and supports Chrome 111+, Edge 111+, Firefox 111+, Safari 16.4+. Turbopack is the default bundler. | [Next.js 16 blog](https://nextjs.org/blog/next-16) |
| TanStack Start 1.0 was declared stable on 2026-10-13. Its overview: "TanStack Start is stable." It needs Vite 8 (peer `vite >=8.0.0`). | [TanStack Start 1.0 blog](https://tanstack.com/blog/tanstack-start-1-0), [TanStack Start overview](https://tanstack.com/start/latest/docs/framework/react/overview), [npm: @tanstack/react-start](https://www.npmjs.com/package/@tanstack/react-start) |

---

## 2. Routing for four screens

| Router | Version | Facts | Source |
|---|---|---|---|
| **React Router** | 8.5.3 (2026-11-24) | v8.0.0 shipped 2026-06-17 as "the first major release on our new planned yearly major release cadence"; v9 is expected around mid-2027, when Node 22 reaches EOL. | [CHANGELOG v8.0.0](https://github.com/remix-run/react-router/blob/main/CHANGELOG.md#v800), [npm: react-router](https://www.npmjs.com/package/react-router) |
| | | Minimums: Node 22.22.0+ (it supports "all Active LTS node versions and only the **latest** minor branch of Maintenance LTS versions"), React 19.2.7+, Vite 7+. ESM-only. | [CHANGELOG v8.0.0](https://github.com/remix-run/react-router/blob/main/CHANGELOG.md#v800) |
| | | `react-router-dom` is removed: import `RouterProvider` from `react-router/dom` and everything else from `react-router`. Today's Dashboard uses `react-router` 6 and `react-router-dom` 6. | [CHANGELOG v8.0.0](https://github.com/remix-run/react-router/blob/main/CHANGELOG.md#v800), [package.json on dev](https://github.com/jensdenbraber/ProjectLars/blob/dev/package.json) |
| | | Three modes. **Declarative** (`<BrowserRouter>` or `<HashRouter>`): URL matching, `<Link>`, `useNavigate`, active states. **Data** (`createBrowserRouter` or `createHashRouter`): adds loaders, actions, pending states. **Framework**: Data mode plus a Vite plugin. | [reactrouter.com: Modes](https://reactrouter.com/start/modes), [HashRouter](https://reactrouter.com/api/declarative-routers/HashRouter), [createHashRouter](https://reactrouter.com/api/data-routers/createHashRouter) |
| | | `HashRouter` "stores the location in the hash portion of the URL so it is not sent to the server." | [HashRouter](https://reactrouter.com/api/declarative-routers/HashRouter) |
| | | The v7 line still gets patches: 7.18.7 on 2026-11-24 (npm dist-tag `version-7`). | [npm: react-router](https://www.npmjs.com/package/react-router?activeTab=versions) |
| **TanStack Router** | 1.170.46 (2026-10-22) | Types are inferred for routes, path params, search params and context. File-based routing (Vite plugin or CLI) and code-based routing can be mixed. Peer React >=18. | [TanStack Router overview](https://tanstack.com/router/latest/docs/framework/react/overview), [npm: @tanstack/react-router](https://www.npmjs.com/package/@tanstack/react-router) |
| | | "Hash routing can be helpful if your server doesn't support rewrites to index.html for HTTP requests." | [TanStack Router: History Types](https://tanstack.com/router/latest/docs/framework/react/guide/history-types) |
| **wouter** | 3.13.0 (2026-09-30) | "a tiny router for modern React and Preact apps that relies on Hooks", "only **2.1 KB** gzipped"; `useHashLocation` for hash routing. Repo pushed 2026-11-27. | [wouter README](https://github.com/molefrog/wouter), [npm: wouter](https://www.npmjs.com/package/wouter) |

---

## 3. Testing

| Fact | Source |
|---|---|
| Vitest 5.1.2 (2026-11-25). 5.0 came out on 2026-09-03 and 5.1 on 2026-11-02. | [vitest.dev blog](https://vitest.dev/blog/), [npm: vitest](https://www.npmjs.com/package/vitest) |
| "Vitest requires Vite >=v6.4.0 and Node >=v22.12.0" (`engines`: `^22.12.0 \|\| ^24.0.0 \|\| >=26.0.0`; peer `vite ^6.4.0 \|\| ^7 \|\| ^8`). "Vitest reads your `vite.config.*` by default." | [vitest.dev guide](https://vitest.dev/guide/), [npm: vitest](https://www.npmjs.com/package/vitest) |
| Vitest 5 changes to know: `clearMocks` defaults to `true`; unawaited async assertions fail the test; Browser Mode locators are strict (`getByText('Item')` no longer matches `Item 1`); `Temporal` is faked with fake timers. | [Announcing Vitest 5.0](https://vitest.dev/blog/vitest-5) |
| "`node` is default environment." `jsdom` and `happy-dom` emulate a browser; happy-dom is "considered to be faster than jsdom, but lacks some API". Per file: `// @vitest-environment jsdom`. | [vitest.dev: Test Environment](https://vitest.dev/guide/environment) |
| jsdom 31.0.1 (2026-11-13) needs Node `^22.22.2 \|\| ^24.15.0 \|\| >=26.0.0`. happy-dom is at 21.0.4 (2026-10-20). | [npm: jsdom](https://www.npmjs.com/package/jsdom), [npm: happy-dom](https://www.npmjs.com/package/happy-dom) |
| Browser Mode lost its `experimental` tag in Vitest 4.0 (2025-10-22). Providers are separate packages: `@vitest/browser-playwright`, `@vitest/browser-webdriverio`, `@vitest/browser-preview`. Vitest 4 also added visual regression testing (`toMatchScreenshot`). | [Announcing Vitest 4.0](https://vitest.dev/blog/vitest-4) |
| Vitest's component-testing guide calls Browser Mode "the recommended approach for component testing". It names `vitest-browser-react` (2.3.0, peer `vitest ^4 \|\| ^5`) and uses `await expect.element()` and `vitest/browser` interactions instead of `@testing-library/user-event`. Playwright is at 1.65.1. | [vitest.dev: Component Testing](https://vitest.dev/guide/browser/component-testing), [npm: vitest-browser-react](https://www.npmjs.com/package/vitest-browser-react), [npm: playwright](https://www.npmjs.com/package/playwright) |
| `@testing-library/react` 16.3.3 (2026-08-27): peers React 18 or 19 and `@testing-library/dom ^10` (10.4.2). `@testing-library/user-event` is at 14.6.13. | [npm: @testing-library/react](https://www.npmjs.com/package/@testing-library/react), [GitHub releases](https://github.com/testing-library/react-testing-library/releases) |
| `@testing-library/jest-dom` 8.0.0 (2026-11-19): "Support for vitest versions lower than 5 has been removed." 7.0.0 (2026-07-20) made `@testing-library/dom` a required peer and set Node 22 as the minimum. | [jest-dom v8.0.0](https://github.com/testing-library/jest-dom/releases/tag/v8.0.0), [jest-dom v7.0.0](https://github.com/testing-library/jest-dom/releases/tag/v7.0.0) |
| Rsbuild's test runner Rstest is at 0.12.6 (pre-1.0). | [npm: @rstest/core](https://www.npmjs.com/package/@rstest/core) |

---

## 4. Linting, formatting and TypeScript

### TypeScript 7 and the lint split

| Fact | Source |
|---|---|
| TypeScript 7.0 was announced 2026-07-08: a native Go port, installed as plain `typescript` with a `tsc` binary. Latest is 7.0.2; the 6.x line ends at 6.0.3 (2026-04-16). | [Announcing TypeScript 7.0](https://devblogs.microsoft.com/typescript/announcing-typescript-7-0/), [npm: typescript](https://www.npmjs.com/package/typescript?activeTab=versions) |
| TypeScript 7.0 "does not ship with an API"; a new API is expected in 7.1. Tools that import `typescript` directly should run TypeScript 6 side by side through npm aliases (`typescript@npm:@typescript/typescript6`). | [Announcing TypeScript 7.0](https://devblogs.microsoft.com/typescript/announcing-typescript-7-0/) |
| TS 7 defaults: `strict` on, `module` `esnext`, `types` empty. It removes `target: es5`, `baseUrl`, and `node10`/`classic` module resolution. | [Announcing TypeScript 7.0](https://devblogs.microsoft.com/typescript/announcing-typescript-7-0/) |
| typescript-eslint 8.74.0 (2026-11-23) has peer `typescript >=4.8.4 <6.1.0`. With TS 7 it stops with "typescript-eslint does not support TS 7.0." The tracking issue for TS 7 is open; the experimental tsgo backend "is not yet ready for use". | [npm: typescript-eslint](https://www.npmjs.com/package/typescript-eslint), [typescript-eslint #13196](https://github.com/typescript-eslint/typescript-eslint/issues/13196), [#10940](https://github.com/typescript-eslint/typescript-eslint/issues/10940), [#13181](https://github.com/typescript-eslint/typescript-eslint/issues/13181) |
| Since 2026-06-15, `create-vite`'s React templates default to Oxlint, with ESLint as an option. Since 2026-10-27 they use TS 7, but "react-ts (use TS 6 only when ESLint option is used)". | [vite PR #22638](https://github.com/vitejs/vite/pull/22638), [vite PR #23910](https://github.com/vitejs/vite/pull/23910) |

### Linters and formatters

| Tool | Version | Facts | Source |
|---|---|---|---|
| **ESLint** | 10.16.0 (2026-11-27) | v10.0.0 (2026-02-06): "the eslintrc config system has been completely removed". Node `^20.19.0 \|\| ^22.13.0 \|\| >=24`. 9.x is on the `maintenance` tag (9.39.5). | [ESLint v10.0.0 released](https://eslint.org/blog/2026/02/eslint-v10.0.0-released/), [npm: eslint](https://www.npmjs.com/package/eslint) |
| `eslint-plugin-react-hooks` | 7.1.1 | Official. The `recommended` preset covers `rules-of-hooks`, `exhaustive-deps` and React Compiler diagnostics (`purity`, `refs`, `set-state-in-effect`, `immutability`, …). These "can be used even if your app hasn't adopted the compiler yet". Flat config: `reactHooks.configs.flat.recommended`. | [react.dev: eslint-plugin-react-hooks](https://react.dev/reference/eslint-plugin-react-hooks), [plugin README](https://github.com/facebook/react/blob/main/packages/eslint-plugin-react-hooks/README.md) |
| `eslint-plugin-react-refresh` | 0.5.8 | Peer ESLint 9 or 10. | [npm](https://www.npmjs.com/package/eslint-plugin-react-refresh) |
| **Oxlint** | 1.95.0 (2026-11-23) | v1.0 stable on 2025-06-10. More than 870 rules, including React, Vitest, jsx-a11y and TypeScript. Its docs recommend "Replace ESLint (recommended for most projects)", or running both with `eslint-plugin-oxlint`. | [Oxlint v1.0 Stable](https://oxc.rs/blog/2025-06-10-oxlint-stable), [Oxlint docs](https://oxc.rs/docs/guide/usage/linter.html), [npm: oxlint](https://www.npmjs.com/package/oxlint) |
| | | JS plugins (for existing ESLint plugins) "are currently in alpha". `eslint-plugin-react-hooks` is in their conformance tests, but natively built-in rules "are generally preferred". | [Oxlint JS plugins](https://oxc.rs/docs/guide/usage/linter/js-plugins.html) |
| | | Type-aware linting runs on `tsgolint` (TS 7 Go) or `tsrs` (Rust port, announced 2026-11-17, not called stable). | [Oxlint docs](https://oxc.rs/docs/guide/usage/linter.html), [tsrs blog](https://oxc.rs/blog/2026-11-17-faster-type-aware-linting-with-tsrs) |
| | | The Vite template's `.oxlintrc.json` turns on `react/rules-of-hooks` (error) and `react/only-export-components` (warn). | [template _oxlintrc.json](https://github.com/vitejs/vite/blob/main/packages/create-vite/template-react-ts/_oxlintrc.json) |
| **Biome** | 2.6.9 (2026-11-24) | Linter and formatter. v2.6 (2026-10-15) added Markdown, YAML and SCSS. The React domain (`useExhaustiveDependencies`, `useHookAtTopLevel`, …) switches on when `react >=16.0.0` is a dependency; the Test domain switches on with `vitest`; the Types domain adds `noFloatingPromises` and similar rules. | [Biome blog](https://biomejs.dev/blog/), [Biome linter domains](https://biomejs.dev/linter/domains/), [npm](https://www.npmjs.com/package/@biomejs/biome) |
| **Prettier** | 3.10.1 (2026-11-12) | 4.0 is still alpha (`4.0.0-alpha.13`, 2025-11-18). | [npm: prettier](https://www.npmjs.com/package/prettier?activeTab=versions) |
| **Oxfmt** | 0.80.0 (2026-11-23) | Beta since 2026-02-24. "Tested against Prettier's own test suite"; "unexpected differences are treated as bugs". The Oxc Q4 2026 plan aims "to release Oxfmt v1.0" and says it still depends on Prettier for some languages. | [Oxfmt Beta](https://oxc.rs/blog/2026-02-24-oxfmt-beta), [Oxfmt docs](https://oxc.rs/docs/guide/usage/formatter.html), [Oxc Q4 2026 plan](https://github.com/oxc-project/oxc/issues/28275) |

---

## 5. MQTT over WebSockets in the browser

### MQTT.js (`mqtt`)

| Fact | Source |
|---|---|
| Latest is 5.16.1 (2026-10-14). The repo was last pushed 2026-11-27, is not archived, and its README badge reads "Maintained? yes". | [GitHub releases](https://github.com/mqttjs/MQTT.js/releases), [README](https://github.com/mqttjs/MQTT.js/blob/main/README.md), [npm: mqtt](https://www.npmjs.com/package/mqtt) |
| "The only protocol supported in browsers is MQTT over WebSockets, so you must use `ws://` or `wss://` protocols." Browsers hide many WebSocket errors, "so listening for `client.on('error')` may not catch all the errors you would get in NodeJS env." | [README → Browser](https://github.com/mqttjs/MQTT.js/blob/v5.16.1/README.md#browser) |
| "Starting from MQTT.js > 5.2.0 you can import mqtt in your code like this: `import mqtt from 'mqtt'`. This will be automatically handled by your bundler." "It is tested working with all bundlers like Webpack, Vite and React." | [README → Bundle](https://github.com/mqttjs/MQTT.js/blob/v5.16.1/README.md#bundle) |
| The package's `exports` send the `browser` + `import` condition to `./dist/mqtt.esm.js`. Its `browser` field maps `fs`, `net` and `tls` to `false`. | `npm view mqtt exports browser`, [npm: mqtt](https://www.npmjs.com/package/mqtt) |
| `dist/` is built with esbuild, `platform: 'browser'`, using `esbuild-plugin-polyfill-node` for `readable-stream` and a `process` shim, with `socks` stubbed out. The polyfills ship inside the bundle. | [esbuild.js](https://github.com/mqttjs/MQTT.js/blob/main/esbuild.js) |
| Vite's default client `resolve.conditions` are `['module', 'browser', 'development\|production']`, so a Vite client build picks the `browser` export. "Vite does not automatically polyfill Node.js modules." | [vite.dev: Shared Options](https://vite.dev/config/shared-options), [vite.dev: Troubleshooting](https://vite.dev/guide/troubleshooting) |
| In the published 5.16.1, `dist/mqtt.esm.js` has only a default export, so `import { connect } from "mqtt"` (which the README also documents) fails in browser bundles. The fix, PR #2082, was merged 2026-10-20 but is not in a release yet (issue #2074 is still open). | [issue #2074](https://github.com/mqttjs/MQTT.js/issues/2074), [PR #2082](https://github.com/mqttjs/MQTT.js/pull/2082), [compare v5.16.1...main](https://github.com/mqttjs/MQTT.js/compare/v5.16.1...main) |
| Size: the v6 roadmap gives the v5 browser bundle as 368 KB minified with about 75 transitive dependencies. It plans a smaller, tree-shakeable v6 (open, no date). | [issue #2038: Roadmap v6](https://github.com/mqttjs/MQTT.js/issues/2038) |

#### Build check: mqtt.js under Vite 8

Run on 2026-11-28 with Vite 8.4.0, mqtt 5.16.1 and Node 22.21.1, in a bare project with no plugins and no polyfills:

- `import mqtt from 'mqtt'` + `mqtt.connect('ws://raspberrypi4:9001', { manualConnect: true })` builds: `dist/assets/index-*.js 330.69 kB │ gzip: 99.04 kB`. The bundle contains `new Worker` (from `worker-timers`, see below).
- `import { connect } from 'mqtt'` fails: `[MISSING_EXPORT] "connect" is not exported by "node_modules/mqtt/dist/mqtt.esm.js".`

Today's Dashboard carries a `url` dependency next to `mqtt` ([package.json on dev](https://github.com/jensdenbraber/ProjectLars/blob/dev/package.json)). The check above needed no such package under Vite.

#### Reconnect behaviour

| Fact | Source |
|---|---|
| `reconnectPeriod`: default `1000` ms, the "interval between two reconnections"; `0` disables reconnecting. The README describes a fixed interval only, with no backoff option. | [README → About Reconnection](https://github.com/mqttjs/MQTT.js/blob/v5.16.1/README.md#about-reconnection) |
| Reconnects happen "only … after either a connection timeout, or after a successful connection". A CONNACK refusal does not trigger them unless `reconnectOnConnackError: true`. Since 5.16.0 "a refused CONNACK now always closes the socket". | [README](https://github.com/mqttjs/MQTT.js/blob/v5.16.1/README.md#about-reconnection), [v5.16.0 release](https://github.com/mqttjs/MQTT.js/releases/tag/v5.16.0) |
| Other defaults: `connectTimeout` 30 s; `keepalive` 60 s (`0` disables); `resubscribe` true (topics are subscribed again after a reconnect); `clean` true; `queueQoSZero` true ("if connection is broken, queue outgoing QoS zero messages"). | [README → mqtt.Client options](https://github.com/mqttjs/MQTT.js/blob/v5.16.1/README.md#mqttclientstreambuilder-options) |
| Events: `connect` (also on reconnection), `reconnect` ("when a reconnect starts"), `close`, `offline`, `disconnect` (MQTT 5), `error`, `end`. Property `client.reconnecting`. | [README → events](https://github.com/mqttjs/MQTT.js/blob/v5.16.1/README.md#event-connect) |
| In a browser, `timerVariant: 'auto'` uses `worker-timers` (timers in a Web Worker) for keepalive pings, and native timers elsewhere. An older issue covers Chrome's intensive timer throttling of keepalives. | [src/lib/get-timer.ts](https://github.com/mqttjs/MQTT.js/blob/v5.16.1/src/lib/get-timer.ts), [issue #1257](https://github.com/mqttjs/MQTT.js/issues/1257) |
| 5.16.1 fixes: "reconnect instead of ending a client whose stream is already destroyed" and "schedule browser process.nextTick with queueMicrotask". | [v5.16.1 release](https://github.com/mqttjs/MQTT.js/releases/tag/v5.16.1) |
| Relative WebSocket URLs such as `/mqtt` work since 5.15.2. The client picks `wss` when the page is HTTPS, otherwise `ws`. | [PR #2049](https://github.com/mqttjs/MQTT.js/pull/2049), [v5.15.2 release](https://github.com/mqttjs/MQTT.js/releases/tag/v5.15.2) |
| The default client id is `'mqttjs_' + Math.random().toString(16)…`, so it needs no secure-context API. | [src/lib/client.ts](https://github.com/mqttjs/MQTT.js/blob/v5.16.1/src/lib/client.ts) |

#### Security

| Fact | Source |
|---|---|
| 5.16.0 (2026-09-16) fixed six advisories (four High) that a misbehaving broker can reach: "everything `<= 5.15.2` is affected, including the v4 line, and there is no backport." | [v5.16.0 release](https://github.com/mqttjs/MQTT.js/releases/tag/v5.16.0) |
| Two more advisories were fixed on `main` on 2026-11-26 and are not yet released: GHSA-vp96-jq7h-5x6g (no fallback to a transport without TLS) and GHSA-c7vh-4qgc-w67h (close the connection when a packet fails to parse). | [compare v5.16.1...main](https://github.com/mqttjs/MQTT.js/compare/v5.16.1...main) |
| Today's Dashboard locks `mqtt` at 5.1.3. | [package-lock.json on dev](https://github.com/jensdenbraber/ProjectLars/blob/dev/package-lock.json) |

### Alternatives

| Library | Version | Status | Source |
|---|---|---|---|
| Eclipse Paho JavaScript (`paho-mqtt`) | 1.1.0 (npm 2018-11-22; GitHub release 2018-07-24) | Last code commit 2019-06-04 (only Eclipse metadata in 2024-01); 101 open issues; not archived | [npm](https://www.npmjs.com/package/paho-mqtt), [repo](https://github.com/eclipse-paho/paho.mqtt.javascript) |
| `u8-mqtt` | 0.6.7 (2026-01-02) | Zero dependencies; MQTT 3.1.1 and 5; "support QOS-0 and QOS-1" (no QoS 2); one maintainer, 63 stars | [README](https://github.com/shanewholloway/js-u8-mqtt), [npm](https://www.npmjs.com/package/u8-mqtt) |
| `precompiled-mqtt`, `mqtt-browser`, `async-mqtt` | 4.3.14-beta (2022), 4.3.7 (2023), 2.6.3 (2022) | No release since; built for the v4 era. mqtt.js 5 ships its own browser bundle and promise API (`connectAsync`, `publishAsync`, …) | [npm: precompiled-mqtt](https://www.npmjs.com/package/precompiled-mqtt), [npm: mqtt-browser](https://www.npmjs.com/package/mqtt-browser), [npm: async-mqtt](https://www.npmjs.com/package/async-mqtt), [README → API](https://github.com/mqttjs/MQTT.js/blob/v5.16.1/README.md#api) |

---

## 6. Browser targets

### What the build emits

| Fact | Source |
|---|---|
| Vite 8's default `build.target` is `'baseline-widely-available'`: "Specifically, it is `['chrome111', 'edge111', 'firefox114', 'safari16.4', 'ios16.4']`." `build.cssTarget` defaults to the same. | [vite.dev: Build Options](https://vite.dev/config/build-options) |
| "By default, Vite only handles syntax transforms and does not cover polyfills." Older browsers need `@vitejs/plugin-legacy` (8.2.4). A module-preload polyfill is injected by default. | [vite.dev: Building for Production](https://vite.dev/guide/build), [vite.dev: Build Options](https://vite.dev/config/build-options), [npm](https://www.npmjs.com/package/@vitejs/plugin-legacy) |

### Panel (Chromium on Raspberry Pi OS)

| Fact | Source |
|---|---|
| Raspberry Pi OS (64-bit), 2026-10-06: Debian 13 (trixie), kernel 6.18. The Legacy image is Debian 12 (bookworm). Both list the Pi 4B. | [raspberrypi.com: Operating systems](https://www.raspberrypi.com/software/operating-systems/), [release notes](https://downloads.raspberrypi.com/raspios_arm64/release_notes.txt) |
| Raspberry Pi's apt archive (index dated 2026-11-27) has `chromium` 156.0.8078.108 for trixie and bookworm, on both arm64 and armhf. On bullseye, `chromium-browser` stops at 126.0.6478.164. | [trixie arm64 Packages](https://archive.raspberrypi.com/debian/dists/trixie/main/binary-arm64/Packages.gz), [bookworm arm64 Packages](https://archive.raspberrypi.com/debian/dists/bookworm/main/binary-arm64/Packages.gz), [bullseye arm64 Packages](https://archive.raspberrypi.com/debian/dists/bullseye/main/binary-arm64/Packages.gz) |
| Upstream Chrome stable on Linux was 158.0.8127.88 on 2026-11-23. | [Chromium Dash](https://chromiumdash.appspot.com/releases?platform=Linux) |

### Phones

| Fact | Source |
|---|---|
| iOS 27.2.1, iOS 26.7.3 and iOS 18.7.12 all got security updates on 2026-11-09. iOS 18.7.12 covers iPhone XS, XS Max and XR. | [Apple security releases](https://support.apple.com/en-us/100100) |
| App Store guideline 2.5.6: "Apps that browse the web must use the appropriate WebKit framework and WebKit JavaScript", with an entitlement for alternative engines in the EU and Japan. So Chrome on an iPhone renders with WebKit outside those regions. | [App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) |
| Chrome on Android needs Android 10 or later; Chrome 138 was the last version for Android 8 and 9. | [Chrome system requirements](https://support.google.com/chrome/a/answer/7100626?hl=en), [Chrome Releases](https://chromereleases.googleblog.com/2025/08/chrome-for-android-update_01416888669.html) |
| Chrome for Android stable: 158.0.8127.93, with 159.0.8154.33 rolling out (2026-11-24). | [Chromium Dash](https://chromiumdash.appspot.com/releases?platform=Android) |

### Plain HTTP on a LAN

| Fact | Source |
|---|---|
| Over a non-secure origin (plain `http://` to a LAN address), secure-context-only features are unavailable: Service Workers, Notifications, Push, Screen Wake Lock, Web Share, Web Crypto, Async Clipboard and more. | [MDN: Features restricted to secure contexts](https://developer.mozilla.org/en-US/docs/Web/Security/Secure_Contexts/features_restricted_to_secure_contexts) |
| `crypto.randomUUID()`: "This feature is available only in secure contexts (HTTPS), in some or all supporting browsers." | [MDN: Crypto.randomUUID](https://developer.mozilla.org/en-US/docs/Web/API/Crypto/randomUUID) |
| WebSocket is Baseline "Widely available … since July 2015". | [MDN: WebSocket](https://developer.mozilla.org/en-US/docs/Web/API/WebSocket) |

HTTP versus HTTPS on Phones, manifests and service workers are the subject of [Opening the Dashboard app-like on a Phone over local Wi-Fi](https://github.com/jensdenbraber/ProjectLars/issues/82).

---

## 7. Node.js for the toolchain

The Pi serves only static files; Node is needed on the development machines and in CI.

| Fact | Source |
|---|---|
| Node 20 reached EOL on 2026-04-30. Node 22 is Maintenance LTS until 2027-04-30, and Node 24 until 2028-04-30. Node 26 ("Lithium") has been Active LTS since 2026-10-28, with EOL on 2029-04-30. Latest releases: 26.13.1, 24.22.3, 22.23.5. | [nodejs/Release schedule.json](https://github.com/nodejs/Release/blob/main/schedule.json), [nodejs.org/dist/index.json](https://nodejs.org/dist/index.json) |
| Node minimums: Vite `^20.19.0 \|\| >=22.12.0`; Vitest `^22.12.0 \|\| ^24 \|\| >=26`; React Router 8 `>=22.22.0`; jsdom 31 `^22.22.2 \|\| ^24.15.0 \|\| >=26`; ESLint 10 `^20.19.0 \|\| ^22.13.0 \|\| >=24`; `jest-dom` 7+ needs Node 22. | npm `engines` on [vite](https://www.npmjs.com/package/vite), [vitest](https://www.npmjs.com/package/vitest), [react-router](https://www.npmjs.com/package/react-router), [jsdom](https://www.npmjs.com/package/jsdom), [eslint](https://www.npmjs.com/package/eslint); [jest-dom v7.0.0](https://github.com/testing-library/jest-dom/releases/tag/v7.0.0) |
| The development machine used for this research runs Node 22.21.1. That is enough for Vite and Vitest but below the minimums of React Router 8 and jsdom 31. | local `node --version` |

---

## Sources that disagree, and what could not be verified

- **react.dev lags its ecosystem.** "Creating a React App" still says "React Router (v7)" and "TanStack Start (Beta)". React Router 8 has been out since 2026-06-17 and TanStack Start 1.0 has been stable since 2026-10-13.
- **mqtt.js README against its bundle.** The README documents `import { connect } from "mqtt"`, but the browser bundle of 5.16.1 has no named exports; see the build check. A release with the fix (and with two security fixes) is pending.
- **Vite+ says "1.0 is here"**, but it bundles Oxfmt, which is still a 0.x beta.
- **Not verified: MQTT.js under Vitest's `jsdom` environment.** Unknown which build Vitest resolves (`dist/mqtt.esm.js` or the Node build), and whether `worker-timers` works under jsdom. A 2024 Jest + jsdom report got an empty import ([#1838](https://github.com/mqttjs/MQTT.js/issues/1838)); a bot closed it as stale. Not reproduced with Vitest.
- **Not verified: WebSocket behaviour when a Phone backgrounds the Dashboard** (iOS and Android suspending pages). Relevant to [Opening the Dashboard app-like on a Phone over local Wi-Fi](https://github.com/jensdenbraber/ProjectLars/issues/82) and [Live-state layer: from MQTT to Readings and control states](https://github.com/jensdenbraber/ProjectLars/issues/86).
- **Not verified: whether the Pi's static server can rewrite deep links to `index.html`.** History routing and every framework option need it; hash routing does not. That is the subject of [Serving the app and running a kiosk on a Raspberry Pi](https://github.com/jensdenbraber/ProjectLars/issues/83).
- **Unknown: which Raspberry Pi OS the Pi in Lars runs**, and so which Chromium the Panel has (156 on bookworm or trixie, 126 on bullseye). Both clear Vite's default target of Chrome 111. [Survey the Pi and Panel in Lars](https://github.com/jensdenbraber/ProjectLars/issues/84) will tell.
- **Not covered:** Parcel and Rsbuild in depth; router bundle sizes; the simulated broker for tests.
