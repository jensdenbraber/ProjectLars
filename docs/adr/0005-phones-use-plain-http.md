---
status: accepted
---

# Phones open the Dashboard over plain HTTP

Phones open the Dashboard at `http://lars.local`, served by nginx on the Pi, and reach the broker through the same server at `ws://lars.local/mqtt`. The Panel opens `http://localhost`, which browsers already treat as secure. There's no certificate, nothing listens on port 443, and the Dashboard has no service worker.

A reader may wonder why a Dashboard that switches Appliances isn't on HTTPS. Everything runs on Lars's own Wi-Fi, and the broker already limits what Phones may write, per listener. What HTTPS would buy here is browser features, not secrecy. Android Chrome opens a Home Screen icon without browser bars only for an HTTPS page whose certificate the Phone trusts, and service workers and Wake Lock need HTTPS on every Phone. iPhones open a Home Screen icon full-screen over plain HTTP anyway. A trusted certificate is costly for a camper that's online only at times. A public one needs a domain, internet for every renewal (about every two months now, every month from 2028) and a local DNS entry on Lars's router. An own CA works offline, but every Phone has to install its root by hand (Android then shows a lasting "network may be monitored" notice), and the Pi's certificate expires about every two years unless a new image is built in time. We chose the simpler setup and accept that Android opens the Dashboard in a Chrome tab with the address bar.

## Considered options

- **HTTPS with an own CA:** full-screen on Android, at the cost of an install on every Phone, two more secrets and a certificate that expires.
- **HTTPS with a public domain and Let's Encrypt DNS-01:** nothing to install on Phones, but it depends on internet, a DNS provider and Lars's router.
- **Caddy's automatic local CA:** it issues 12-hour certificates using the Pi's clock, which can be wrong when Lars is offline.

## Consequences

- On Android the Dashboard runs in a Chrome tab, so the Phone layout must fit around Chrome's address bar.
- Phones get no service worker, Wake Lock, notifications or `crypto.randomUUID()`. A feature that needs a secure context reopens this decision.
- Switching to HTTPS later is small on the Pi: an own CA and an HTTPS server block in nginx. The Dashboard already picks `ws://` or `wss://` from the page. But `https://lars.local` is a different address, so every Phone installs the root and adds its Home Screen icon again.

Decided in [Serving the Dashboard to the Panel and Phones](https://github.com/jensdenbraber/ProjectLars/issues/88).
