# Reaching Lars from outside its Wi-Fi

Research for [Reaching Lars from outside its Wi-Fi](https://github.com/jensdenbraber/ProjectLars/issues/114), feeding [Verdicts: next, later or never](https://github.com/jensdenbraber/ProjectLars/issues/116) on the map [Gap inventory for Lars](https://github.com/jensdenbraber/ProjectLars/issues/109). Checked 2026-11-29.

**Options, needs and rough effort only.** Nothing here designs a solution or picks a winner. Every fact comes from the vendor's own docs, a spec or the project's repo, read on 2026-11-29. **Nothing was set up or tested**: not on the Pi, not on a Phone.

Two questions:

- **(a) Remote access:** using the Dashboard on a Phone that is not on Lars's Wi-Fi.
- **(b) Warnings on a closed Phone:** a Caution or an Alarm reaching a Phone while the Dashboard is not open on it.

---

## 0. Where this starts from

Decisions made elsewhere that this file builds on rather than repeats:

- **Today's Dashboard** connects straight from the browser to `ws://raspberrypi4:9001`, with no credentials and `keepalive: 0` ([src/pages/App.js L22 on dev](https://github.com/jensdenbraber/ProjectLars/blob/b50bc1b5e066861cd2ff4806cc25287eadc02269/src/pages/App.js#L22)).
- **The fresh Dashboard** is a static SPA that asks nothing of the web server serving it ([ADR 0001](https://github.com/jensdenbraber/ProjectLars/blob/b50bc1b5e066861cd2ff4806cc25287eadc02269/docs/adr/0001-static-spa-asks-nothing-of-its-server.md)). It derives the broker URL from the page's own address: the same host, `ws://` on an `http` page and `wss://` on an `https` page, with only the port or path fixed at build time. It uses MQTT 3.1.1 with a 10 s keepalive and retries every second ([Live-state layer](https://github.com/jensdenbraber/ProjectLars/issues/86)).
- **HTTPS** (from [Opening the Dashboard app-like on a Phone over local Wi-Fi](https://github.com/jensdenbraber/ProjectLars/issues/82)):
  - Service workers, notifications and push need HTTPS with a certificate the Phone trusts.
  - An HTTPS page can't open `ws://`, so the broker then needs `wss://`.
  - Push while the Dashboard is closed needs internet on the Phone, through Apple's or Google's push service.
- **Warnings** (from [Warnings and thresholds](https://github.com/jensdenbraber/ProjectLars/issues/74)):
  - Warnings are silent and never break through at night.
  - A Phone shows Warnings only while the Dashboard is open on it. The reasons: the page is plain HTTP, push would need internet, and push would need a sender on Lars.
  - Notifications to a closed Phone were put out of scope there, like remote access.
- **Warnings are worked out in the browser.** In the fresh Dashboard they are a pure step inside the live-state layer (`live/warnings.ts`), next to the protocol module (`live/protocol.ts`) ([Live-state layer](https://github.com/jensdenbraber/ProjectLars/issues/86)).
- **Whether Lars has internet** is still open. [Survey the Pi and Panel in Lars](https://github.com/jensdenbraber/ProjectLars/issues/84) is waiting for the next visit to Lars.

---

## 1. What Lars needs, for both features

### 1.1 Internet at Lars

Both features need Lars itself to be online, not just the Phone. Lars's internet would come from one of these:

- **A mobile router with a SIM**, which needs a data plan.
- **Campsite Wi-Fi.** The Pi 4, or a router in Lars, joins the Pitch's network as a Wi-Fi client.
  - Travel routers do this in a "Repeater" mode. GL.iNet's docs describe "connecting the router to another existing wireless network", such as hotel Wi-Fi, in a mode that "creates its own subnet" ([GL.iNet: Repeater](https://docs.gl-inet.com/router/en/4/interface_guide/internet_repeater/)).
  - **Captive portals** (a login page on the campsite Wi-Fi) need extra handling. GL.iNet has a login mode for them, and warns that "some services will be suspended" while it is on (same page).
  - A headless Pi can't log in to a captive portal by itself; nothing in this research covers that.

Who provides Lars's Wi-Fi today (a router, or the Pi itself) is unknown. It matters, because a Pi whose one Wi-Fi radio already serves Lars's Wi-Fi can't also join campsite Wi-Fi without extra hardware. **Not verified.**

**When Lars is offline, both features stop.** No remote access, and no Warnings reach a closed Phone. See 1.6.

### 1.2 No way in: Lars has to dial out

- **No public, reachable address can be assumed.** Carrier-grade NAT is common enough that the IETF reserved a shared address block "to accommodate the needs of Carrier-Grade NAT (CGN) devices" ([RFC 6598](https://www.rfc-editor.org/rfc/rfc6598)). Tailscale notes that "ISPs can no longer afford to give one entire public IP address to every home on their network" ([Tailscale: How NAT traversal works](https://tailscale.com/blog/how-nat-traversal-works)).
- **Campsite Wi-Fi** puts Lars behind the campsite's NAT and firewall (see 1.1).
- Whether Lars's SIM gets a public IP is a check, not a fact.
- **So every option below starts from Lars and connects out:**
  - a VPN client with relays;
  - a tunnel daemon;
  - an MQTT bridge;
  - an HTTPS call to a push or messaging API.
- **Port forwarding on Lars's router** works only with a public IP, and it would put the broker straight on the internet. It is listed in section 2 as not viable.

### 1.3 HTTPS only where a browser needs it

- **Where it isn't needed:** a VPN gives the Phone an ordinary network path to the Pi. The Dashboard can then stay on plain HTTP with `ws://`, as it is now (section 2.1).
- **Where it is needed:**
  - when the Phone opens the Dashboard at a public HTTPS address (a tunnel, or a hosted copy);
  - for Web Push, which needs a service worker and `PushManager`. `PushManager` is `[SecureContext]` ([W3C Push API §7](https://www.w3.org/TR/push-api/)), and the rest is in [Opening the Dashboard app-like on a Phone over local Wi-Fi](https://github.com/jensdenbraber/ProjectLars/issues/82).
- **ntfy, Pushover, Telegram and SMS** deliver through their own app or the phone's SMS app, so they don't need the Dashboard to be HTTPS at all (section 3).

### 1.4 Access control on the broker

- **Remote access can send Commands.** Anyone who reaches the Dashboard or the broker from outside can switch Appliances, such as the boiler or the water pump.
- **The broker's auth on Lars is unknown.**
  - Mosquitto 2.x sets `allow_anonymous` to `false` by default once listeners are configured ([mosquitto.conf(5)](https://mosquitto.org/man/mosquitto-conf-5.html)).
  - Today's Dashboard connects without credentials (section 0).
  - So Lars's broker probably sets `allow_anonymous true`, or runs Mosquitto 1.6 or older, which defaulted to anonymous (same page). This is an inference, **not checked on Lars**.
- **The options differ in who can reach the broker:**
  - a VPN limits it to enrolled devices;
  - a public tunnel or a cloud broker needs an extra login, broker credentials, or both.

### 1.5 A sender on Lars (Warnings only)

- **A closed Phone runs no Dashboard**, so something must keep working out Warnings while no Phone is open. Today that logic lives only in the Dashboard (section 0).
- **What the sender needs:**
  - Readings from the broker;
  - the same rules, hold times and margins as [Warnings and thresholds](https://github.com/jensdenbraber/ProjectLars/issues/74);
  - its own record of which Warnings it has already sent;
  - an outbound HTTPS call per notification (or an SMS).
- **Where it runs is a design question.** It could be a service on the Pi; the Panel's always-open Dashboard is another candidate. Either way, it relies on the Pi's clock being right, which is the subject of [Keeping the right time on the Pi without internet](https://github.com/jensdenbraber/ProjectLars/issues/90).
- **Which runtime is installed on the Pi** (Node.js or Python) is unknown. [Existing GPIO-to-MQTT bridges](https://github.com/jensdenbraber/ProjectLars/issues/95) left the same question open.

### 1.6 Silence is ambiguous

If Lars loses internet or power, no Warning arrives and nothing on the Phone says so. None of the push services below notices that a sender has gone quiet. Telling "all fine" from "Lars is offline" needs something more, such as a heartbeat checked from outside Lars. That piece was **not researched here**.

### 1.7 The night rule meets push

[Warnings and thresholds](https://github.com/jensdenbraber/ProjectLars/issues/74) says Warnings never make a sound and never break through at night. A notification on a closed Phone plays a sound unless it is sent quietly. Each channel's quiet level:

| Channel | Quiet option | Source |
|---|---|---|
| ntfy | Priority 1 ("min") and 2 ("low"): "No vibration or sound" | [ntfy: Sending messages](https://docs.ntfy.sh/publish/) |
| Pushover | Priority −1: a notification with no sound or vibration; −2: no notification at all. Quiet hours turn priority 0 into −1 | [Pushover API](https://pushover.net/api) |
| Telegram | `disable_notification`: "Users will receive a notification with no sound" | [Telegram Bot API](https://core.telegram.org/bots/api) |
| Web Push | A notification must always be shown: "Safari doesn't support invisible push notifications … If you don't, Safari revokes the push notification permission" | [Apple: Sending web push notifications](https://developer.apple.com/documentation/usernotifications/sending-web-push-notifications-in-web-apps-and-browsers) |
| SMS | Whatever the Phone does for SMS | n/a |

Whether a closed-Phone Warning may make a sound is a product decision for the map. It is not a technical limit.

---

## 2. Remote access options

### Summary

| Option | What runs where | Static Dashboard + `ws://` as-is? | Security exposure | Running cost | Rough effort |
|---|---|---|---|---|---|
| **Tailscale** (mesh VPN, hosted control) | `tailscaled` on the Pi, or Tailscale on a GL.iNet-style router advertising Lars's LAN. The Tailscale app on each Phone. Tailscale's servers coordinate; its relays carry traffic when no direct path exists | **Yes.** Plain HTTP and `ws://` over the tunnel; MagicDNS resolves the short name `raspberrypi4` | Only enrolled devices. Tailscale (the company) runs the control plane; relays can't decrypt | Free Personal plan (up to 6 users, unlimited user devices) | **S** |
| **WireGuard or Headscale with your own hub** | A WireGuard peer on the Pi with keepalive; a hub with a public UDP endpoint (a VPS, or a home router with a public IP); WireGuard on each Phone | **Yes**, same as Tailscale | Only key holders. You run and patch the hub | VPS from €5.49/month excl. VAT (Hetzner CPX02, Helsinki); €0 if a home router can be the hub | **M** |
| **Cloudflare Tunnel + Cloudflare Access** | `cloudflared` on the Pi dials out; Cloudflare serves a public hostname under your own domain | **No.** The page becomes HTTPS, so the broker must be `wss://` through the same tunnel, on a path or a Cloudflare-proxied port | A public URL. Needs Access (a login) or broker auth. Cloudflare terminates TLS, so it sees the traffic | Tunnel on all plans; Access free up to 50 users; a domain (registration fee, not priced) | **M** |
| **Tailscale Funnel** | Like Tailscale, but Funnel relays publish the Pi to the whole internet on `*.ts.net` | **No.** HTTPS only, so `wss://`; ports 443, 8443 or 10000 | Public, with no visitor login, so broker auth is a must. Beta; bandwidth-limited | Free (all plans) | **M** |
| **Cloud MQTT bridge + hosted Dashboard** | A Mosquitto bridge on the Pi to a cloud broker over TLS; a copy of the Dashboard on a public HTTPS static host, connecting to the cloud broker with `wss://` | **No.** The broker URL no longer follows the page address; credentials in the browser; a second build and deploy | All Readings and Commands pass through a third party. A leaked login can switch Appliances from anywhere | EMQX Serverless: free quota of 1 GB and 1M session minutes a month. HiveMQ Cloud: Starter from $0.34/h + $0.80 per million messages | **L** |
| Port forwarding on Lars's router | Router forwards a public port to the Pi | n/a | The broker on the open internet | n/a | **Not viable** without a public IP (1.2) |

Effort scale (section 4): **S** = setup only, no Dashboard code; **M** = setup plus a Dashboard or Pi configuration change; **L** = Dashboard and Pi changes across several pieces.

### 2.1 Tailscale

- **What it is.** A WireGuard-based mesh VPN. Devices "communicate using a DERP server as a relay" when no direct path works, and "it's impossible for a DERP server to decrypt your traffic" ([Tailscale: DERP servers](https://tailscale.com/kb/1232/derp-servers)). Tailscale tries direct connections first and falls back to relays "only … in cases where direct connections fail" ([How NAT traversal works](https://tailscale.com/blog/how-nat-traversal-works)). That covers Lars behind carrier-grade NAT or campsite NAT.
- **Install on the Pi.** Tailscale documents a one-line install script and apt repositories for Raspberry Pi OS Trixie, Bookworm and Bullseye ([Tailscale: Install on Linux](https://tailscale.com/docs/install/linux), [packages](https://pkgs.tailscale.com/stable/)).
- **Or on the router.** GL.iNet routers have had Tailscale since firmware v4.2 (marked beta; some models lack the memory). "Advertise LAN Subnets" makes "resources on the device's LAN side … accessed through the Tailscale virtual network" ([GL.iNet: Tailscale](https://docs.gl-inet.com/router/en/4/interface_guide/tailscale/)). Then nothing would need installing on the Pi.
- **Names.** MagicDNS registers each machine name and adds search domains, so `ping monitoring` and `ping monitoring.yak-bebop.ts.net` are equivalent. The Phone's app must accept the tailnet's DNS settings ([Tailscale: MagicDNS](https://tailscale.com/kb/1081/magicdns)). The fresh Dashboard derives the broker URL from the page address (section 0), so `http://raspberrypi4/` over the tailnet would lead to `ws://raspberrypi4:<port>`.
- **Keys.** Node keys expire after 180 days by default; "connections to/from the given endpoint will stop working" until the device logs in again. Expiry can be disabled per device, "such as trusted servers" ([Tailscale: Key expiry](https://tailscale.com/kb/1028/key-expiry)).
- **When Tailscale's control server is unreachable**, the network "will mostly continue to function". But "keys cannot be refreshed", and new devices can't join ([What happens if the coordination server is down?](https://tailscale.com/kb/1091/what-happens-if-the-coordination-server-is-down)).
- **One VPN at a time on Android.** "There can be only one VPN connection running at the same time. The existing interface is deactivated when a new one is created" ([Android VpnService](https://developer.android.com/reference/android/net/VpnService)). A Phone that already runs another VPN can't run Tailscale alongside it.
- **Cost.** The Personal plan is $0 with up to 6 users and unlimited user devices. The next tier, Standard, is $8 per user per month ([Tailscale pricing](https://tailscale.com/pricing)).
- **Optional HTTPS on top.** This is what Web Push would need (section 3.5), not what remote access needs.
  - `tailscale cert` gets a Let's Encrypt certificate for `<machine>.<tailnet>.ts.net`. It lasts 90 days and you renew it yourself.
  - The machine's full name is published in Certificate Transparency logs ([Tailscale: Enabling HTTPS](https://tailscale.com/kb/1153/enabling-https)).
  - `tailscale serve` proxies tailnet traffic to a local port, subject to the access rules ([Tailscale Serve](https://tailscale.com/kb/1312/serve)). Its docs don't mention WebSockets, and an open issue reports WebSocket drops through Serve every 10–40 s ([tailscale/tailscale#18827](https://github.com/tailscale/tailscale/issues/18827), opened 2026-02-27).

### 2.2 WireGuard, or Headscale, with your own hub

- **WireGuard needs one peer whose address the others know.** "The client configuration contains an *initial* endpoint of its single peer (the server)", and the server learns client endpoints from authenticated traffic ([WireGuard](https://www.wireguard.com/)).
- **A peer behind NAT "must keep the NAT/firewall mapping valid"** with `PersistentKeepalive`; 25 s is the suggested value ([WireGuard quickstart](https://www.wireguard.com/quickstart/)).
- **So Lars, behind NAT, needs a hub with a reachable endpoint:**
  - a rented server: Hetzner's cheapest cloud server, CPX02 (1 vCPU, 1 GB RAM, 20 TB traffic), costs €5.49 a month excl. VAT in Helsinki, €6.49 in Falkenstein or Nuremberg, with IPv4 included ([Hetzner: Regular Performance](https://www.hetzner.com/cloud/regular-performance/));
  - or a home connection with a public IP, if there is one (unknown).
- **Headscale** is "an open source, self-hosted implementation of the Tailscale control server" (v0.29.8, 2026-11-26) ([juanfont/headscale](https://github.com/juanfont/headscale)). It keeps the Tailscale apps but needs the same kind of public server.
- **The Dashboard is unchanged:** plain HTTP and `ws://` over the tunnel address.

### 2.3 Cloudflare Tunnel + Cloudflare Access

- **Outbound only.** `cloudflared` makes "an outbound-only, post-quantum encrypted connection", with no inbound ports ([Cloudflare Tunnel](https://developers.cloudflare.com/tunnel/)).
- **A domain on Cloudflare is "required to publish applications".** A route maps a public hostname to a local service such as `http://localhost:80` ([Set up Cloudflare Tunnel](https://developers.cloudflare.com/tunnel/setup/)).
- **WebSockets.** "Cloudflare Tunnel has full support for Websockets" ([Tunnels FAQ](https://developers.cloudflare.com/cloudflare-one/faq/cloudflare-tunnels-faq/)). Cloudflare closes a WebSocket "when no data is transmitted in either direction for a period of time" ([Cloudflare: WebSockets](https://developers.cloudflare.com/network/websockets/)). The Dashboard's 10 s MQTT keepalive keeps data flowing.
- **What must change in the Dashboard:**
  - The page is served over HTTPS at Cloudflare's edge, so the broker must be `wss://` on the same hostname.
  - The fresh Dashboard fixes only the broker's port or path. Cloudflare proxies HTTPS only on ports 443, 2053, 2083, 2087, 2096 and 8443 ([Cloudflare: network ports](https://developers.cloudflare.com/fundamentals/reference/network-ports/)). So the port or path chosen in [Serving the Dashboard to the Panel and Phones](https://github.com/jensdenbraber/ProjectLars/issues/88) decides whether the same build works through the tunnel.
  - The tunnel's hostname doesn't resolve on Lars's Wi-Fi without internet, so a Phone would use two addresses: one at Lars, one away.
- **Exposure.** Without a login in front, the Dashboard and broker are on a public URL. Cloudflare's Zero Trust Free plan is $0 for up to 50 users and lists Zero Trust Network Access as included. Pay-as-you-go is $7 per user per month ([Cloudflare Zero Trust plans](https://www.cloudflare.com/plans/sase-zero-trust.md)). Cloudflare terminates TLS, so Cloudflare can read the traffic.
- **A side effect.** The public hostname has a publicly trusted certificate, so it is a secure context. Service workers and Web Push would work there, but only while Lars has internet.

### 2.4 Tailscale Funnel

- **Public.** Funnel shares a local service "for anyone to access—even if they don't use Tailscale" ([Tailscale Funnel](https://tailscale.com/kb/1223/funnel)).
- **Limits.** It listens only on ports 443, 8443 and 10000, over TLS. It is "subject to non-configurable bandwidth limits", is in beta, and is available on all plans (same page).
- **No visitor login.** The page describes none, so the broker would need its own credentials. The Dashboard would need `wss://`, as in 2.3.

### 2.5 Cloud MQTT bridge + a hosted Dashboard

- **The bridge.** A Mosquitto bridge (`connection`, `address`, `topic <pattern> [in|out|both] …`, `remote_username`/`remote_password`) connects the Pi's broker to a remote broker. TLS needs `bridge_cafile`, `bridge_capath` or `bridge_tls_use_os_certs` ([mosquitto.conf(5)](https://mosquitto.org/man/mosquitto-conf-5.html)). The man page describes bridges over MQTT/TLS, not over WebSockets.
- **Cloud brokers:**
  - **EMQX Serverless:** a free monthly quota of 1 million session minutes, 1 GB of traffic and 1 million rule actions. Beyond that, $2 per million session minutes and $0.15 per GB. Capacity is "up to 1,000" sessions ([EMQX pricing](https://www.emqx.com/en/pricing)). Ports 8883 (mqtts) and 8084 (wss) are enabled by default ([EMQX Serverless](https://docs.emqx.com/en/cloud/latest/create/serverless.html)).
  - **HiveMQ Cloud:** on 2026-11-29 the pricing page listed Starter at "From $0.34/hour" plus $0.80 per million messages (15-day trial), and no free cloud plan ([HiveMQ pricing](https://www.hivemq.com/pricing/fully-managed/)). HiveMQ's product page still has a "Start Free" button without stated limits ([HiveMQ Cloud](https://www.hivemq.com/cloud/)). Whether a free tier still exists is **unclear**.
- **What must change:**
  - The Dashboard would run from a public HTTPS static host and connect to the cloud broker's `wss://` address. That breaks "broker URL from the page address" ([Live-state layer](https://github.com/jensdenbraber/ProjectLars/issues/86)), so this copy needs its own build or setting.
  - It needs MQTT credentials in the browser.
  - Commands need the bridge to carry topics both ways.
- **Exposure.** Every Reading and every Command passes through the cloud broker, and a leaked login lets anyone switch Appliances.
- **Data volume.** Whether Lars's traffic fits a 1 GB/month quota is unknown; see [Watch live MQTT traffic on Lars's broker](https://github.com/jensdenbraber/ProjectLars/issues/77).

### 2.6 Other options seen, not mapped further

- **ZeroTier:** a mesh VPN like Tailscale. The free plan covers "10 devices, one network"; Essential is $18 a month ([ZeroTier pricing](https://www.zerotier.com/pricing/)).
- **Home Assistant with Home Assistant Link** (formerly Home Assistant Cloud): €7.50 a month or €75 a year excl. tax, including remote access ([Nabu Casa pricing](https://www.nabucasa.com/pricing/)). It would mean moving Lars onto Home Assistant, which is far outside the Dashboard's plan.

---

## 3. Warnings on a closed Phone

### Summary

| Option | What runs where | Static Dashboard + `ws://` as-is? | Security exposure | Running cost | Rough effort |
|---|---|---|---|---|---|
| **ntfy** (ntfy.sh) | The sender on Lars POSTs to `ntfy.sh/<topic>`; the ntfy app on each Phone subscribes | **Yes.** The Dashboard is untouched | Without an account, "the topic is essentially a password". ntfy.sh sees the message text | Free: 250 messages a day per visitor. Supporter $5/month, Pro $10/month | **S** on top of the sender |
| **Pushover** | The sender POSTs to `api.pushover.net/1/messages.json`; the Pushover app on each Phone | **Yes** | API token on the Pi. Optional end-to-end encryption (`encrypted=1`); otherwise Pushover sees the text | $4.99 one-time per platform after a 30-day trial; 10,000 messages a month free | **S** on top of the sender |
| **Telegram bot** | The sender calls `api.telegram.org/bot<token>/sendMessage`; Telegram on each Phone | **Yes** | Bot token on the Pi. Bot chats are cloud chats (client-server encryption). A bot can also take messages back, which is a door in | Free | **S** on top of the sender |
| **Web Push** | A sender on Lars encrypts and posts to each Phone's push service (Apple, Google, Mozilla); a service worker in the Dashboard shows it | **No.** HTTPS with a trusted certificate, `wss://`, a service worker, and a way to hand each Phone's subscription to the sender | Payload end-to-end encrypted to the browser (RFC 8291). VAPID private key on the Pi | Free | **L** |
| **SMS from a SIM in Lars** | The sender asks the mobile router (e.g. Teltonika's `sms_send`) or a USB modem on the Pi (`mmcli`) to text each Phone | **Yes** | Router credentials on the Pi. SMS is not encrypted | Per-SMS price of the SIM's plan | **S–M** on top of the sender, depending on the router |

All five need **the sender from 1.5**, which is **M** by itself, and every option except SMS needs **internet at Lars** (1.1). SMS needs only mobile coverage.

### 3.1 ntfy

- **Sending.** `curl -d "…" ntfy.sh/mytopic`: "Publishing messages can be done via HTTP PUT/POST". Priorities run 1–5, where 1–2 make no sound (section 1.7). "Because there is no sign-up, the topic is essentially a password, so pick something that's not easily guessable" ([ntfy: Sending messages](https://docs.ntfy.sh/publish/)).
- **Limits on ntfy.sh.** "On ntfy.sh, the daily message limit is 250", and "Each message can be up to 4,096 bytes long" (same page, Limitations).
- **Paid tiers:** Supporter $5/month (2,500 messages a day, 3 reserved topics), Pro $10/month, Business $20/month ([ntfy.sh pricing](https://ntfy.sh/#pricing)).
- **Delivery to the Phone:**
  - On Android, the Google Play build uses Firebase only for ntfy.sh. Other servers use "instant delivery", a foreground service with a persistent notification ([ntfy: Phone app](https://docs.ntfy.sh/subscribe/phone/)).
  - The app is on Google Play, F-Droid and the App Store (same page).
- **Self-hosting ntfy on the Pi** doesn't remove the need for remote access, because Phones away from Lars must reach it. iOS also needs `upstream-base-url` pointing at ntfy.sh, because it is "impossible to implement instant push notifications without a central server"; without it, delivery "can take hours" ([ntfy: Configuration](https://docs.ntfy.sh/config/)).

### 3.2 Pushover

- **Sending.** An HTTPS POST to `https://api.pushover.net/1/messages.json` with `token`, `user` and `message` ([Pushover API](https://pushover.net/api)).
- **Priorities** run from −2 to 2:
  - quiet hours turn priority 0 into −1;
  - priority 2 ("emergency") repeats every `retry` (at least 30 s) until someone acknowledges it, for at most `expire` (10,800 s).
- **Quota.** 10,000 messages a month per account, then HTTP 429 (same page).
- **Encryption.** Optional end-to-end encryption, with a key stored on the device (same page).
- **Price.** "$4.99 USD one-time purchase" per platform where messages are received, after a free 30-day trial ([Pushover pricing](https://pushover.net/pricing)).

### 3.3 Telegram bot

- **Sending.** "All queries to the Telegram Bot API must be served over HTTPS", at `https://api.telegram.org/bot<token>/METHOD_NAME`. `disable_notification` sends a message "with no sound" ([Telegram Bot API](https://core.telegram.org/bots/api)).
- **Receiving messages back.** A bot gets messages either by `getUpdates` long polling or by a webhook URL that Telegram calls (same page). Long polling is outbound-only. That makes a bot a possible way to *ask* Lars for state, or to send Commands, from anywhere. That is a feature and a risk.
- **Rate limits.** "Avoid sending more than one message per second" in one chat ([Bots FAQ](https://core.telegram.org/bots/faq)).
- **Encryption.** "Cloud Chats use client-server/server-client encryption". Messaging "is free and will stay free" ([Telegram FAQ](https://telegram.org/faq)). Each Phone needs a Telegram account, which is tied to a phone number (same page).

### 3.4 SMS from a SIM in Lars

- **Through a mobile router:**
  - **Teltonika** routers take `http://192.168.1.1/cgi-bin/sms_send?username=…&password=…&number=…&text=…`, and "The router must be connected to a GSM network when using the Send SMS feature" ([Teltonika RUT240 SMS Gateway](https://wiki.teltonika-networks.com/view/RUT240_SMS_Gateway)). The page names no firmware version, so field names may differ on current RutOS.
  - **GL.iNet** routers send SMS from the admin panel, at up to 160 characters, on models with the built-in 4G/5G module ([GL.iNet: SMS](https://docs.gl-inet.com/router/en/4/tutorials/sms/), [SMS forwarding](https://docs.gl-inet.com/router/en/4/tutorials/sms_forwarding/)). These pages document no HTTP API for the Pi to call.
- **Through a USB modem on the Pi.** ModemManager's `mmcli -m 0 --messaging-create-sms="text='…',number='…'"`, then `mmcli -s <n> --send` ([mmcli(1)](https://www.freedesktop.org/software/ModemManager/man/latest/mmcli.1.html)).
- **What it needs.** Only mobile coverage and SMS credit: no data plan, no internet, and no app on the Phone.

### 3.5 Web Push

- **How it works.** A push message "will be delivered to the web application even if that web application is not currently active", and "if the service worker is not currently running, the worker is started" ([W3C Push API](https://www.w3.org/TR/push-api/)). Subscribing requests a subscription from the push service (same spec), so the Phone needs internet when it subscribes.
- **iOS and Safari** ([Apple: Sending web push notifications in web apps and browsers](https://developer.apple.com/documentation/usernotifications/sending-web-push-notifications-in-web-apps-and-browsers)):
  - "Home Screen web apps in iOS 16.4 or later";
  - permission asked from a tap ("call the push subscription method immediately from the gesture's event handler");
  - a VAPID key pair; messages sent "according to the RFC8030 specification";
  - "You don't need to join the Apple Developer Program";
  - a sender behind a strict firewall must allow `https://*.push.apple.com`;
  - every push must show a notification (section 1.7).
- **Payloads are encrypted** so they "can be secured against inspection, modification, and forgery by a push service" ([RFC 8291](https://www.rfc-editor.org/rfc/rfc8291)).
- **A sender library** for Node.js, `web-push`, generates VAPID keys and encrypts and sends messages ([web-push-libs/web-push](https://github.com/web-push-libs/web-push)).
- **What must change**, beyond the sender in 1.5:
  - The Dashboard must be HTTPS with a certificate every Phone trusts, which makes the broker `wss://`. Both options and their costs are in [Opening the Dashboard app-like on a Phone over local Wi-Fi](https://github.com/jensdenbraber/ProjectLars/issues/82): a local CA installed on every Phone, or a public domain whose certificate needs internet to renew.
  - Alternatively, a public HTTPS address from 2.1 (Tailscale's `ts.net` certificate) or 2.3 (Cloudflare) would give one, but only where that address resolves.
  - A service worker.
  - A way for each Phone's subscription to reach the sender. [ADR 0001](https://github.com/jensdenbraber/ProjectLars/blob/b50bc1b5e066861cd2ff4806cc25287eadc02269/docs/adr/0001-static-spa-asks-nothing-of-its-server.md) gives the web server no logic, so it would go some other way.
  - On iOS, the Dashboard added to the Home Screen.
- **The broadest change of the options.** It is also the only one that needs no third-party app on the Phone.

---

## 4. Effort scale

Rough sizes for the map's value-vs-effort verdict. These are not estimates for a plan.

- **S:** setup and accounts only, with no Dashboard code. Hours to a day once Lars has internet.
- **M:** setup plus a configuration change on the Pi or in the Dashboard, or a small program. Days.
- **L:** changes across the Dashboard and the Pi (HTTPS, a service worker, a new deploy target, or a new data path). A week or more.

Hardware and running costs come on top of these sizes:

- a mobile router and SIM, if Lars has neither (1.1);
- a VPS for 2.2;
- a domain for 2.3.

---

## 5. Open gaps

- **Lars's internet:** whether Lars has a mobile router, its model, the SIM and its data plan, and whether Lars ever joins campsite Wi-Fi. This comes from [Survey the Pi and Panel in Lars](https://github.com/jensdenbraber/ProjectLars/issues/84), which is still open.
- **Who provides Lars's Wi-Fi** (a router, or the Pi as a hotspot). This decides whether Tailscale could run on the router, and whether the Pi could also join campsite Wi-Fi.
- **Whether the SIM gets a public IP.** Assumed not; unchecked.
- **The broker's version and auth on Lars.** The `allow_anonymous` reasoning in 1.4 is an inference.
- **Lars's MQTT traffic per month.** This decides whether a cloud broker's free quota or a SIM's data plan is enough. It could come from [Watch live MQTT traffic on Lars's broker](https://github.com/jensdenbraber/ProjectLars/issues/77).
- **One address at Lars and away.** With Tailscale on, MagicDNS resolves `raspberrypi4`. Whether a Phone's Tailscale app still reaches the Pi on Lars's Wi-Fi when Lars has no internet was not checked. Neither was the Android `.local` limitation over a VPN noted in [Opening the Dashboard app-like on a Phone over local Wi-Fi](https://github.com/jensdenbraber/ProjectLars/issues/82).
- **WebSockets through `tailscale serve`:** not documented, and one open bug reports drops (2.1).
- **Web Push from an origin certified by a local CA** (rather than a public CA): not verified on iOS or Chrome.
- **HiveMQ Cloud's free tier:** unclear on 2026-11-29 (2.5).
- **A heartbeat from Lars** (1.6): not researched.
- **Nothing was set up or tested.** All behaviour comes from vendor docs, specs and project pages.
