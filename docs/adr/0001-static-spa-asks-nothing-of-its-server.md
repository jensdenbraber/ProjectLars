---
status: accepted
---

# The Dashboard is a plain static SPA that asks nothing of its server

The Dashboard is served from the Pi in Lars with no internet, to the Panel and to Phones. Its only live data comes from the MQTT broker, straight from the browser. We build it as a plain Vite single-page app with no React framework, and route with React Router's hash routing (`#/water`). The build output is static files that any web server can serve as-is: no server rendering, and no rewriting URLs to `index.html` for deep links.

React's docs recommend starting with a framework. We don't, because for static files on a LAN a framework adds little and each option takes something away: React Router framework mode drops hash routing, Next.js static export leaves Vite (and Vitest's shared config), and TanStack Start's SPA mode needs the server to rewrite 404s. Hash URLs look odd, but nobody sees them: the Panel runs a kiosk and Phones open the Dashboard from a home-screen icon. In return, the choice of server on the Pi (Caddy, nginx, lighttpd) carries no routing requirement, and a reload on any screen works whatever serves the files.

## Considered options

- **History routing** (`/water`): cleaner URLs, but every server on the Pi would need an `index.html` fallback, and a missing fallback breaks reloads on every screen except the Overview.
- **A framework** (React Router framework mode with `ssr:false`, Next.js static export, TanStack Start SPA mode): see above.

## Consequences

- Switching to history routing later is a small code change, but it adds a fallback requirement to the Pi's server configuration.
- Moving to a framework later means reworking the entry point, routing and build, so it should come from a real need (such as server-side logic on the Pi), not from following React's default advice.

Decided in [Toolchain and repo layout for the fresh Dashboard](https://github.com/jensdenbraber/ProjectLars/issues/85).
