# Serving the app and running a kiosk on a Raspberry Pi

Research for [Serving the app and running a kiosk on a Raspberry Pi](https://github.com/jensdenbraber/ProjectLars/issues/83), on the map [Dashboard technology plan](https://github.com/jensdenbraber/ProjectLars/issues/80).

**Question:** On a Raspberry Pi 4 running current Raspberry Pi OS, what are the options for:

1. **Serving a static web app** next to the Mosquitto broker: Mosquitto's own `http_dir` on its WebSocket listener, Caddy, nginx, lighttpd, or others. Compare footprint, HTTPS support, config effort and reliability.
2. **Running a kiosk browser on the Panel** (a 1024×600 touchscreen): which browser, autostart on boot under the current desktop stack (Wayland/labwc vs X11), hiding the cursor, preventing screen blanking, touch-only use, and recovering by itself after a browser crash or a power cut.
3. **Screen backlight control** from software on the Pi, in general terms (DSI vs HDMI panels), as input for later night behaviour.

**Researched:** 2026-11-28, from primary sources only: Raspberry Pi documentation, release notes, image manifests and apt archive; Raspberry Pi's own packaging source; Debian package indexes and packaging; upstream docs and source for Mosquitto, Caddy, nginx, lighttpd, labwc, Chromium; WHATWG/W3C specs; Linux kernel docs. **Nothing was run on the Pi or the Panel in Lars.** Everything that depends on that hardware is listed under [What only the Pi and Panel in Lars can answer](#what-only-the-pi-and-panel-in-lars-can-answer).

**Facts only.** No choice is made here. That's for [Serving the Dashboard to the Panel and Phones](https://github.com/jensdenbraber/ProjectLars/issues/88), [Running the Dashboard on the Panel](https://github.com/jensdenbraber/ProjectLars/issues/89) and [Night behaviour](https://github.com/jensdenbraber/ProjectLars/issues/73).

**Sources read (pinned where they're code):**

| Shorthand | Source |
|---|---|
| **RN** | [Raspberry Pi OS release notes](https://downloads.raspberrypi.com/raspios_arm64/release_notes.txt) (arm64, latest entry 2026-10-06) |
| **IMG** | [Installed-package list of the 2026-10-06 image](https://downloads.raspberrypi.com/raspios_arm64/images/raspios_arm64-2026-10-06/2026-10-06-raspios-trixie-arm64.info) (`raspios-trixie-arm64`, desktop) |
| **RPA** | [Raspberry Pi apt archive index, trixie arm64](http://archive.raspberrypi.com/debian/dists/trixie/main/binary-arm64/Packages.gz), fetched 2026-11-28 |
| **DEB** | [Debian trixie arm64 package index](https://deb.debian.org/debian/dists/trixie/main/binary-arm64/Packages.xz) and `madison` version lookups, e.g. [mosquitto](https://qa.debian.org/madison.php?package=mosquitto), fetched 2026-11-28 |
| **RC** | `raspi-config` @ [`22cea75`](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config) (branch `trixie`, 2026-11-06) |
| **RM** | `rpd-metas` @ [`48045e2`](https://github.com/raspberrypi-ui/rpd-metas/tree/48045e25a815ca6d4c69fd6e3bcdce25e7b8824f): the Raspberry Pi Desktop metapackages and their labwc session config |
| **LW** | labwc [`0.20.2`](https://github.com/labwc/labwc/tree/0.20.2) (the version in RPA) |
| **CR** | Chromium `main` @ [`b30c3fa`](https://chromium.googlesource.com/chromium/src/+/b30c3fa92f5a9ec909062573a833ddba94ea9737) (2026-11-28) |
| **DOCS** | Raspberry Pi documentation (rendered pages, source @ [`fe7c672`](https://github.com/raspberrypi/documentation/tree/fe7c672593752469d928e89f8d87d99bb6bc0a25)) |

---

## Answer in brief

**Current Raspberry Pi OS (as of 2026-11-28)**
- The latest image is dated **2026-10-06**: Debian 13 "trixie", kernel 6.18 ([downloads page](https://www.raspberrypi.com/software/operating-systems/), RN).
- The desktop runs on **Wayland with the labwc compositor** by default. **X11 with Openbox** is the only alternative in `raspi-config`. Wayfire is gone from `raspi-config` and has been dropped from several Control Centre panels (RC [L2767–L2772](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L2767-L2772); RN 2026-09-15).
- **None of the web servers is preinstalled.** Chromium 154, Firefox 157 and Python 3.13 are (IMG).

**1. Serving the app**
- **Mosquitto `http_dir`** works with Debian trixie's Mosquitto 2.0.21, which is built with libwebsockets. But it **sends no `Content-Type` header**. By spec a browser then refuses `<script type="module">` code (Mosquitto source; [HTML spec](https://html.spec.whatwg.org/multipage/webappapis.html#fetch-a-single-module-script)).
  - Mosquitto 2.1 deprecates `http_dir` on WebSocket listeners: "will be removed in version 3.0" ([man page](https://mosquitto.org/man/mosquitto-conf-5.html)).
  - Debian's next release builds 2.1 with its built-in WebSockets, which can't serve files on that listener.
- **Caddy, nginx and lighttpd** all set `Content-Type` from the file extension. All three can serve a single-page app with a fallback to `index.html`, and all three can terminate TLS in front of the broker's `ws://`.
  - **Only Caddy** issues HTTPS certificates by itself. For LAN names and IP addresses it uses its own local CA.
  - **Debian trixie's Caddy is 2.6.2**, from 2022 (security-patched). Current upstream is 2.11.9, available for arm64 from Caddy's own apt repo.
- **Restart after a crash differs per server.** The shipped systemd units restart Mosquitto and lighttpd on failure (`Restart=on-failure`). The nginx and Caddy units don't.
- **HTTPS matters for Phones, not for the Panel.**
  - A Phone loading `http://raspberrypi4` is not a secure context: no service worker, and Chrome's install criteria require HTTPS.
  - A Chromium on the Pi loading `http://localhost` **is** a secure context.

**2. Kiosk on the Panel**
- **Browser:** Chromium is preinstalled and has documented kiosk switches (`--kiosk`, `--noerrdialogs`, `--hide-crash-restore-bubble`, `--incognito`, `--app=`). Raspberry Pi's own kiosk tutorial uses Chromium with `--kiosk`.
  - Raspberry Pi has since changed its desktop metapackage to install a **browser chooser** instead of Chromium and Firefox. A future image may not have Chromium preinstalled (RM).
- **Autostart:**
  - Desktop autologin is a `raspi-config` option.
  - Under labwc, `~/.config/labwc/autostart` runs **in addition to** the system one, because Raspberry Pi starts labwc with `--merge-config` (RM).
  - Raspberry Pi's kiosk tutorial uses that file.
- **Cursor:**
  - labwc ≥ 0.8.2 hides the pointer on the first touch and keeps it hidden until real mouse input (LW source).
  - Until the first touch it is visible. labwc 0.8.4+ also has a `HideCursor` action.
  - Raspberry Pi's docs say there is "no global setting" for cursor visibility.
- **Screen blanking:**
  - When enabled, it's a `swayidle … wlopm --off` line in `~/.config/labwc/autostart`. The default timeout is 600 s.
  - With no such line, nothing blanks the screen (RC).
  - From the sources read, a fresh image has no such line. Not confirmed on hardware.
- **Touch:**
  - Raspberry Pi's `autotouch` (run at every login) adds `mouseEmulation="yes"` for a single touchscreen. So by default touches reach Chromium as **mouse clicks and drags, not touch events**.
  - The on-screen keyboard (squeekboard) appears automatically on text input when a touchscreen is present.
- **Crash and power-cut recovery:**
  - Nothing restarts a kiosk browser by default.
  - Raspberry Pi's session uses an internal helper, `lwrespawn`, that re-runs a command one second after it exits.
  - Chromium's "restore pages?" prompt after an unclean exit is suppressed by `--hide-crash-restore-bubble`.
  - The read-only **overlay file system** (`raspi-config`) protects the SD card from power cuts, but discards all writes on reboot.

**3. Backlight**
- **DSI panels** with a kernel backlight driver appear in `/sys/class/backlight/<name>/` with `brightness`, `max_brightness` and `bl_power` (kernel ABI).
  - Raspberry Pi OS makes `brightness` writable for the `video` group. Its Screens tool uses exactly this file.
  - Turning the output off (DPMS, `wlopm --off`) also typically turns a DSI panel's backlight off.
- **HDMI panels** have no Linux backlight device.
  - The options are **DDC/CI** via `ddcutil`, which only works if the panel implements it, or switching the output off (`wlopm --off` / `wlr-randr --off`).
  - What the panel then does with its backlight is up to the panel.

**Open caveats** (detail at the end):
- **The actual hardware:** which OS and session the Pi runs, which Mosquitto, and whether the Panel is DSI or HDMI and which model.
- **The clock:** the Pi 4 has no real-time clock, and the image has no `fake-hwclock`. With no internet the clock resumes from the last saved time. That affects locally issued HTTPS certificates (Caddy's default leaf lifetime is 12 h) and anything that compares timestamps.
- **The first touch on a blanked screen:** by labwc's source it both wakes the screen and is delivered to the app. Not tested.

---

## What "current Raspberry Pi OS" means here

| Fact | Source |
|---|---|
| Latest Raspberry Pi OS image: **2026-10-06**, "A port of Debian Trixie with the Raspberry Pi Desktop", Debian 13 (trixie), kernel 6.18 | [Operating systems page](https://www.raspberrypi.com/software/operating-systems/); RN |
| A "Legacy" edition based on Debian 12 (bookworm) is also published with the same date | [Operating systems page](https://www.raspberrypi.com/software/operating-systems/) |
| Raspberry Pi does not support upgrading a running Bookworm image to Trixie in place; a clean flash is "the recommended method" | [Trixie launch post](https://www.raspberrypi.com/news/trixie-the-new-version-of-raspberry-pi-os/) (2025-10-02) |
| Desktop history: Wayfire (Wayland) on Pi 4/5 from 2023-10-10; labwc default on all models from 2024-10-22; Trixie launch 2025-10-01 shipped labwc 0.8.4; 2026-09-15 "labwc and wlroots updated to version 0.20" and "Support for wayfire removed from Screens, Mouse and Keyboard panels in Control Centre" | RN |
| Existing Bookworm installs on Wayfire were **not** switched to labwc automatically; users were prompted and could stay on Wayfire or X11 | [A new release of Raspberry Pi OS](https://www.raspberrypi.com/news/a-new-release-of-raspberry-pi-os/) (Oct 2024) |
| `raspi-config` → *A7 Wayland* offers only `W1 X11` ("Openbox window manager with X11 backend") and `W2 Labwc` ("Labwc window manager with Wayland backend") | RC [L2767–L2772](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L2767-L2772), [L4162](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L4162) |
| Installing the Wayland desktop metapackage selects labwc (`raspi-config nonint do_wayland W2`) | RM [`debian/rpd-wayland-core.postinst`](https://github.com/raspberrypi-ui/rpd-metas/blob/48045e25a815ca6d4c69fd6e3bcdce25e7b8824f/debian/rpd-wayland-core.postinst) |
| Versions in the 2026-10-06 image: `labwc 0.20.2-1~bpo13+1`, `chromium 154.0.8037.92`, `firefox 157.0`, `swayidle 1.8.0`, `wlopm 0.1.0`, `wlr-randr 0.4.1`, `kanshi 1.5.1`, `squeekboard 1.43.1`, `autotouch 0.1`, `lightdm 1.32.0`, `systemd-timesyncd 257.13`, `python3 3.13.5`, `i2c-tools 4.4` | IMG |
| **Not** in the image: `mosquitto`, `caddy`, `nginx`, `lighttpd`, `apache2`, `fake-hwclock`, `chrony`, `ddcutil`, `brightnessctl`, `wtype`, `unclutter` | IMG |
| The archive now has `chromium 156.0.8078.108`; `rpd-common 1.39` (newer than the image's 1.33) depends on `brightnessctl` | RPA; RM [`debian/control` L8–L15](https://github.com/raspberrypi-ui/rpd-metas/blob/48045e25a815ca6d4c69fd6e3bcdce25e7b8824f/debian/control#L8-L15) |

---

## 1. Serving the static app

### Comparison

All sizes are the `Installed-Size` of the arm64 package itself (KiB), not counting dependencies. **RAM use was not measured**: no primary source gives it, so measure on the Pi.

| | **Mosquitto `http_dir`** | **Caddy** | **nginx** | **lighttpd** |
|---|---|---|---|---|
| Version on trixie | `2.0.21-1` (DEB). Upstream is at 2.1.4 ([ChangeLog](https://mosquitto.org/ChangeLog.txt)) | Debian `2.6.2-12+deb13u1` (DEB). `trixie-backports` has `2.11.2` **for amd64 only** ([madison](https://qa.debian.org/madison.php?package=caddy)). Caddy's own apt repo has arm64 `2.11.9` ([index](https://dl.cloudsmith.io/public/caddy/stable/deb/debian/dists/any-version/main/binary-arm64/Packages)). Latest upstream: [v2.11.9](https://github.com/caddyserver/caddy/releases/tag/v2.11.9), 2026-11-05 | `1.26.3-3+deb13u10` (DEB) | `1.4.79-2` (DEB) |
| Disk footprint | `mosquitto` 796 + `libwebsockets19t64` 575. Already present if Lars runs Debian's broker (DEB) | Debian 37,578, Caddy repo 46,282: one Go binary (DEB; Caddy repo index) | `nginx` 1,604 + `nginx-common` 305 (DEB) | 1,743, + `lighttpd-mod-openssl` 85 for TLS (DEB) |
| Sets `Content-Type` | **No**. See [below](#mosquitto-http_dir-in-detail) | Yes, from the file extension (Go `mime.TypeByExtension`). No content sniffing ([source](https://github.com/caddyserver/caddy/blob/v2.11.9/modules/caddyhttp/fileserver/staticfiles.go#L90-L93)) | Yes. Debian's `nginx.conf` includes `/etc/nginx/mime.types`, default `application/octet-stream` ([conf L27–L28](https://sources.debian.org/src/nginx/1.26.3-3%2Bdeb13u10/debian/conf/nginx.conf/#L27)) | Yes. Debian's `lighttpd.conf` generates a mime config "from /etc/mime.types" ([conf L51](https://salsa.debian.org/debian/lighttpd/-/blob/debian/1.4.79-2/debian/lighttpd.conf#L51), [script L3](https://github.com/lighttpd/lighttpd1.4/blob/lighttpd-1.4.79/doc/scripts/create-mime.conf.pl#L3)) |
| Single-page-app fallback to `index.html` | None. Unknown paths return 404, and `/` maps to `index.html` ([source](https://github.com/eclipse-mosquitto/mosquitto/blob/v2.0.21/src/websockets.c#L395-L420)) | `try_files {path} /index.html`, the same pattern as the documented `try_files {path} /index.php` ([docs](https://caddyserver.com/docs/caddyfile/directives/try_files)) | `try_files $uri $uri/ /index.html`: the last parameter is an internal redirect when no file is found ([docs](https://nginx.org/en/docs/http/ngx_http_core_module.html#try_files)) | `url.rewrite-if-not-file` rewrites unless the target is an existing file ([docs](https://redmine.lighttpd.net/projects/lighttpd/wiki/Docs_ModRewrite)) |
| HTTPS for the page | `certfile`/`keyfile` on the WebSocket listener. With libwebsockets only `cafile`, `certfile`, `keyfile`, `ciphers`, `ciphers_tls1.3` are supported ([Debian trixie man page](https://manpages.debian.org/trixie/mosquitto/mosquitto.conf.5.en.html)). Page and `wss://` broker then share one port and certificate | **Automatic.** For `localhost`, `.local`, `.internal`, `.home.arpa` and IP addresses Caddy issues certificates from its own local CA, with no ACME and no internet ([Automatic HTTPS](https://caddyserver.com/docs/automatic-https)). Public names use ACME (Let's Encrypt/ZeroSSL) | Manual certificate files. ACME is available only as a separate `nginx-module-acme` package from nginx.org, http-01/tls-alpn-01 only, so the name must be publicly reachable ([docs](https://nginx.org/en/docs/http/ngx_http_acme_module.html)) | Manual certificate files via `mod_openssl` (or mbedtls/wolfssl/gnutls). No built-in ACME client. It can answer TLS-ALPN-01 challenges since 1.4.53 ([docs](https://redmine.lighttpd.net/projects/lighttpd/wiki/Docs_SSL)) |
| `wss://` in front of the plain `ws://` broker | n/a: the broker itself does TLS | `reverse_proxy` "supports WebSocket connections". WebSockets are closed on config reload by default ([docs](https://caddyserver.com/docs/caddyfile/directives/reverse_proxy)) | Needs `proxy_set_header Upgrade`/`Connection` (and `proxy_http_version 1.1` before nginx 1.29.7). **Closes the connection after 60 s with no data from upstream** unless `proxy_read_timeout` is raised or pings flow ([docs](https://nginx.org/en/docs/http/websocket.html)) | `proxy.header = ("upgrade" => "enable")` since 1.4.46. The docs advise reviewing `server.max-read-idle`/`max-write-idle` ([docs](https://redmine.lighttpd.net/projects/lighttpd/wiki/Docs_ModProxy)) |
| Restart on crash (shipped systemd unit) | `Restart=on-failure` ([unit](https://github.com/eclipse-mosquitto/mosquitto/blob/v2.0.21/service/systemd/mosquitto.service.notify), installed by Debian's [`rules`](https://sources.debian.org/src/mosquitto/2.0.21-1/debian/rules/)) | No `Restart=` line ([upstream unit](https://github.com/caddyserver/dist/blob/master/init/caddy.service), which Debian ships unchanged per [README.Debian](https://sources.debian.org/src/caddy/2.6.2-12%2Bdeb13u1/debian/README.Debian/)) | No `Restart=` line ([Debian unit](https://sources.debian.org/src/nginx/1.26.3-3%2Bdeb13u10/debian/nginx-common.nginx.service/)) | `Restart=on-failure` ([unit](https://salsa.debian.org/debian/lighttpd/-/blob/debian/1.4.79-2/doc/systemd/lighttpd.service)) |
| Config effort | Two lines in the broker config (`http_dir` on the existing `protocol websockets` listener) | A Caddyfile site block. The package installs and starts a `caddy` service ([install docs](https://caddyserver.com/docs/install)) | A `server` block in `/etc/nginx/sites-available/` (Debian layout) | Debian's default `lighttpd.conf` serves `/var/www/html` on port 80 out of the box ([conf L20–L26](https://salsa.debian.org/debian/lighttpd/-/blob/debian/1.4.79-2/debian/lighttpd.conf#L20)) |
| Future | Deprecated on WebSocket listeners in 2.1, to be removed in 3.0 ([man page](https://mosquitto.org/man/mosquitto-conf-5.html)) | Active, frequent releases | Active | Active |

**Other options:**
- **Python's `http.server`** is preinstalled (`python3 3.13.5`, IMG). Its docs say it "is not recommended for production. It only implements basic security checks" ([docs](https://docs.python.org/3/library/http.server.html)).
- **Apache** isn't installed either (IMG). It wasn't researched further.

### Mosquitto `http_dir` in detail

| Fact | Source |
|---|---|
| In 2.0.x, `http_dir`: "When a listener is using the websockets protocol, it is possible to serve http data as well." `protocol` is `mqtt` or `websockets`. "Not reloaded on reload signal" | [Debian trixie `mosquitto.conf(5)`](https://manpages.debian.org/trixie/mosquitto/mosquitto.conf.5.en.html) |
| Debian trixie builds Mosquitto with `-DWITH_WEBSOCKETS=ON` against libwebsockets (`libwebsockets19t64` dependency) | [Debian `rules`](https://sources.debian.org/src/mosquitto/2.0.21-1/debian/rules/); DEB |
| **2.0.21 writes the HTTP response header by hand: `HTTP/1.0 200 OK`, `Server: mosquitto`, `Content-Length`. No `Content-Type`, no `Last-Modified`/`ETag`.** It also forbids POST, maps a trailing `/` to `index.html`, redirects directories, and refuses paths outside `http_dir` | [`src/websockets.c` L395–L452, L539–L545](https://github.com/eclipse-mosquitto/mosquitto/blob/v2.0.21/src/websockets.c#L539-L545) |
| With no `Content-Type` header, Fetch's "extract a MIME type" returns failure ("If values is null, then return failure") | [Fetch §extract a MIME type](https://fetch.spec.whatwg.org/#concept-header-extract-mime-type) |
| A module script is created only "If mimeType is a JavaScript MIME type". Otherwise moduleScript stays null and the import fails | [HTML §fetch a single module script](https://html.spec.whatwg.org/multipage/webappapis.html#fetch-a-single-module-script) |
| A `<link rel=stylesheet>`: "If the resource's Content-Type metadata is not text/css, then set success to false". Quirks-mode documents are exempt for same-origin sheets. How browsers treat a *missing* header for CSS was not verified | [HTML §link type "stylesheet"](https://html.spec.whatwg.org/multipage/links.html#link-type-stylesheet) |
| Mosquitto 2.1.0 (2026-01-29) "Add built-in websockets support that doesn't use libwebsockets. This is the preferred websockets implementation" | [ChangeLog](https://mosquitto.org/ChangeLog.txt) |
| Current man page: `http_dir` belongs to the new `http_api` listener protocol. "This option is also available for websockets listeners if Mosquitto is compiled with websockets support provided by libwebsockets. This is not the default, and will be removed in version 3.0." On `http_api`: "Authentication is not currently possible … strongly recommended to bind the listener to the loopback interface and then configure a reverse proxy" | [mosquitto.org `mosquitto.conf(5)`](https://mosquitto.org/man/mosquitto-conf-5.html) |
| The 2.1.4 `http_api` file server also sets no `Content-Type` (libmicrohttpd response built from the file, status 200, no headers added) | [`src/http_api.c` L288–L335](https://github.com/eclipse-mosquitto/mosquitto/blob/v2.1.4/src/http_api.c#L288-L335) |
| Debian forky (next release) has Mosquitto `2.1.2-6`, built with `WITH_HTTP_API=ON`, `libmicrohttpd-dev` and **no libwebsockets build dependency**. Built-in WebSockets is the 2.1 CMake default (`WITH_WEBSOCKETS_BUILTIN … ON`) | [madison](https://qa.debian.org/madison.php?package=mosquitto); [forky `rules`](https://sources.debian.org/src/mosquitto/2.1.2-6/debian/rules/), [`control`](https://sources.debian.org/src/mosquitto/2.1.2-6/debian/control/); [`CMakeLists.txt` L76–L77](https://github.com/eclipse-mosquitto/mosquitto/blob/v2.1.4/CMakeLists.txt#L76-L77) |
| Secure WebSockets: 2.0.22 (2025-07-11) "Fix problems with secure websockets. Closes #1211" ([#1211](https://github.com/eclipse-mosquitto/mosquitto/issues/1211): "Unable to connect over webockets with TLS (wss) from Firefox"). Trixie's 2.0.21-1 carries only patches `2895`, `3239`, `deb-test`. Whether the bug affects the Phones' browsers was not checked | [ChangeLog](https://mosquitto.org/ChangeLog.txt); [Debian patches](https://sources.debian.org/src/mosquitto/2.0.21-1/debian/patches/) |

### HTTPS facts that bear on the choice

| Fact | Source |
|---|---|
| Potentially trustworthy origins are `https`/`wss`, hosts in `127.0.0.0/8` or `::1`, `localhost` / `*.localhost`, and `file:`; everything else is "Not Trustworthy" unless the user agent is configured otherwise. **A Phone on `http://raspberrypi4` is not a secure context. Chromium on the Pi loading `http://localhost` is** | [Secure Contexts §3.1](https://w3c.github.io/webappsec-secure-contexts/#is-origin-trustworthy) (Editor's Draft) |
| Service workers and Cache Storage are `[SecureContext]`-only (`navigator.serviceWorker`, `ServiceWorkerContainer`, `caches`) | [Service Workers spec](https://w3c.github.io/ServiceWorker/) |
| Chrome's install criteria include "Be served over HTTPS", plus a manifest with `name`/`short_name`, 192 px and 512 px icons, `start_url`, and `display` of `fullscreen`/`standalone`/`minimal-ui`/`window-controls-overlay`. A service worker is not listed | [web.dev: install criteria](https://web.dev/articles/install-criteria) |
| A `ws://` URL is fetched as `http://` ("Let requestURL be a copy of url, with its scheme set to "http", if url's scheme is "ws""), so an HTTPS page needs `wss://` to reach the broker | [WebSockets standard §2.2](https://websockets.spec.whatwg.org/#concept-websocket-establish); [Mixed Content](https://w3c.github.io/webappsec-mixed-content/level2.html). The map's Notes already record this |
| Caddy's local CA: the root lifetime is 10 years (`3600d`). Intermediates default to `7d` and renew automatically. **Leaf certificates from the `internal` issuer default to `12h`** ("NOT recommended to change") | [Global options: `pki`](https://caddyserver.com/docs/caddyfile/options); [`tls` directive](https://caddyserver.com/docs/caddyfile/directives/tls) |
| Clients must trust Caddy's root, or they see security errors. Caddy tries to install it into the *server's* own trust store, which "isn't guaranteed to work", for example when running as an unprivileged service | [Automatic HTTPS](https://caddyserver.com/docs/automatic-https) |
| Caddy's packaged service runs as user `caddy` with `ProtectSystem=full` | [upstream unit](https://github.com/caddyserver/dist/blob/master/init/caddy.service) |
| **Clock:** the Pi docs describe an RTC only for the Raspberry Pi 5, and the Pi 5 launch post calls the RTC a "frequently requested feature". The Pi 4 has none on board | [DOCS: RTC](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html#real-time-clock-rtc); [Introducing Raspberry Pi 5](https://www.raspberrypi.com/news/introducing-raspberry-pi-5/) |
| The image has `systemd-timesyncd` but not `fake-hwclock` or `chrony`. At start, timesyncd advances the clock to the mtime of `/var/lib/systemd/timesync/clock` (last sync or periodic save). With no internet the clock resumes from that saved time | IMG; [`systemd-timesyncd.service(8)`](https://www.freedesktop.org/software/systemd/man/latest/systemd-timesyncd.service.html) |
| *Inference, not tested:* a Pi that booted offline with its clock more than 12 h behind would issue Caddy leaf certificates that a Phone with the right time sees as already expired | Combination of the two rows above |

---

## 2. Kiosk browser on the Panel

### Browser

| Fact | Source |
|---|---|
| Chromium and Firefox are both in the 2026-10-06 image; `raspi-config` *S9 Browser* sets the default to either | IMG; RC [L1803–L1836](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L1803-L1836) |
| On 2026-11-11 `rpd-applications` stopped recommending `chromium`/`firefox` and now recommends `browser-choice` ("Browser chooser", uses PackageKit). That's already in the archive as `rpd-applications 1.39`. **Images built after this may not include Chromium**; existing installs keep it | RM [`debian/control` L58–L60](https://github.com/raspberrypi-ui/rpd-metas/blob/48045e25a815ca6d4c69fd6e3bcdce25e7b8824f/debian/control#L58-L60), [commit "Remove browsers"](https://github.com/raspberrypi-ui/rpd-metas/commits/48045e25a815ca6d4c69fd6e3bcdce25e7b8824f/debian/control); RPA |
| Raspberry Pi's kiosk tutorial targets "Raspberry Pi OS (64-bit)" with labwc and uses `chromium <urls> --kiosk --noerrdialogs --disable-infobars --no-first-run --enable-features=OverlayScrollbar --start-maximized &` in `.config/labwc/autostart`. It covers neither cursor hiding, screen blanking nor crash recovery | [Raspberry Pi tutorial: kiosk mode](https://www.raspberrypi.com/tutorials/how-to-use-a-raspberry-pi-in-kiosk-mode/) |
| Chromium switches, as defined in source: `--kiosk` ("Enable kiosk mode. Please note this is not Chrome OS kiosk mode"), `--app=` ("launched in "application" mode"), `--incognito`, `--no-first-run`, `--start-maximized` | CR [`chrome_switches.h` L89, L446, L493, L536, L727](https://chromium.googlesource.com/chromium/src/+/b30c3fa92f5a9ec909062573a833ddba94ea9737/chrome/common/chrome_switches.h#493) |
| `--noerrdialogs`: "Suppresses all error dialogs when present" | CR [`base/base_switches.h` L73–L74](https://chromium.googlesource.com/chromium/src/+/b30c3fa92f5a9ec909062573a833ddba94ea9737/base/base_switches.h#74) |
| `--disable-pinch`: "Disables compositor-accelerated touch-screen pinch gestures" | CR [`components/input/switches.cc` L16–L17](https://chromium.googlesource.com/chromium/src/+/b30c3fa92f5a9ec909062573a833ddba94ea9737/components/input/switches.cc#17) |
| The `overscroll-history-navigation` flag that community guides use for swipe-back has `expiry_milestone: 118`, so it's expired | CR [`chrome/browser/flag-metadata.json`](https://chromium.googlesource.com/chromium/src/+/b30c3fa92f5a9ec909062573a833ddba94ea9737/chrome/browser/flag-metadata.json) |
| Firefox's kiosk options were not researched | n/a |

### Autostart on boot

| Fact | Source |
|---|---|
| Boot to desktop: `raspi-config` *1 System Options > S5 Boot > B2 Desktop*, or Control Centre > System > Boot | [DOCS: boot to console or desktop](https://www.raspberrypi.com/documentation/computers/configuration.html#console-or-desktop); RC [L3943](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L3943) |
| Desktop autologin: `raspi-config` *S6 Auto Login* writes `autologin-user=$USER` to `/etc/lightdm/lightdm.conf`. Console and desktop autologin are separate settings since 2025-05-06 | RC [L1929–L1988](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L1929-L1988); RN |
| The labwc session (`rpd-labwc.desktop`) runs `labwc-pi`, which ends with `exec /usr/bin/labwc -m $@`. `-m` is `--merge-config` | RM [`labwc-pi` L23](https://github.com/raspberrypi-ui/rpd-metas/blob/48045e25a815ca6d4c69fd6e3bcdce25e7b8824f/wayland/usr/bin/labwc-pi#L23), [`rpd-labwc.desktop`](https://github.com/raspberrypi-ui/rpd-metas/blob/48045e25a815ca6d4c69fd6e3bcdce25e7b8824f/wayland/usr/share/wayland-sessions/rpd-labwc.desktop); LW [`labwc.1`](https://github.com/labwc/labwc/blob/0.20.2/docs/labwc.1.scd#L51) |
| Without `--merge-config` labwc reads only the first config file found (user, then `/etc/xdg`). With it, "every configuration file encountered is processed in turn". **So `~/.config/labwc/autostart` runs in addition to `/etc/xdg/labwc/autostart`** | LW [`labwc-config.5` L28–L31](https://github.com/labwc/labwc/blob/0.20.2/docs/labwc-config.5.scd#L28-L31) |
| `autostart` "is executed as a shell script after labwc has read its configuration", with `WAYLAND_DISPLAY` (and `DISPLAY` for Xwayland) set | LW [`labwc-config.5` L65](https://github.com/labwc/labwc/blob/0.20.2/docs/labwc-config.5.scd#L65) |
| Raspberry Pi's system autostart starts `pcmanfm-pi` and `wf-panel-pi` (via `lwrespawn`), `kanshi`, and `lxsession-xdg-autostart`, so XDG `.desktop` autostart entries also run | RM [`/etc/xdg/labwc/autostart`](https://github.com/raspberrypi-ui/rpd-metas/blob/48045e25a815ca6d4c69fd6e3bcdce25e7b8824f/wayland/etc/xdg/labwc/autostart) |
| labwc's example autostart suggests `systemctl --user --no-block start labwc-session.target` to pull in `graphical-session.target` for systemd user services. Raspberry Pi's autostart does not do this, so a user service `WantedBy=graphical-session.target` would not start by itself | LW [`docs/autostart` L3–L9](https://github.com/labwc/labwc/blob/0.20.2/docs/autostart#L3-L9); RM autostart above |
| labwc hides layer-shell `top` layers (such as a panel) when a fullscreen window has no other windows above it on that output (since 0.7.3) | LW [NEWS](https://github.com/labwc/labwc/blob/0.20.2/NEWS.md) |
| **X11 path:** the Openbox session's autostart is `/etc/xdg/lxsession/rpd-x/autostart` | RM [`x/etc/xdg/lxsession/rpd-x/autostart`](https://github.com/raspberrypi-ui/rpd-metas/blob/48045e25a815ca6d4c69fd6e3bcdce25e7b8824f/x/etc/xdg/lxsession/rpd-x/autostart) |
| **Other Wayland kiosk compositor:** `cage` ("Cage runs a single, maximized application") is in Debian trixie (`0.2.0-2`), but not in Raspberry Pi OS | [`cage(1)`](https://github.com/cage-kiosk/cage/blob/master/cage.1.scd); [madison](https://qa.debian.org/madison.php?package=cage); IMG |

### Hiding the cursor

| Fact | Source |
|---|---|
| Raspberry Pi docs: "There is no global setting to change cursor visibility, but graphical applications running on Wayland can hide the cursor programmatically within their own windows" | [DOCS: Configure cursor visibility](https://www.raspberrypi.com/documentation/computers/configuration.html#screen-blanking) (section after *Turn a display on or off in Wayland*; [source L276–L278](https://github.com/raspberrypi/documentation/blob/fe7c672593752469d928e89f8d87d99bb6bc0a25/documentation/asciidoc/computers/configuration/audio-display.adoc#L276-L278)) |
| labwc 0.8.2 (2024-12-13): "Hide the cursor on touch input and keep the cursor invisible until pointer or tablet input" | LW [NEWS](https://github.com/labwc/labwc/blob/0.20.2/NEWS.md) |
| In 0.20.2 the touch-down handler calls `cursor_set_visible(seat, false)` before branching into native touch or mouse emulation. Emulated moves don't make it visible again; only real pointer motion, button and axis events do. So the cursor stays hidden in **both** modes | LW [`src/input/touch.c` L149–L150](https://github.com/labwc/labwc/blob/0.20.2/src/input/touch.c#L149-L150), [`src/input/cursor.c` L398–L416](https://github.com/labwc/labwc/blob/0.20.2/src/input/cursor.c#L398-L416) |
| The seat starts with `cursor_visible = true`: **the cursor shows until the first touch** | LW [`src/seat.c` L676](https://github.com/labwc/labwc/blob/0.20.2/src/seat.c#L676) |
| labwc 0.8.4 added a `HideCursor` action ("The cursor becomes visible again on following pointer actions…"), which can be paired with `WarpCursor`. Actions run from key, mouse or menu bindings | LW [`labwc-actions.5` L409](https://github.com/labwc/labwc/blob/0.20.2/docs/labwc-actions.5.scd#L409); NEWS |
| X11 path: `unclutter-xfixes 1.6` exists in Debian trixie, not installed by default | [madison](https://qa.debian.org/madison.php?package=unclutter-xfixes); IMG |

### Screen blanking

| Fact | Source |
|---|---|
| When enabled, Raspberry Pi OS blanks after 600 s. The toggle is in Control Centre > Display or `raspi-config` *2 Display Options > D2 Screen Blanking*. The timeout is edited in `~/.config/labwc/autostart` (minimum 1 s; reboot to apply) | [DOCS: Configure screen blanking](https://www.raspberrypi.com/documentation/computers/configuration.html#screen-blanking) |
| Under labwc, enabling it appends `swayidle -w timeout 600 'wlopm --off \*' resume 'wlopm --on \*' &` to `~/.config/labwc/autostart` **and** `/etc/xdg/labwc-greeter/autostart`. Disabling deletes the `swayidle` lines. "Enabled" is detected as "user autostart contains `swayidle`" | RC [L516–L522, L532–L571](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L532-L571) |
| The system labwc autostart and greeter autostart shipped by `rpd-wayland-core` contain no `swayidle` line. **No source read sets blanking on at first boot.** Not confirmed on a fresh image | RM [`/etc/xdg/labwc/autostart`](https://github.com/raspberrypi-ui/rpd-metas/blob/48045e25a815ca6d4c69fd6e3bcdce25e7b8824f/wayland/etc/xdg/labwc/autostart), [`/etc/xdg/labwc-greeter/autostart`](https://github.com/raspberrypi-ui/rpd-metas/blob/48045e25a815ca6d4c69fd6e3bcdce25e7b8824f/wayland/etc/xdg/labwc-greeter/autostart) |
| Under X11 the toggle instead adds or removes `/etc/X11/xorg.conf.d/10-blanking.conf` | RC [L574–L597](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L574-L597) |
| The `consoleblank=` kernel parameter only affects the text console, not desktop sessions | [DOCS: Configure screen blanking](https://www.raspberrypi.com/documentation/computers/configuration.html#screen-blanking) |
| Some monitors wake straight back up after blanking ("NO SIGNAL", then return). The docs suggest `vc4.force_hotplug=1` in `cmdline.txt`. labwc documents the same effect and offers `<core><autoEnableOutputs>no</autoEnableOutputs>` plus kanshi as a workaround | [DOCS tip](https://www.raspberrypi.com/documentation/computers/configuration.html#screen-blanking); LW [`labwc-config.5` L220–L243](https://github.com/labwc/labwc/blob/0.20.2/docs/labwc-config.5.scd#L220-L243) |
| labwc tells the idle manager about activity on touch down, motion and up, so a touch resets `swayidle`'s timer and triggers `resume` | LW [`touch.c` L86, L135, L198](https://github.com/labwc/labwc/blob/0.20.2/src/input/touch.c#L135) |
| *From code reading, not tested:* the touch-down handler goes on to deliver the touch to the surface under the finger. **The touch that wakes a blanked screen is also delivered to the Dashboard** | LW [`touch.c` L128–L190](https://github.com/labwc/labwc/blob/0.20.2/src/input/touch.c#L128-L190) |

### Touch-only use

| Fact | Source |
|---|---|
| labwc `<touch deviceName="" mapToOutput="" mouseEmulation="no" />`: with `mouseEmulation`, "all touch up/down/motion events are translated to mouse button and motion events" | LW [`labwc-config.5` L1027–L1044](https://github.com/labwc/labwc/blob/0.20.2/docs/labwc-config.5.scd#L1027-L1044) |
| With forced mouse emulation, labwc never hands the touch to the client's touch protocol. It emulates cursor motion and a left button instead | LW [`touch.c` L35–L43](https://github.com/labwc/labwc/blob/0.20.2/src/input/touch.c#L35-L43) |
| Raspberry Pi's system `rc.xml` sets `mouseEmulation="yes"` for its own DSI touch controllers (`ft5x06`, Goodix, `ili_v3` on `DSI-1`/`DSI-2`) | RM [`/etc/xdg/labwc/rc.xml` L152–L165](https://github.com/raspberrypi-ui/rpd-metas/blob/48045e25a815ca6d4c69fd6e3bcdce25e7b8824f/wayland/etc/xdg/labwc/rc.xml#L152-L165) |
| **`autotouch`** (in `rpd-wayland-core`, run from XDG autostart). If labwc is running, the user `rc.xml` has no `touch … mouseEmulation` entry, and exactly one touch device and one output exist, it writes `<touch deviceName="…" mapToOutput="…" mouseEmulation="yes"/>` to `~/.config/labwc/rc.xml` and reconfigures labwc. **So any single touchscreen, including a third-party one, defaults to mouse emulation** | [`autotouch_0.1_all.deb`](http://archive.raspberrypi.com/debian/pool/main/a/autotouch/autotouch_0.1_all.deb) (`/usr/bin/autotouch`, `/etc/xdg/autostart/autotouch.desktop`); RM [`debian/control` L28–L30](https://github.com/raspberrypi-ui/rpd-metas/blob/48045e25a815ca6d4c69fd6e3bcdce25e7b8824f/debian/control#L28-L30) |
| The Screen Configuration tool lets you pick "mouse emulation or multitouch mode" per touchscreen (since 2025-05-06) | RN |
| Desktop touch support: long-press for right-click, double-tap for double-click (2024-10-22) | RN; [news post](https://www.raspberrypi.com/news/a-new-release-of-raspberry-pi-os/) |
| The squeekboard on-screen keyboard defaults to "Enabled if touchscreen found" (`raspi-config` *D6*: Always On / Autodetect / Always Off). It works only with labwc and shows automatically when text entry is possible | [DOCS: Configure onscreen keyboard](https://www.raspberrypi.com/documentation/computers/configuration.html#onscreen-keyboard); [news post](https://www.raspberrypi.com/news/a-new-release-of-raspberry-pi-os/) |

### Recovering after a browser crash or a power cut

| Fact | Source |
|---|---|
| Lines in labwc's autostart are started once. Raspberry Pi keeps its panel and file manager alive with **`lwrespawn`**: it exits if `pgrep $1` already finds the program, otherwise re-runs the command whenever it exits, with a 1 s pause, for as long as the same labwc process lives. It's an internal helper, not documented in the Pi docs | RM [`/usr/bin/lwrespawn`](https://github.com/raspberrypi-ui/rpd-metas/blob/48045e25a815ca6d4c69fd6e3bcdce25e7b8824f/wayland/usr/bin/lwrespawn), [autostart L1–L2](https://github.com/raspberrypi-ui/rpd-metas/blob/48045e25a815ca6d4c69fd6e3bcdce25e7b8824f/wayland/etc/xdg/labwc/autostart) |
| labwc's `-S/--session <command>` runs a command and terminates the compositor when it exits | LW [`labwc.1` L60–L72](https://github.com/labwc/labwc/blob/0.20.2/docs/labwc.1.scd#L60-L72) |
| Chromium's "restore pages" prompt after an unclean exit: `HasPendingUncleanExit()` returns false when `--hide-crash-restore-bubble` is set. The switch's comment talks about ChromeOS, but it isn't inside a ChromeOS-only build guard | CR [`startup_browser_creator.cc` L1769–L1775](https://chromium.googlesource.com/chromium/src/+/b30c3fa92f5a9ec909062573a833ddba94ea9737/chrome/browser/ui/startup/startup_browser_creator.cc#1769); [`chrome_switches.h` L413–L417](https://chromium.googlesource.com/chromium/src/+/b30c3fa92f5a9ec909062573a833ddba94ea9737/chrome/common/chrome_switches.h#417) |
| Raspberry Pi OS installs `libpam-gnome-keyring` "to integrate Chromium password management with system password" (2026-04-13). Chromium's Linux `--password-store=` switch selects the backend (`basic`, `gnome-libsecret`, `kwallet…`). Whether an autologin session gets a keyring prompt was not tested | RN; CR [`password_manager_switches.cc` L9–L13](https://chromium.googlesource.com/chromium/src/+/b30c3fa92f5a9ec909062573a833ddba94ea9737/components/password_manager/core/browser/password_manager_switches.cc#13) |
| **Overlay file system** (`raspi-config` *4 Performance Options > P2*, or Control Centre > Performance): the root becomes read-only with a RAM overlay, and "Any changes … aren't permanently saved and disappear when you power off or reboot". Optionally `/boot` is write-protected too. Toggling needs a reboot. The kiosk tutorial recommends it (overlay plus write-protected boot) because "Unplugging your Raspberry Pi to shut it down can eventually result in system file corruption" | [DOCS: overlay file system](https://www.raspberrypi.com/documentation/computers/configuration.html#overlay-filesystem); RC [L3498–L3588](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L3498-L3588); [kiosk tutorial](https://www.raspberrypi.com/tutorials/how-to-use-a-raspberry-pi-in-kiosk-mode/) |
| Not found in any primary source: whether lightdm restarts an autologin session if labwc itself crashes, and whether Chromium reloads a crashed renderer ("Aw, Snap!" page) by itself | n/a |

---

## 3. Backlight control from software

| Fact | Source |
|---|---|
| Linux backlight class `/sys/class/backlight/<backlight>/`: `brightness` (0 to `max_brightness`), `actual_brightness` (read from hardware; may differ), `max_brightness`, `bl_power` (`0` = FB_BLANK_UNBLANK, power on; `4` = FB_BLANK_POWERDOWN, power off), `type` (`firmware` > `platform` > `raw` preference) | [Kernel ABI: sysfs-class-backlight](https://www.kernel.org/doc/Documentation/ABI/stable/sysfs-class-backlight) |
| Raspberry Pi OS udev rule: on every backlight device, `brightness` is made group `video` and group-writable, so a user in `video` can set it without root (added 2024-07-04) | [`60-backlight.rules`](https://github.com/RPi-Distro/raspberrypi-sys-mods/blob/15fa44812659b8cfab0b8605ac2b525c1277ff51/usr/lib/udev/rules.d/60-backlight.rules); RN |
| Raspberry Pi's Screens tool (`raindrop`) matches `/sys/class/backlight/*/display_name` to the output name (e.g. `DSI-1`) and writes `brightness` scaled to `max_brightness` | [`raindrop.c` L788–L877](https://github.com/raspberrypi-ui/raindrop/blob/4287e50578f5a4af135ef683781c975cb6369788/src/raindrop.c#L788-L877) |
| Raspberry Pi Touch Display (800×480) has "PWM backlight control and power control over I2C". Brightness: Control Centre > Screens > right-click `DSI-1` > Brightness. Same procedure for Touch Display 2 (720×1280 / 1200×1920). **Neither official display is 1024×600**, so the Panel is likely a third-party display. Unverified | [DOCS: Touch Display](https://www.raspberrypi.com/documentation/accessories/display.html); [DOCS: Touch Display 2](https://www.raspberrypi.com/documentation/accessories/touch-display-2.html) |
| DRM panels: `drm_panel_disable()` "will typically turn off the panel's backlight". For panels wired to a backlight via device tree, the "backlight will be disabled before" the panel's disable call, and re-enabled on enable. **So switching a DSI output off (DPMS) typically switches its backlight off too** | [Kernel DRM panel helpers](https://docs.kernel.org/gpu/drm-kms-helpers.html) |
| Turning an output off/on: Raspberry Pi docs give `wlr-randr --output HDMI-A-1 --off/--on` (with `WAYLAND_DISPLAY=wayland-1` over SSH). labwc warns that disabling outputs this way "re-arranges windows" and recommends a wlr-output-power-management client such as `wlopm` for idle power-off. Raspberry Pi's own blanking uses `wlopm` | [DOCS: Turn a display on or off in Wayland](https://www.raspberrypi.com/documentation/computers/configuration.html#wayland-display-turn-on-off); LW [`docs/autostart` L37–L47](https://github.com/labwc/labwc/blob/0.20.2/docs/autostart#L37-L47); RC [L559](https://github.com/RPi-Distro/raspi-config/blob/22cea75ecbcb8e6f6e2e80a7f565d6cfe154bc02/raspi-config#L559) |
| **HDMI:** `ddcutil` changes monitor settings such as brightness over DDC/CI "to communicate with monitors implementing MCCS". It doesn't support laptop panels | [ddcutil.com](https://www.ddcutil.com/) |
| ddcutil on a Pi 4 (page dated "Update 6/2023", tested on Bullseye): needs `dtoverlay=vc4-kms-v3d` and the `i2c_dev` module. The HDMI buses are normally `/dev/i2c-11` and `/dev/i2c-12`. "Careless use of this bus can break an attached display". **May be out of date for Trixie** | [ddcutil: Raspberry Pi](https://www.ddcutil.com/raspberry/) |
| `ddcutil 2.2.0` is in Debian trixie but not in the Pi OS image; `i2c-tools` is installed | DEB ([madison](https://qa.debian.org/madison.php?package=ddcutil)); IMG |
| HDMI panels with DPMS off: the monitor decides. Some show "NO SIGNAL" and wake straight back up (see the screen-blanking tip above). No primary source covers what third-party 1024×600 HDMI panels do with their backlight | [DOCS tip](https://www.raspberrypi.com/documentation/computers/configuration.html#screen-blanking) |

---

## What only the Pi and Panel in Lars can answer

For the on-site survey ("Survey the Pi and Panel in Lars"):

1. **OS and session:** `cat /etc/os-release`, `cat /etc/rpi-issue`, `echo $XDG_SESSION_TYPE`, `pgrep -a 'labwc|wayfire|Xorg'`. Is it Trixie on labwc, or Bookworm on Wayfire/labwc/X11? Also the Pi 4's RAM (`free -h`) and storage (SD card or SSD).
2. **How today's Dashboard is served and launched:** which web server (`systemctl list-units --type=service --state=running`), and what's in `~/.config/labwc/autostart`, `~/.config/wayfire.ini`, `~/.config/autostart/` and `/etc/xdg/lxsession/*/autostart`.
3. **Mosquitto:**
   - Version and origin: `dpkg -l mosquitto`, or a Docker container or Mosquitto's own repo.
   - Is it built with libwebsockets? (`ldd /usr/sbin/mosquitto | grep websockets`)
   - The full listener config under `/etc/mosquitto/`, and whether `http_dir` is already used.
4. **Panel identity:** make and model, DSI ribbon or HDMI + USB touch, the output name and mode (`wlr-randr`), and the touch device name (`libinput list-devices`).
5. **Touch mode:** does `~/.config/labwc/rc.xml` have a `mouseEmulation="yes"` entry (from `autotouch`)?
6. **Backlight:**
   - `ls /sys/class/backlight/`, and for each entry `max_brightness`, `display_name`, `bl_power`.
   - For HDMI: does `ddcutil detect` find the Panel?
   - Is there a hardware brightness knob?
   - What does the Panel do on `wlopm --off \*`: backlight off, or a lit "No signal"?
7. **Blanking today:** `grep swayidle ~/.config/labwc/autostart /etc/xdg/labwc-greeter/autostart`.
8. **Time without internet:** is there an RTC HAT (`ls /dev/rtc*`), what does `timedatectl` show after a cold boot with no internet, and is there any other time source in Lars?
9. **User groups:** does the desktop user belong to `video` (backlight write) and `i2c` (`groups`)?
10. **Name resolution from Phones:** does `raspberrypi4` (or `raspberrypi4.local`) resolve on Android and iOS Phones on Lars's Wi-Fi? Not researched here.

## Gaps and disagreements

- **RAM footprint** of the servers and of Chromium on a Pi 4: no primary source. Measure on the Pi.
- **Whether a fresh image blanks by default:** the sources read say no (no `swayidle` line anywhere). The docs only describe the timeout "when screen blanking is enabled". Confirm on a fresh image.
- **Cursor:** the Pi docs say there's "no global setting". labwc's source hides the cursor on touch (both modes) but shows it until the first touch. Both are true; they describe different things.
- **Missing `Content-Type` and CSS:** the spec rule for stylesheets is clear for a *wrong* type. Chromium's handling of a *missing* type for CSS wasn't verified. Module scripts fail either way.
- **Mosquitto wss fix:** 2.0.22's "Fix problems with secure websockets" is not in trixie's 2.0.21-1 by patch name. Its effect on Chromium and Safari wasn't checked.
- **iOS Home Screen web apps over plain HTTP:** not researched. Only Chrome's install criteria are cited.
- **ddcutil on Trixie/Pi 4:** the only Pi-specific page is from 2023 (Bullseye).
- **Chromium renderer-crash behaviour** and **lightdm restarting a crashed session:** not found in primary sources.
- **Firefox kiosk options:** not researched.
