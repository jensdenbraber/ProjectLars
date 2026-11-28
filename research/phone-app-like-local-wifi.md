# Opening the Dashboard app-like on a Phone over local Wi-Fi

Research for [Opening the Dashboard app-like on a Phone over local Wi-Fi](https://github.com/jensdenbraber/ProjectLars/issues/82), feeding [Serving the Dashboard to the Panel and Phones](https://github.com/jensdenbraber/ProjectLars/issues/88). Checked 2026-11-28.

**Facts only.** Nothing here picks an option; a later grilling ticket decides.

**Versions checked.** The current releases are iOS 27 with Safari 27.2 ([WebKit blog feed](https://webkit.org/blog/18515/webkit-features-for-safari-27-2/)) and Chrome 159 for Android (stable `159.0.8154.33`, Chromium commit `ab2e5d8ad16c`, per [ChromiumDash](https://chromiumdash.appspot.com/fetch_releases?channel=Stable&platform=Android&num=1)). The Safari Home Screen behaviour below came in Safari 26.0. A keyword scan of the Safari 27.0, 27.1 and 27.2 feature posts found no further change to Home Screen web apps ([27.0](https://webkit.org/blog/18325/webkit-features-for-safari-27-0/), [27.1](https://webkit.org/blog/18486/webkit-features-for-safari-27-1/), [27.2](https://webkit.org/blog/18515/webkit-features-for-safari-27-2/)). Chrome claims below are read from the Chromium source **at the Chrome 159 stable commit**, not tested on a device.

In this file, "Home Screen" means the phone OS's launcher, not a Dashboard screen.

---

## 1. Plain HTTP vs HTTPS, iOS vs Android

| Capability | iOS, plain HTTP | iOS, HTTPS | Android Chrome, plain HTTP | Android Chrome, HTTPS |
|---|---|---|---|---|
| Icon on the Home Screen | Yes | Yes | Yes, as a **shortcut** | Yes, as an installed app (WebAPK) |
| Opens without browser bars | Yes (default since iOS 26; no HTTPS requirement stated, not tested) | Yes | **No**: shortcuts always open in a browser tab | Yes (manifest `display: standalone`) |
| Web app manifest used | Yes: icons, name | Yes | Read, but the page is not installable | Yes: drives install |
| `apple-mobile-web-app-capable` | No longer needed | No longer needed | No effect (forced to a browser tab) | Not needed (manifest) |
| Install prompt (`beforeinstallprompt`) | Doesn't exist on iOS | Doesn't exist on iOS | No | Yes, once install criteria and engagement are met |
| Service worker (offline shell, caching) | No | Yes | No | Yes |
| Screen Wake Lock (keep the screen on) | No | Yes (works in Home Screen web apps since iOS 18.4) | No | Yes |
| Notifications shown by the running app | No | Home Screen web app only, after a permission tap | No | Yes |
| Notifications while the app is closed (push) | No | Needs Apple's push service, so internet | No | Needs a push service, so internet |
| App icon badge | No | Home Screen web app only | No | Not supported in Chrome Android |
| Other secure-context APIs (`crypto.subtle`, `crypto.randomUUID()`, Storage API, Web Share, Geolocation, Device Orientation, …) | No | Yes | No | Yes |
| Plain `ws://` broker connection | Yes | **Blocked** (mixed content) | Yes | **Blocked**, except a Chrome-only carve-out (section 3) |

### Sources and detail per row

- **iOS: every site opens as a web app.** WebKit, Safari 26.0: "By default, every website added to the Home Screen opens as a web app". The user can turn off "Open as Web App" when adding it. Before iOS 26 this needed the `apple-mobile-web-app-capable` meta tag or a manifest `display` value. Manifest icons are still used. WebKit also says "there are now zero requirements for 'installability' in Safari", and "Home Screen web apps on iOS and iPadOS never required Service Workers" ([WebKit: Features in Safari 26.0](https://webkit.org/blog/17333/webkit-features-in-safari-26-0/)). The post states no HTTPS requirement. That plain HTTP on a LAN address opens standalone on iOS 27 is an inference from "zero requirements", **not tested on a device**.
- **Android: an HTTP page becomes a shortcut that opens in a browser tab.**
  - Chrome's Add-to-Home-screen fetcher sends a page with `NOT_FROM_SECURE_ORIGIN` to the "ineligible → SHORTCUT" bucket ([add_to_homescreen_data_fetcher.cc L174–178](https://chromium.googlesource.com/chromium/src/+/ab2e5d8ad16ca47ad4361c9517225f1ac884d255/components/webapps/browser/android/add_to_homescreen_data_fetcher.cc#174)).
  - The mediator then forces it: `// Shortcuts always open in a browser tab.` sets `display = kBrowser` ([add_to_homescreen_mediator.cc L107–110](https://chromium.googlesource.com/chromium/src/+/ab2e5d8ad16ca47ad4361c9517225f1ac884d255/components/webapps/browser/android/add_to_homescreen_mediator.cc#107)).
  - A `mobile-web-app-capable` or `apple-mobile-web-app-capable` meta tag sets `display = kStandalone` on the shortcut info ([shortcut_info.cc L142–145](https://chromium.googlesource.com/chromium/src/+/ab2e5d8ad16ca47ad4361c9517225f1ac884d255/components/webapps/browser/android/shortcut_info.cc#142)), but the mediator line above overrides it for shortcuts.
  - A flag that would install "any eligible page as a DIY WebAPK" is off by default on phones. It is on only for desktop Android ([webapps features.cc L27–34](https://chromium.googlesource.com/chromium/src/+/ab2e5d8ad16ca47ad4361c9517225f1ac884d255/components/webapps/browser/features.cc#27)). Even with that flag, `NOT_FROM_SECURE_ORIGIN` stays ineligible (fetcher, above).
  - **Sources disagree:** MDN says "Chrome for desktop and Android … also support users installing any website as an app, whether or not it has a manifest file" ([MDN: Making PWAs installable](https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Guides/Making_PWAs_installable)). The Chrome 159 source says otherwise for phones.
- **Android install criteria.** HTTPS; a manifest with `name`/`short_name`, 192 px and 512 px icons, `start_url`, and `display` of `fullscreen`/`standalone`/`minimal-ui`/`window-controls-overlay`; plus engagement heuristics (a tap and 30 s on the page) before `beforeinstallprompt` fires ([web.dev: install criteria](https://web.dev/articles/install-criteria)). MDN adds that only `localhost`/`127.0.0.1` are exempt from the HTTPS rule, and that a service worker is not required ([MDN](https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Guides/Making_PWAs_installable)). Chrome's installability check needs the page's security level to be exactly `SECURE`, or the origin to be on the secure-origin allowlist ([installable_evaluator.cc L311–322](https://chromium.googlesource.com/chromium/src/+/ab2e5d8ad16ca47ad4361c9517225f1ac884d255/components/webapps/browser/installable/installable_evaluator.cc#311), [security_state.cc L218–220](https://chromium.googlesource.com/chromium/src/+/ab2e5d8ad16ca47ad4361c9517225f1ac884d255/components/security_state/core/security_state.cc#218)).
- **Android install needs Google's server once.** A WebAPK is generated by "a specialized server (WebAPK minting server)" ([Chromium: Android web app architectures](https://chromium.googlesource.com/chromium/src/+/main/components/webapps/docs/android_architecture.md)). WebAPK updates are also sent to that server, typically when the app is closed and on an unmetered network (same doc). If a WebAPK install fails outright, Chrome 159 falls back to adding a shortcut ([webapk_install_service.cc L147–160](https://chromium.googlesource.com/chromium/src/+/ab2e5d8ad16ca47ad4361c9517225f1ac884d255/chrome/browser/android/webapk/webapk_install_service.cc#147)). For `standalone`/`fullscreen`/`minimal-ui` that fallback is added as a web app rather than a plain bookmark ([shortcut_helper.cc L117–123](https://chromium.googlesource.com/chromium/src/+/ab2e5d8ad16ca47ad4361c9517225f1ac884d255/chrome/browser/android/shortcut_helper.cc#117)). What actually happens when a Phone installs with no internet was **not tested**. A 2018 chromium-discuss thread has a Chromium participant saying WebAPKs "cannot be generated for URLs not accessible to the wider internet", and the reporter replying that it then worked over LAN Wi-Fi ([chromium-discuss, 2018](https://groups.google.com/a/chromium.org/g/chromium-discuss/c/ebh9p7M7P5o)). That thread is old.
- **iOS install prompt.** `BeforeInstallPromptEvent` is not supported in Safari on iOS. Installing is always through the Share menu (MDN browser-compat-data 8.1.11, 2026-11-26, `api.BeforeInstallPromptEvent`). That data is shown on [MDN: BeforeInstallPromptEvent](https://developer.mozilla.org/en-US/docs/Web/API/BeforeInstallPromptEvent#browser_compatibility); see also [MDN: Making PWAs installable](https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Guides/Making_PWAs_installable).
- **The secure-context list.** Service Workers, Screen Wake Lock, Notifications, Push, Badging, Storage API, Web Share, Geolocation, Device Orientation/Motion, Web Crypto and others are "available only in secure contexts" ([MDN: features restricted to secure contexts](https://developer.mozilla.org/en-US/docs/Web/Security/Secure_Contexts/features_restricted_to_secure_contexts)). In Web Crypto, `crypto.subtle` and `crypto.randomUUID()` are `[SecureContext]`, while `getRandomValues()` is not ([W3C Web Cryptography](https://w3c.github.io/webcrypto/)). A secure context is an HTTPS page, or a page from `localhost`/`127.0.0.0/8`/`::1`. Private LAN addresses and `.local` names are not on that list ([W3C Secure Contexts §3.1](https://w3c.github.io/webappsec-secure-contexts/), [MDN: Secure contexts](https://developer.mozilla.org/en-US/docs/Web/Security/Secure_Contexts)).
- **Wake Lock on iOS.** It works in Safari 16.4–18.3 but "does not work in standalone Home Screen Web Apps". It is fixed from 18.4 ([Safari 18.4 release notes](https://developer.apple.com/documentation/safari-release-notes/safari-18_4-release-notes): "Fixed Wake Lock API for Home Screen Web Apps. (108573133)"; [MDN: WakeLock compatibility](https://developer.mozilla.org/en-US/docs/Web/API/WakeLock#browser_compatibility)). Chrome Android has supported it since Chrome 84 (same MDN data).
- **Notifications on iOS.** The `Notification` interface "is undefined, unless the page is a web app saved to the home screen. The app's manifest must have a non-default `display` value". Notifications are shown via the service worker's `showNotification()` (iOS 16.4+) ([MDN: Notification compatibility](https://developer.mozilla.org/en-US/docs/Web/API/Notification#browser_compatibility)). Whether a manifest `display` is still needed now that every Home Screen site opens as a web app was **not verified**. Permission must be requested "in response to direct user interaction" ([WebKit: Web Push for Web Apps on iOS and iPadOS](https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/)).
- **Push needs internet.** iOS Web Push "uses the same Apple Push Notification service that powers native push" ([WebKit](https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/)). Push messages come "from a server, whether or not the web app is in the foreground, or even currently loaded", and the service worker is started to handle them ([MDN: Push API](https://developer.mozilla.org/en-US/docs/Web/API/Push_API)).
- **Badging.** On iOS it works only for web apps saved to the Home Screen (16.4+). `navigator.setAppBadge` is not supported in Chrome Android ([MDN: setAppBadge compatibility](https://developer.mozilla.org/en-US/docs/Web/API/Navigator/setAppBadge#browser_compatibility)).
- **In-page full screen is not a substitute on iPhone.** `Element.requestFullscreen()` is "Only available on iPad, not on iPhone" ([MDN: requestFullscreen compatibility](https://developer.mozilla.org/en-US/docs/Web/API/Element/requestFullscreen#browser_compatibility)).

---

## 2. Giving a LAN-only Pi a certificate Phones trust

### Ground rules that apply to every option

- **Public CAs can't certify local names or private IPs.** "CAs SHALL NOT issue Certificates containing Internal Names or Reserved IP Addresses." That excludes `raspberrypi4`, `raspberrypi4.local` and `192.168.x.x` ([CA/B Forum Baseline Requirements v2.3.1, 4 Oct 2026, §4.2.2](https://github.com/cabforum/servercert/blob/main/docs/BR.md); the definitions of "Internal Name" and "Reserved IP Address" are in §1.6.1). Let's Encrypt says the same for `localhost` ([Let's Encrypt: certificates for localhost](https://letsencrypt.org/docs/certificates-for-localhost/)).
- **Publicly trusted certificates keep getting shorter.** The Baseline Requirements set a 200-day maximum since 2026-03-15, 100 days from 2027-03-15 and 47 days from 2029-03-15 ([BR §6.3.2 table](https://github.com/cabforum/servercert/blob/main/docs/BR.md)). This applies to any public CA, paid or free.
- **Chrome treats public and local roots differently.** Certificate Transparency enforcement and the 398-day maximum apply only to certificates chaining to roots in the Chrome Root Store ([Chrome Root Store FAQ](https://chromium.googlesource.com/chromium/src/+/main/net/data/ssl/chrome_root_store/faq.md)). Apple's 398-day limit "will not affect certificates issued from user-added or administrator-added Root CAs" ([Apple 102028](https://support.apple.com/en-us/102028)).
- **Apple's older iOS 13 rules.** TLS server certificates need RSA ≥ 2048 bits, SHA-2, the DNS name in the Subject Alternative Name, the `serverAuth` EKU, and "a validity period of 825 days or fewer" (for certificates issued after 2019-07-01) ([Apple 103769](https://support.apple.com/en-us/103769)). **Sources disagree on scope:** Apple's page says "All TLS server certificates" without saying whether private CAs are included. mkcert's source says the 825-day limit is one "that macOS/iOS apply to all certificates, including custom roots" ([mkcert cert.go L59–62](https://github.com/FiloSottile/mkcert/blob/1c1dc4ed27ed5936046b6398d39cab4d657a2d8e/cert.go#L59-L62)).

### Option A: a local CA installed on each Phone (mkcert or a hand-rolled CA)

The setup:

- **Pi.** Create a CA once and issue the Pi a server certificate. Its SANs can list `raspberrypi4.local`, `raspberrypi4` and the Pi's IP, because no public rules apply. mkcert's root is valid for 10 years ([cert.go L340](https://github.com/FiloSottile/mkcert/blob/1c1dc4ed27ed5936046b6398d39cab4d657a2d8e/cert.go#L340)), and its leaf certificates for "2 years and 3 months" ([cert.go L59–62](https://github.com/FiloSottile/mkcert/blob/1c1dc4ed27ed5936046b6398d39cab4d657a2d8e/cert.go#L59-L62)).
- **Each iPhone.**
  1. Get the CA file onto the phone: "use AirDrop, email the CA to yourself, or serve it from an HTTP server" ([mkcert README](https://github.com/FiloSottile/mkcert/blob/1c1dc4ed27ed5936046b6398d39cab4d657a2d8e/README.md#mobile-devices)).
  2. Settings › "Profile Downloaded" › Install. A downloaded profile is deleted if it isn't installed within 8 minutes. Apple says Stolen Device Protection must be turned off first unless the iPhone is in a familiar location ([Apple 102400](https://support.apple.com/en-us/102400)).
  3. Turn on full trust under Settings › General › About › Certificate Trust Settings. Profiles from email or a website need this step; MDM-installed ones don't ([Apple 102390](https://support.apple.com/en-us/102390)).
- **Each Android Phone.**
  1. Settings › Security & privacy › More security settings › Encryption & credentials › Install a certificate ([Pixel Help](https://support.google.com/pixelphone/answer/2844832?hl=en)). Choose "CA certificate" ([AOSP Settings: install_certificate_from_storage.xml](https://android.googlesource.com/platform/packages/apps/Settings/+/refs/heads/main/res/xml/install_certificate_from_storage.xml)).
  2. Android warns "Your data won't be private" before installing, and afterwards shows "Network may be monitored" ([AOSP Settings strings](https://android.googlesource.com/platform/packages/apps/Settings/+/refs/heads/main/res/values/strings.xml)). The phone needs a PIN, pattern or password; Android asks you to set one up if missing ([Pixel Help](https://support.google.com/pixelphone/answer/2844832?hl=en)).
  3. **Chrome on Android trusts user-added CAs.** `TrustStoreAndroid` "uses the Android cert systems to find user-added trust anchors" ([trust_store_android.h L22–24](https://chromium.googlesource.com/chromium/src/+/ab2e5d8ad16ca47ad4361c9517225f1ac884d255/net/cert/internal/trust_store_android.h#22)). The Chrome Certificate Verifier has been on by default on Android since Chrome 115 ([Chrome Root Store FAQ](https://chromium.googlesource.com/chromium/src/+/main/net/data/ssl/chrome_root_store/faq.md)). Ordinary Android apps ignore user CAs since Android 7 unless configured to use them, which is why mkcert's README talks about "enable user roots in the development build of your app" ([mkcert README](https://github.com/FiloSottile/mkcert/blob/1c1dc4ed27ed5936046b6398d39cab4d657a2d8e/README.md#mobile-devices)). That only matters for a native app, not for Chrome.

Renewal while mostly offline:

- **Everything happens on the Pi, without internet.** Re-issue the leaf certificate before it expires (≤ 825 days if Apple's rule applies to private CAs).
- **Phones need nothing** as long as the root CA stays the same.
- **Every new Phone, or a guest's Phone, needs the manual install.**

Risks and caveats:

- **mkcert is aimed at development.** It is "meant for development purposes, not production, so it should not be used on end users' machines". Whoever holds `rootCA-key.pem` "gives complete power to intercept secure requests" ([mkcert README](https://github.com/FiloSottile/mkcert/blob/1c1dc4ed27ed5936046b6398d39cab4d657a2d8e/README.md)).
- **mkcert itself is quiet.** The last release is v1.4.4 (April 2022) and the last commit April 2024 ([GitHub API, FiloSottile/mkcert](https://github.com/FiloSottile/mkcert/releases)). A hand-rolled CA (for example openssl) is the alternative that doesn't depend on it.

### Option B: a public domain with a Let's Encrypt DNS-01 certificate

The setup:

- **A real domain and a DNS provider with an API.** The ACME client on the Pi creates `_acme-challenge` TXT records. DNS-01 "can validate domain names whose webservers aren't exposed to the public internet" and supports wildcards. Downsides: "Keeping API credentials on your web server is risky", not every provider has an API, and propagation can take time ([Let's Encrypt: challenge types](https://letsencrypt.org/docs/challenge-types/)).
- **No per-Phone setup.** Any Phone trusts it, guests included.
- **Phones must resolve the name to the Pi's LAN IP without internet.** That means a local DNS override on Lars's network, such as dnsmasq `--address=/<domain>/<ip>` or `--host-record` ([dnsmasq man page](https://thekelleys.org.uk/dnsmasq/docs/dnsmasq-man.html)); see section 4. A public A record pointing at a private IP only works with internet, and DNS-rebind protection drops such answers where it's on: dnsmasq `--stop-dns-rebind` "Reject[s] … addresses from upstream nameservers which are in the private ranges" ([dnsmasq man page](https://thekelleys.org.uk/dnsmasq/docs/dnsmasq-man.html)).
- **The hostname becomes public.** "Let's Encrypt submits all certificates we issue to CT logs" ([Let's Encrypt: CT logs](https://letsencrypt.org/docs/ct-logs/)). A wildcard certificate keeps the specific hostname out of them.

Renewal while mostly offline (the Pi needs internet for every renewal):

| When | Let's Encrypt default lifetime | Authorization reuse |
|---|---|---|
| Now (2026-11) | 90 days ("classic" profile) | 30 days |
| From 2027-02-10 | 64 days | 10 days |
| From 2028-02-16 | 45 days | 7 hours |

- **The 45-day option already exists.** Opt-in 45-day certificates were planned for the `tlsserver` profile from 2026-05-13 ([Let's Encrypt: from 90 to 45](https://letsencrypt.org/2025/12/02/from-90-to-45), [upcoming features](https://letsencrypt.org/upcoming-features/), [cert lifetimes](https://letsencrypt.org/docs/cert-lifetimes/)).
- **When to renew.** Let's Encrypt recommends ACME Renewal Information (ARI), or renewing at about two-thirds of the lifetime. "Renewing at a hardcoded interval of 60 days will no longer be sufficient" ([from 90 to 45](https://letsencrypt.org/2025/12/02/from-90-to-45)).
- **Each renewal needs a fresh DNS change.** Once reuse drops to 7 hours, the TXT record must be rewritten at every renewal. A planned **DNS-PERSIST-01** challenge would use a standing TXT record that "can be reused for new issuance and all subsequent renewals" ([Let's Encrypt, 2026-02-18](https://letsencrypt.org/2026/02/18/dns-persist-01)).
- **DNS-PERSIST-01 is not confirmed in production.** The last staff statement found (2026-06-25) says "We will not be deploying dns-persist-01 until" an open spec issue is resolved ([Let's Encrypt community thread](https://community.letsencrypt.org/t/dns-persist-01-deployment-status-and-timeline/246468)).
- **If Lars is offline longer than the remaining lifetime, the certificate expires and Phones get a certificate error.** The offline-time limit is the certificate lifetime minus the renewal margin. That is an inference from the lifetimes above, not tested.
- **A paid public CA doesn't escape this.** It is bound by the same 200→100→47-day maximums ([BR](https://github.com/cabforum/servercert/blob/main/docs/BR.md)).

### Other options found

- **Let's Encrypt IP-address certificates: not usable for a LAN IP.** They exist (generally available since 2026-01-15), but "IP address certificates must be short-lived" (about 6 days) ([Let's Encrypt, 2026-01-15](https://letsencrypt.org/2026/01/15/6day-and-ip-general-availability)). DNS-01 "cannot be used to validate IP Addresses" ([challenge types](https://letsencrypt.org/docs/challenge-types/)), and private IPs are Reserved IP Addresses that no public CA may certify ([BR](https://github.com/cabforum/servercert/blob/main/docs/BR.md)).
- **Self-signed certificate that users click through: no app features in Chrome.**
  - Chrome refuses to register a service worker whose script comes with a certificate error ("An SSL certificate error occurred when fetching the script.", [service_worker_loader_helpers.cc L191–200](https://chromium.googlesource.com/chromium/src/+/ab2e5d8ad16ca47ad4361c9517225f1ac884d255/content/browser/service_worker/service_worker_loader_helpers.cc#191)).
  - Installability needs security level `SECURE` (above), so such a page is not installable either.
  - Safari's behaviour with a clicked-through certificate was **not verified**.
- **Chrome flag "treat insecure origin as secure" (Android only, per Phone).**
  - `chrome://flags/#unsafely-treat-insecure-origin-as-secure` is registered for all platforms including Android (`kOsAll`, [about_flags.cc L8084–8088](https://chromium.googlesource.com/chromium/src/+/ab2e5d8ad16ca47ad4361c9517225f1ac884d255/chrome/browser/about_flags.cc#8084); `kOsAll` includes `kOsAndroid`, [L443](https://chromium.googlesource.com/chromium/src/+/ab2e5d8ad16ca47ad4361c9517225f1ac884d255/chrome/browser/about_flags.cc#443)).
  - It feeds the secure-origin allowlist ([is_potentially_trustworthy.h L39–51](https://chromium.googlesource.com/chromium/src/+/ab2e5d8ad16ca47ad4361c9517225f1ac884d255/net/base/is_potentially_trustworthy.h#39)), and Chrome's installability check accepts allowlisted origins ([installable_evaluator.cc L316–322](https://chromium.googlesource.com/chromium/src/+/ab2e5d8ad16ca47ad4361c9517225f1ac884d255/components/webapps/browser/installable/installable_evaluator.cc#316)).
  - Whether a WebAPK then installs for an `http://` LAN origin was **not tested**.
  - iOS has no equivalent. The W3C spec allows browsers to let users mark origins trustworthy "to support developers who run staging servers" ([Secure Contexts §7.2](https://w3c.github.io/webappsec-secure-contexts/)).

---

## 3. Mixed content: an HTTPS page needs `wss://` to the broker

- **The WebSocket handshake is a fetch.** It runs with `ws:` mapped to `http:` and `wss:` to `https:`, "to integrate well with fetching" ([WHATWG WebSockets §2.2](https://websockets.spec.whatwg.org/)).
- **Mixed content blocks it.** A request from an HTTPS page is allowed only if its URL is potentially trustworthy; everything that can't be auto-upgraded (images, audio, video) is blocked ([W3C Mixed Content §3, §4.4](https://w3c.github.io/webappsec-mixed-content/)).
- **Safari blocks it at the source.** WebKit's `WebSocket::connect` runs `MixedContentChecker::shouldBlockRequest` and fails the connection ([WebSocket.cpp L337–345](https://github.com/WebKit/WebKit/blob/0dea5ba29ece4b7f2570a46f688e5d4f8cbd756a/Source/WebCore/Modules/websockets/WebSocket.cpp#L337-L345)).
- **Exception: `ws://localhost`.** `localhost`/`127.0.0.1` URLs are potentially trustworthy, so `ws://localhost:9001` from an HTTPS page on the same device is allowed ([Secure Contexts §3.1](https://w3c.github.io/webappsec-secure-contexts/), [MDN: Mixed content](https://developer.mozilla.org/en-US/docs/Web/Security/Defenses/Mixed_content)). This helps the Panel, which runs on the Pi itself, not Phones.
- **Chrome-only carve-out (Local Network Access).** "`ws://` connections initiated from an `https://` page are exempted from Mixed Content blocking when the URL host is … a private or loopback IP literal … `localhost` … or a `.local` mDNS hostname", gated behind a "local network" permission prompt. "If a local endpoint is addressed via a custom non-`.local` DNS hostname, connect over `wss://`" ([Chrome: Local Network Access guide](https://developer.chrome.com/docs/modern-web-guidance/guides/security/local-network-access)). WebSocket gating ships in Chrome 147 on desktop and Android ([blink-dev Intent to Ship](https://groups.google.com/a/chromium.org/g/Blink-dev/c/O6GMKt44Ups)). Caveats:
  - The checks apply "only when a request crosses from a less private address space into a more private" one ([guide](https://developer.chrome.com/docs/modern-web-guidance/guides/security/local-network-access)).
  - A page served from the Pi's own LAN IP is already "local", and whether the exemption applies to such local-to-local connections was **not verified**.
  - Safari has no such exemption (WebKit source above).

What `wss://` means for the broker's listener:

- **TLS on Mosquitto's own WebSocket listener.**
  - `certfile` and `keyfile` are available for all listeners, including `protocol websockets`. With the legacy libwebsockets build "only a reduced TLS feature set is available, namely `cafile`, `certfile`, `keyfile`, `ciphers`, and `ciphers_tls1.3`" ([mosquitto.conf(5)](https://mosquitto.org/man/mosquitto-conf-5.html)).
  - The certificate and key "will be reloaded when Mosquitto receives a SIGHUP signal", so a renewed certificate needs a SIGHUP, not a restart (same page).
  - The certificate must cover the hostname the page uses for the broker.
- **TLS terminated by a reverse proxy in front of a plain `ws://127.0.0.1:9001`.**
  - Example nginx config: `proxy_set_header Upgrade $http_upgrade; proxy_set_header Connection "upgrade";`. nginx closes the connection if the backend sends nothing for 60 s by default, unless `proxy_read_timeout` is raised or the backend sends pings ([nginx: WebSocket proxying](https://nginx.org/en/docs/http/websocket.html)).
  - With the proxy on the same host and port as the Dashboard (for example a `/mqtt` path), the page and the broker share one certificate. The broker's listener can then bind to localhost only. This is a design possibility, not a recommendation.
- **If the Dashboard stays on plain HTTP, `ws://` works on both platforms**, but section 1's secure-context features are lost.

---

## 4. Name resolution without internet

| Name | iOS | Android Chrome | Notes |
|---|---|---|---|
| `raspberrypi4.local` (mDNS) | Yes | Yes on Android 12+ over Wi-Fi; no on 11 and older, or over VPN or mobile data | The Pi answers by default (Avahi) |
| `raspberrypi4` (single label) | Only if Lars's Wi-Fi DNS server knows the name | Same | Depends on the router, not the Phone |
| Fixed IP (`192.168.x.y`) | Yes | Yes | Needs a static IP or DHCP reservation; a certificate with an IP SAN needs a local CA |
| A public domain name | Only with internet or a local DNS override | Same; also broken offline if Chrome "Secure DNS" uses a custom provider | Needs a local DNS override to work offline |

Sources:

- **The Pi side.** "By default any Raspberry Pi running Raspberry Pi OS responds to" `raspberrypi.local`; Avahi updates the `.local` address when the hostname changes ([Raspberry Pi: remote access](https://www.raspberrypi.com/documentation/computers/remote-access.html)). For this Pi that means `raspberrypi4.local`.
- **iOS.**
  - Resolving a name "ending with `.local`", per RFC 6762, is a local-network DNS operation of the system resolver ([Apple TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy); [RFC 6762](https://www.rfc-editor.org/rfc/rfc6762)).
  - Local network privacy applies to apps, but "Traffic originating from WKWebView, SFSafariViewController, and Safari doesn't require local network access" (TN3179).
  - TN3179 doesn't name Home Screen web apps explicitly, so their exemption is an inference.
- **Android.**
  - "Starting from November 2021, Android resolver supports mDNS .local resolution", using RFC 6762 one-shot queries via `getaddrinfo()`. "VPN and mobile data connections are excluded from .local resolution" ([AOSP: DNS Resolver](https://source.android.com/docs/core/ota/modular-system/dns-resolver)).
  - It shipped through a Play system update (DnsResolver Mainline module). It was observed working on Android 12 and is likely missing on 10 and 11 ([Esper](https://www.esper.io/blog/android-dessert-bites-26-mdns-local-47912385)). **Sources differ on the version:** AOSP gives only a date; Esper's intro says Android 13 while its body says 12.
  - Chrome hands `*.local` address lookups to the system resolver, "even if the secure dns mode is SECURE" ([host_resolver_manager.cc L1477–1503](https://chromium.googlesource.com/chromium/src/+/ab2e5d8ad16ca47ad4361c9517225f1ac884d255/net/dns/host_resolver_manager.cc#1477)).
  - For other names in Secure mode, the system resolver is not allowed (same lines, `secure_dns_mode != SecureDnsMode::kSecure`). A custom Secure DNS provider in Chrome therefore can't resolve a locally overridden public name offline (inference from the source).
- **Single-label names.** These aren't mDNS. They resolve only if the network's DNS server knows them, for example dnsmasq on a router, which registers DHCP client hostnames and can append a local domain (`--domain`, `--expand-hosts`) ([dnsmasq man page](https://thekelleys.org.uk/dnsmasq/docs/dnsmasq-man.html)). What DNS Lars's Wi-Fi router runs is unknown.
- **Browser warnings for plain HTTP on LAN names.**
  - Chrome 154+ asks before loading HTTP pages by default, but "Non-unique hostnames, local IP addresses, and single-label hostnames will also not show warnings". Decisions are remembered for 15 days ([Chromium: Ask-before-HTTP adoption guide](https://chromium.googlesource.com/chromium/src/+/main/docs/security/ask-before-http/ask-before-http-adoption-guide.md); [Google: HTTPS by default](https://blog.google/security/https-by-defau/)).
  - Safari 18.2+ on iOS tries HTTPS first and "Only if the secure page load fails will Safari fall back to non-secure HTTP". An optional "Not Secure Connection Warning" setting makes it ask first ([WebKit: Features in Safari 18.2](https://webkit.org/blog/16301/webkit-features-in-safari-18-2/)).

---

## 5. Open caveats and unverified points

1. **iOS over plain HTTP is not tested on a device.** WebKit says there are zero installability requirements; that this means "standalone over `http://` on a LAN IP in iOS 27" is an inference.
2. **Android Wi-Fi without internet.** AOSP describes Wi-Fi networks that fail internet validation being avoided as the default network, "triggering a fallback to mobile data", unless the user approved the network for use without internet ([AOSP: Wi-Fi network selection](https://source.android.com/docs/core/connect/wifi-network-selection)). How this affects Chrome reaching the Pi's LAN address on a Phone that also has mobile data was **not verified**. `.local` resolution is excluded on mobile data (section 4).
3. **Installing on Android needs Google's WebAPK server once,** and later updates use it too. The offline-install fallback was read from source only (section 1).
4. **Notifications on iOS without a manifest `display`** in the iOS 26+ "every site is a web app" world: not verified.
5. **Chrome's Local Network Access may extend to local-to-local requests.** Its first milestone covers public-to-local only; Chrome "plans to extend protections later to requests from a local server" such as `https://router.local` to other local servers ([Chrome blog: Local Network Access](https://developer.chrome.com/blog/local-network-access)). A Dashboard served from the Pi talking to a broker on the Pi might then see a permission prompt in a future Chrome.
6. **Apple's 825-day rule for private CAs:** Apple's page is ambiguous, and mkcert's source says it applies (section 2).
7. **DNS-PERSIST-01** is not confirmed in production as of 2026-11-28 (section 2).
8. **Self-signed click-through certificates on Safari** (service workers, `wss://`) were not verified.
