# Home Screen icon, name, colours and status bar on iOS and Android

Research for the Dashboard's Home Screen icon, its name, the favicon, the tab title, the theme and background colours, and how the full-screen iPhone web app looks around the status bar, Dynamic Island and home indicator. It assumes the setup in [Opening the Dashboard app-like on a Phone over local Wi-Fi](https://github.com/jensdenbraber/ProjectLars/blob/research/phone-app-like-local-wifi/research/phone-app-like-local-wifi.md): plain HTTP from the Pi, no service worker, iOS opens every Home Screen site as a web app, and Android Chrome makes a shortcut that opens in a normal tab. Checked 2026-12-04.

**Facts only.** Nothing here picks a design.

**Versions checked.** iOS 27.2.x with Safari 27.2, and Chrome 159 for Android (stable `159.0.8154.58`, Chromium commit [`dddaafb376ca`](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db), per [ChromiumDash](https://chromiumdash.appspot.com/fetch_releases?channel=Stable&platform=Android&num=1)). Chrome claims are read from the Chromium source at that commit. Launcher claims are read from AOSP Launcher3 (`main` as published, [Launcher3 `2663cf0a`](https://android.googlesource.com/platform/packages/apps/Launcher3/+/2663cf0a414bd603d6a833cb691cea76eb1897b7), [iconloaderlib `89da99e2`](https://android.googlesource.com/platform/frameworks/libs/systemui/+/89da99e2435efec403883849efac27a137ae56f3)). Pixel and Samsung launchers are closed source and may differ. Nothing here was tested on a device.

**About the iOS sources.** Apple's own web-app documentation is the 2016 archived Safari guide. Most iOS 26/27 behaviour around the status bar is only described in WebKit Bugzilla, mostly by developers reporting what they see. One WebKit engineer comment (bug 317153) is the only Apple-side statement found. Those reports are labelled as such below.

---

## In short

- **iOS status bar.** A WebKit engineer said in June 2026 that `black-translucent` "has been deprecated for multiple releases". Without it, "the status bar should automatically appear in the same color as the webpage". He also said Home Screen web apps "do not support drawing arbitrary content below the status bar". Developer reports on iOS 27 agree: with `black-translucent` the page still runs under the status bar, but a system blur covers roughly the top 77–97 pt. Without it, the bar is a solid band whose colour is sampled from the page. Whether `theme-color` still colours the bar is disputed: MDN says iOS 26+ uses it only in installed web apps, while developer reports on 26.2 and 27.0.1 say it had no effect.
- **iOS insets.** Apple publishes no per-device values. Measured portrait values (third party): top 59 pt (14 Pro to 16 Plus), 62 pt (16 Pro, all of the 17 line), 68 pt (iPhone Air), 47–50 pt on the notch models checked; bottom 34 pt wherever stated.
- **iOS icon.** `apple-touch-icon` wins. Manifest `icons` are used only when there is none, and only with `purpose` `any` or unset. The archived guide's iPhone example is 180×180 PNG. Since Safari 26, SVG and `data:` URL icons are supported "everyplace there are icons", including the Home Screen. The system rounds the corners. A developer report says transparent pixels show as black. No documented way exists to give a web app its own dark or tinted icon. iOS does not update the icon after it has been added.
- **iOS name.** `apple-mobile-web-app-title`, otherwise `<title>` (archived guide). iOS also reads the manifest `name`/`short_name`, but the precedence against the meta tag is not documented. How much text fits under the icon is not documented either.
- **iOS launch.** No splash screen is built from the manifest, because `background_color` is not supported on iOS. The only documented option is `apple-touch-startup-image`; the documented default is a screenshot of the last launch. Developers report a black screen on iOS 27 when no startup image matches, and a brief white flash on iOS 26 cold starts.
- **Android shortcut icon.** In order: a maskable manifest icon (≥ 83 px), then an `any` manifest icon, then the largest stored favicon or touch icon (≥ 48 px), then `<link rel=icon>` / `apple-touch-icon` candidates, then `/favicon.ico`. If nothing usable is found, or the image is smaller than half the launcher's icon size, Chrome generates a rounded square with a letter from the domain. A maskable icon becomes an Android adaptive icon. Any other icon is passed as a plain bitmap, which AOSP Launcher3 shrinks to 70 % on a white adaptive background unless it already fills the mask. Launcher3 adds a small Chrome badge to the pinned shortcut.
- **Android shortcut name.** Manifest `short_name`, then `name`, then `<meta name="application-name">`, then `<title>`. The dialog shows it in an editable text field.
- **Android tab.** `theme-color` (with `media` honoured) colours the toolbar. Chrome ignores it in dark theme, in Incognito, on tablets, and for colours with HSL lightness above 94 %. With Material You, only the default (unthemed) toolbar colour follows the wallpaper. The tab switcher shows a thumbnail, the title and the favicon. An HTTP page gets a "not secure" warning icon, with no text label on phones.
- **Favicons.** SVG favicons work in Chrome Android (caniuse; nothing in the Chromium source restricts it) and in Safari 26+ (WebKit). A `prefers-color-scheme` query inside an SVG favicon works in Chromium and Firefox on desktop (web.dev). On phones it is **unverified**. Chrome on phones fetches the largest `rel=icon` up to 192 px and shows it at 16 dp in the tab. Without an icon `<link>`, Chrome requests `/favicon.ico` and iOS looks for `/apple-touch-icon*.png`.

---

## 1. iOS Home Screen web app: status bar, safe areas, theme colour

| Question | Answer | Confidence |
|---|---|---|
| Is `apple-mobile-web-app-status-bar-style` still read? | Yes, it still changes layout on iOS 26/27. A WebKit engineer calls `black-translucent` deprecated. | Developer reports, plus the engineer's comment |
| `default` | The bar takes "the same color as the webpage" (engineer). Developer reports say it is sampled from the page background or a fixed element at the top. | Medium |
| `black` | The old doc says black background, content below. No current statement found. | Low |
| `black-translucent` | Content runs under the status bar. On iOS 27 a system blur covers about the top 77–97 pt and cannot be turned off (reports). | Reports only |
| `theme-color` / manifest `theme_color` on the status bar | **Sources disagree** (see below) | Device test needed |
| Read when? | At install. Developers say a later change needs the icon removed and added again. | Reports only |

Details:

- **The original definitions** (archived Apple docs). `default`: "the status bar appears normal". `black`: "black background". `black-translucent`: "black and translucent". With `default` or `black` "the web content is displayed below the status bar"; with `black-translucent` "the web content is displayed on the entire screen, partially obscured by the status bar". The tag "has no effect unless you first specify full-screen mode" ([Apple: Supported Meta Tags](https://developer.apple.com/library/archive/documentation/AppleApplications/Reference/SafariHTMLRef/Articles/MetaTags.html); [Apple: Configuring Web Applications](https://developer.apple.com/library/archive/documentation/AppleApplications/Reference/SafariWebContent/ConfiguringWebApplications/ConfiguringWebApplications.html), last updated 2016). Since iOS 26 every Home Screen site opens as a web app by default ([WebKit: Safari 26.0](https://webkit.org/blog/17333/webkit-features-in-safari-26-0/)).
- **The Apple-side statement (2026-06-16).** WebKit engineer Luming Yin, in [WebKit bug 317153](https://bugs.webkit.org/show_bug.cgi?id=317153):
  - "The status bar behavior has not changed between iOS 26 and iOS 27."
  - "The black-translucent status bar mode has been deprecated for multiple releases because it semantically can't work with dark mode and across different webpage styles."
  - "Please remove this key, and the status bar should automatically appear in the same color as the webpage."
  - "Home Screen web apps does not support drawing arbitrary content below the status bar."

  The bug was about a beta regression, reported fixed in iOS 27 beta 4.
- **iOS 27 developer reports with `black-translucent` + `viewport-fit=cover`.** A soft blur ("top scroll edge effect") covers the top of the page. Measured: about 77 pt on one iPhone; from the top to about 97 pt on an iPhone 18 Pro Max (inset 62 pt), so it reaches about 35 pt into a toolbar placed at `env(safe-area-inset-top)`. Its tint follows the page background, and it shows even when the root cannot scroll. Reported workarounds don't remove it: `theme-color`, a body background colour, an opaque fixed strip. With the `default` style the same page stays sharp ([bug 324438](https://bugs.webkit.org/show_bug.cgi?id=324438), [bug 329103](https://bugs.webkit.org/show_bug.cgi?id=329103), [bug 332418](https://bugs.webkit.org/show_bug.cgi?id=332418)). None of these bugs has an Apple reply yet.
- **How the bar's colour is picked (`default` style), per developer reports.** On iOS 27.0.1 the bar is a solid band. Its colour follows an element of about 12 px or more at the top of the page, tracked live. A 1 px fixed element works only sometimes ([bug 325807](https://bugs.webkit.org/show_bug.cgi?id=325807); its reporter later corrected parts of the report, quoted there). On iOS 26.2, a fixed top element with its own background sets the bar to that colour ([bug 305546](https://bugs.webkit.org/show_bug.cgi?id=305546)). For Safari (not the web app), WebKit engineer Wenson Hsieh explains that the top tint comes from a "viewport-constrained (fixed or sticky) element near one of the edges"; otherwise the page background is used ([bug 301756](https://bugs.webkit.org/show_bug.cgi?id=301756)). That this mechanism also drives the web app's status bar is an inference from the reports.
- **Does the bar follow light/dark mode?** Not documented. The engineer's comment ties the bar's colour to the page, not to the system setting. So a page that switches its own background with `prefers-color-scheme` would presumably get a matching bar (inference, **device test**). Which text colour (light or dark) the system picks for the clock and battery was not found in any source.
- **`theme-color` and the status bar: sources disagree.**
  - MDN browser-compat-data 8.1.12 (2026-12-03): "From Safari on iOS 26, the theme color is only used for installed web apps" ([MDN: theme-color](https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Elements/meta/name/theme-color#browser_compatibility)). No source is linked for the note.
  - Developer reports: on iOS 26.2 setting `theme-color` "has no effect" in Home Screen apps ([bug 305546](https://bugs.webkit.org/show_bug.cgi?id=305546)); on iOS 27.0.1 it "wasn't used at all" ([bug 325807](https://bugs.webkit.org/show_bug.cgi?id=325807)).
  - In Safari 26 itself, developers report the tag is ignored in favour of the page background ([Apple Developer Forums 801239](https://developer.apple.com/forums/thread/801239), community answer). Neither the Safari 26.x/27.x release notes nor the WebKit feature posts mention the change.
  - Manifest `theme_color` is listed as supported on iOS since 15, with no detail on where it is used (MDN data).
- **`black-translucent` text colour.** The archived doc only says "black and translucent". That the status text stays white is consistent with the engineer's "can't work with dark mode", but no source states it. **Device test.**
- **The setting is fixed at install.** Developers report that changing the status-bar meta after install has no effect until the icon is removed and added again ([bug 260508](https://bugs.webkit.org/show_bug.cgi?id=260508), [bug 316008](https://bugs.webkit.org/show_bug.cgi?id=316008)). Bug 316008 (Safari 26) also reports that without `black-translucent` the body is not drawn behind the status bar and `100vh`/`100lvh` are wrong. During the iOS 27 betas the layout depended on which beta the icon was added under ([bug 317153](https://bugs.webkit.org/show_bug.cgi?id=317153) comments, [bug 313800](https://bugs.webkit.org/show_bug.cgi?id=313800)).
- **`viewport-fit=cover` and `env()`.** `viewport-fit=cover` disables the automatic insetting so the page lays out to the full screen, and `env(safe-area-inset-top/right/bottom/left)` give the insets ([WebKit: Designing Websites for iPhone X](https://webkit.org/blog/7929/designing-websites-for-iphone-x/)). Without `cover`, "the inset area is filled with the page's background-color (as specified on the `<body>` or `<html>` elements)" (same post, written about Safari). For the web app's status bar the engineer's "same color as the webpage" applies. In iOS 26.1 even `viewport-fit=cover` web apps got "a solid color" in the top inset; Apple said that was a Safari (not WebKit) issue tracked internally ([bug 300445](https://bugs.webkit.org/show_bug.cgi?id=300445)).

### Portrait safe-area insets (points)

Apple publishes no per-device inset values. Its guidance is to read them at runtime ([HIG: Layout](https://developer.apple.com/design/human-interface-guidelines/layout)). The figures below are third-party measurements of native apps. In a web app, `env()` returns these only with `viewport-fit=cover`, and only when the web view actually extends under the status bar.

| iPhone | Top | Bottom (home indicator) | Source |
|---|---|---|---|
| 12, 14, 14 Plus (notch) | 47 | 34 (14 line; not stated for 12) | [useyourloaf: iPhone 12](https://useyourloaf.com/blog/iphone-12-screen-sizes/), [iPhone 14](https://useyourloaf.com/blog/iphone-14-screen-sizes/) |
| 12 mini (notch) | 50 | not stated | [useyourloaf: iPhone 12](https://useyourloaf.com/blog/iphone-12-screen-sizes/) (measured in the simulator) |
| 14 Pro / Pro Max, 15 line, 16, 16 Plus (Dynamic Island) | 59 | 34 | [useyourloaf: iPhone 14](https://useyourloaf.com/blog/iphone-14-screen-sizes/), [iPhone 15](https://useyourloaf.com/blog/iphone-15-screen-sizes/), [iPhone 16](https://useyourloaf.com/blog/iphone-16-screen-sizes/) |
| 16 Pro / Pro Max, 17, 17 Pro / Pro Max (Dynamic Island) | 62 | 34 | [useyourloaf: iPhone 16](https://useyourloaf.com/blog/iphone-16-screen-sizes/), [iPhone 17](https://useyourloaf.com/blog/iphone-17-screen-sizes/) |
| iPhone Air (Dynamic Island) | 68 | 34 | [useyourloaf: iPhone 17](https://useyourloaf.com/blog/iphone-17-screen-sizes/) |

- **Web-app measurements in WebKit bugs agree.** On an 874 pt-tall iPhone, `env(safe-area-inset-top)` was 62px and `env(safe-area-inset-bottom)` 34px ([bug 313800](https://bugs.webkit.org/show_bug.cgi?id=313800)). On an iPhone 18 Pro Max the top was 62 pt ([bug 324438](https://bugs.webkit.org/show_bug.cgi?id=324438)).
- **Values seen in broken states.** The same bugs report both 0 and a doubled inset after some installs.
- **Foldables.** A report on the inner display of an "iPhone Duo" says the status bar takes an 82 pt strip in portrait ([bug 332892](https://bugs.webkit.org/show_bug.cgi?id=332892)).

---

## 2. iOS icon and name

| | Answer | Source |
|---|---|---|
| Icon priority | `apple-touch-icon` link → manifest `icons` (`purpose` `any` or unset) → root `/apple-touch-icon*.png` probe (when no link) | [WebKit: Safari 15.4](https://webkit.org/blog/12445/new-webkit-features-in-safari-15-4/), [Apple guide](https://developer.apple.com/library/archive/documentation/AppleApplications/Reference/SafariWebContent/ConfiguringWebApplications/ConfiguringWebApplications.html) |
| Fallback with no icon at all | Undocumented (historically a page screenshot) | Device test |
| Size | iPhone example 180×180; the closest size wins | Apple guide |
| Formats | PNG documented; SVG and `data:` URLs since Safari 26 | [WebKit: Safari 26.0](https://webkit.org/blog/17333/webkit-features-in-safari-26-0/) |
| Corners | The system masks to rounded corners (stated for app icons) | [HIG: App icons](https://developer.apple.com/design/human-interface-guidelines/app-icons) |
| Transparency | Reported as black | [bug 255596](https://bugs.webkit.org/show_bug.cgi?id=255596) (developer report) |
| Dark / tinted variant | No documented way for a web app to supply one | Forums, no Apple answer |
| Name | `apple-mobile-web-app-title` → `<title>`; manifest `name`/`short_name` also read, precedence undocumented | Apple guide, MDN |
| Truncation | Not documented | Device test |

- **Priority between touch icon and manifest.** Safari 15.4: "Safari and iOS use manifest-declared icons when there is no apple-touch-icon defined in the HTML head, and when the manifest file code for declaring the icons either omits the 'purpose' key or includes 'purpose': 'any'. Defining icons by using apple-touch-icon takes precedence over manifest-declared icons" ([WebKit: Safari 15.4](https://webkit.org/blog/12445/new-webkit-features-in-safari-15-4/)). MDN data agrees ([MDN manifest `icons`](https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Manifest/Reference/icons#browser_compatibility)). Safari 26 adds: "If you define your icons in the manifest, they're used" ([WebKit: Safari 26.0](https://webkit.org/blog/17333/webkit-features-in-safari-26-0/)). `maskable` manifest icons are not used on iOS (same MDN note).
- **Size rules.** The guide's example uses `sizes="180x180"` for iPhone retina. "The icon that is the most appropriate size for the device is used. … If there is no icon that matches the recommended size for the device, the smallest icon larger than the recommended size is used. If there are no icons larger than the recommended size, the largest icon is used." Without a `<link>`, iOS searches the site root for `apple-touch-icon-<size>.png`, then `apple-touch-icon.png`. "Safari on iOS 7 doesn't add effects to icons" ([Apple: Configuring Web Applications](https://developer.apple.com/library/archive/documentation/AppleApplications/Reference/SafariWebContent/ConfiguringWebApplications/ConfiguringWebApplications.html)). The current HIG lists only a 1024×1024 master size for native iOS apps ([HIG: App icons](https://developer.apple.com/design/human-interface-guidelines/app-icons)).
- **SVG.** "Safari 26.0 now supports the SVG file format for icons everyplace there are icons in the interface, including favicons. … For web apps, this same icon represents the website on the user's Home Screen." "Data URL images are also now supported for icons" ([WebKit: Safari 26.0](https://webkit.org/blog/17333/webkit-features-in-safari-26-0/); release notes 113567909, 143967312 in [Safari 26 release notes](https://developer.apple.com/documentation/safari-release-notes/safari-26-release-notes)). Which source wins when an SVG favicon and a PNG `apple-touch-icon` are both present is not stated; the touch-icon precedence above suggests the PNG (inference).
- **Masking and transparency.**
  - For native app icons, "the system applies masking to produce rounded corners", and squares should be supplied unmasked ([HIG: App icons](https://developer.apple.com/design/human-interface-guidelines/app-icons)). That web clips get the same mask is an inference, consistent with the guide's "doesn't add effects" note.
  - A transparent manifest PNG gave a black border on iOS 16.4, where earlier versions reportedly used white in light mode and black in dark mode. An opaque `apple-touch-icon` was the reported fix ([bug 255596](https://bugs.webkit.org/show_bug.cgi?id=255596), developer report).
- **Dark, clear and tinted Home Screen appearances (iOS 18+, 26).**
  - For native apps, "the system automatically generates variants you don't provide". A bitmap icon is segmented into foreground and background to make dark and tinted versions ([HIG: App icons](https://developer.apple.com/design/human-interface-guidelines/app-icons)).
  - Nothing documents this for web apps. Developers see inconsistent automatic treatment: the tinted look applied on the Home Screen, and the dark look only in notifications and Settings, on iOS 18.0 ([Apple Developer Forums 761615](https://developer.apple.com/forums/thread/761615)). Others call clear and tinted icons barely legible on iOS 26 ([forums 787919](https://developer.apple.com/forums/thread/787919)). Neither thread has an Apple reply.
  - The only reported way to get a dark icon is a script that swaps the `apple-touch-icon` link based on `prefers-color-scheme` before the user adds the site. That freezes whichever variant was active at that moment (forum 761615).
  - **Device test.**
- **No icon updates.** Developers report that a Home Screen web app never picks up changed icons; it has to be removed and added again ([bug 325369](https://bugs.webkit.org/show_bug.cgi?id=325369), iOS 27.2).
- **Name.**
  - "By default, the `<title>` tag is used. To set a different title, add … `<meta name="apple-mobile-web-app-title" content="AppTitle">`" ([Apple guide](https://developer.apple.com/library/archive/documentation/AppleApplications/Reference/SafariWebContent/ConfiguringWebApplications/ConfiguringWebApplications.html)).
  - Manifest `name` and `short_name` are listed as supported since iOS 11.3 ([MDN `name`](https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Manifest/Reference/name#browser_compatibility), [`short_name`](https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Manifest/Reference/short_name#browser_compatibility)). Which wins against the meta tag or `<title>` was not found in any primary source, and the WebKit source has no reference to the meta tag (Safari's own code is closed). **Device test.**
  - Apple's current steps are Share → Add to Home Screen → "Open as Web App" → Add. The guide says nothing about editing the name ([Apple: Turn a website into an app](https://support.apple.com/guide/iphone/open-as-web-app-iphea86e5236/ios)).
  - How many characters show before the label is cut off is not documented. It depends on glyph widths. **Device test.**

---

## 3. iOS launch screen

- **Documented.** "By default, a screenshot of the web application the last time it was launched is used. To set another startup image, add `<link rel="apple-touch-startup-image" href="/launch.png">`" ([Apple guide](https://developer.apple.com/library/archive/documentation/AppleApplications/Reference/SafariWebContent/ConfiguringWebApplications/ConfiguringWebApplications.html), 2016).
- **No manifest splash screen.** Manifest `background_color` is not supported on iOS ([MDN `background_color`](https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Manifest/Reference/background_color#browser_compatibility)). No Apple source describes a splash screen built from the icon and a colour.
- **What developers report today:**
  - iOS 27.0.1: a startup image whose media query tests `device-height` never matches, and "the web app launches on a black screen" ([bug 326500](https://bugs.webkit.org/show_bug.cgi?id=326500)).
  - iOS 26 and 17: on a cold start, a dark "native splash" is followed by a brief full-screen white flash before the page paints, even with dark `background_color` and inline dark backgrounds ([bug 311569](https://bugs.webkit.org/show_bug.cgi?id=311569)).
  - Startup images ignore a `prefers-color-scheme` media query ([bug 259328](https://bugs.webkit.org/show_bug.cgi?id=259328)).
- **Unverified.** What a plain web app with no startup image shows on iOS 26/27 (screenshot, black or white) needs a **device test**.

---

## 4. Android Chrome: Home Screen shortcut for an HTTP page

The page is not installable (`NOT_FROM_SECURE_ORIGIN`), so Chrome makes a **shortcut** ([fetcher L174–178](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/android/add_to_homescreen_data_fetcher.cc#174); the any-page "DIY" flag is off on phones, [features.cc L29–35](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/features.cc#29)).

### Icon

| Step | What Chrome tries | Minimum | Source |
|---|---|---|---|
| 1 | Manifest icon with `purpose: maskable` (preferred) | 83 px | [installable_icon_fetcher.cc L59, L228–242](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/installable/installable_icon_fetcher.cc#228) |
| 2 | Manifest icon with `purpose: any` | 48 dp × (density − 1), e.g. 96 px at 3× | [WebappsIconUtils.java L162–168](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/android/java/src/org/chromium/components/webapps/WebappsIconUtils.java#162) |
| 3 | Largest icon in Chrome's favicon database for the page (favicons, touch icons, manifest icons it already fetched) | 48 px | [L285–307](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/installable/installable_icon_fetcher.cc#285), [features.h L23](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/features.h#23) |
| 4 | The page's `<link rel=icon>` and `apple-touch-icon` candidates: declared size ≥ ideal, then ≥ 48 px, then unsized; SVG always counts as big enough | 48 px | [L170–201, L335–377](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/installable/installable_icon_fetcher.cc#335) |
| 5 | `<origin>/favicon.ico` | 48 px | [L405–435](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/installable/installable_icon_fetcher.cc#405); flag on by default ([features.cc L40](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/features.cc#40)) |
| 6 | Generated letter tile | n/a | below |

- **What Chrome asks for.** The primary-icon fetch sets `prefer_maskable_icon = true` and `fetch_favicon = true` ([fetcher L66–80](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/android/add_to_homescreen_data_fetcher.cc#66)). The ideal sizes are 48 dp for an `any` icon and 83 dp for a maskable one, so 144 px and 249 px at 3× ([webapps dimens.xml L12, L22](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/android/java/res/values/dimens.xml#12)).
- **Blink reports `apple-touch-icon` to Chrome as a candidate.** `apple-touch-icon` and `apple-touch-icon-precomposed` are parsed as touch-icon types ([link_rel_attribute.cc L68–71](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/third_party/blink/renderer/core/html/link_rel_attribute.cc#68)). The main frame reports favicons and touch icons together ([local_frame.cc L3583–3588](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/third_party/blink/renderer/core/frame/local_frame.cc#3583)). The last `rel=icon` in the document comes first, then the touch icons. A `media` attribute on an icon link is honoured. `/favicon.ico` is added only when the page has no `rel=icon` ([document.cc L8322–8372](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/third_party/blink/renderer/core/dom/document.cc#8322)).
- **Too small or nothing found: a letter tile.**
  - If the chosen bitmap is smaller than half the launcher's large-icon size, or there is none, Chrome draws a generated icon instead ([webapps_icon_utils.cc L118–157](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/android/webapps_icon_utils.cc#118); [WebappsIconUtils.java L228–234](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/android/java/src/org/chromium/components/webapps/WebappsIconUtils.java#228)).
  - The generated icon is "a rounded rectangle with a letter in the middle taken from the website's domain name", with a drop shadow ([L246–285](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/android/java/src/org/chromium/components/webapps/WebappsIconUtils.java#246)).
  - Its colour is the mean colour of the too-small icon, or grey `#919191` when there was none.
- **Maskable or not.** The shortcut is pinned through `ShortcutManager.requestPinShortcut`. A maskable icon becomes `Icon.createWithAdaptiveBitmap`, anything else `Icon.createWithBitmap` ([WebappsUtils.java L140–162](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/android/java/src/org/chromium/components/webapps/WebappsUtils.java#140); called from [ShortcutHelper.java L168–180](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/chrome/android/java/src/org/chromium/chrome/browser/ShortcutHelper.java#168) via [shortcut_helper.cc L69–80](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/chrome/browser/android/shortcut_helper.cc#69)).
  - The dialog preview pads a maskable icon so its 80 % safe zone maps onto Android's 66/108 zone ([AddToHomescreenMediator.java L57–66](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/android/java/src/org/chromium/components/webapps/AddToHomescreenMediator.java#57); [WebappsIconUtils.java L48–70](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/android/java/src/org/chromium/components/webapps/WebappsIconUtils.java#48)).
  - Whether the bitmap handed to the launcher gets the same padding was **not traced**. The shortcut path passes `params.primary_icon` unchanged ([webapps_client_android.cc L192–198](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/chrome/browser/webapps/webapps_client_android.cc#192)). **Device test** for cropping.
- **What the launcher does with a non-maskable icon (AOSP Launcher3).**
  - A non-adaptive icon is wrapped in an adaptive icon with a **white** background (`DEFAULT_WRAPPER_BACKGROUND = Color.WHITE`).
  - The icon is scaled to `LEGACY_ICON_SCALE` (0.7 × an inset factor), unless its shape already matches the mask, in which case it fills it ([BaseIconFactory.java L53–54, L351–369](https://android.googlesource.com/platform/frameworks/libs/systemui/+/89da99e2435efec403883849efac27a137ae56f3/iconloaderlib/src/com/android/launcher3/icons/BaseIconFactory.java#351)).
  - So a square, transparent-cornered or round non-maskable icon will typically sit smaller on a white shape (inference from the code).
- **Chrome badge.** Launcher3 adds a badge to every pinned shortcut icon. It uses the icon of the app that created the shortcut, here Chrome: `info.bitmap = bitmapInfo.withBadgeInfo(getShortcutInfoBadge(...))` ([IconCache.java L263–300](https://android.googlesource.com/platform/packages/apps/Launcher3/+/2663cf0a414bd603d6a833cb691cea76eb1897b7/src/com/android/launcher3/icons/IconCache.java#263)). Chrome itself draws no badge. Pixel Launcher and One UI were not checked.

### Name

- **Precedence.** The dialog starts from the tab title (`web_contents->GetTitle()`, [fetcher L226](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/android/add_to_homescreen_data_fetcher.cc#226)). That is replaced by:
  1. the document `<title>`;
  2. then `<meta name="application-name">`;
  3. then manifest `short_name`, falling back to `name` ([shortcut_info.cc L118–159](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/android/shortcut_info.cc#118); [web_page_metadata_extraction.cc L70, L98–99](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/renderer/web_page_metadata_extraction.cc#70)).

  So the order is: manifest `short_name` > `name` > `application-name` > `<title>`.
- **The user can edit it.** For a SHORTCUT the dialog shows an editable text field pre-filled with that title ([AddToHomescreenDialogView.java L203–207, L245–247](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/android/java/src/org/chromium/components/webapps/AddToHomescreenDialogView.java#245)). Chrome stores what the user typed ([add_to_homescreen_mediator.cc L100–110](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/android/add_to_homescreen_mediator.cc#100)).
- **Label.** The same text becomes the shortcut's short and long label ([WebappsUtils.java L153–157](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/webapps/browser/android/java/src/org/chromium/components/webapps/WebappsUtils.java#153)). Truncation is up to the launcher.

---

## 5. Android Chrome tab: toolbar colour, tab switcher, "not secure"

| | Answer |
|---|---|
| `theme-color` colours the toolbar | Yes, in a normal tab, for an HTTP page too |
| `media="(prefers-color-scheme: dark)"` | Honoured by Blink (first matching tag wins); see the dark-mode row |
| Chrome in dark theme | Page theme colour **ignored** in a normal tab |
| Incognito | Ignored |
| Very light colour (HSL lightness > 0.94) | Ignored in a normal tab |
| Tablets | Ignored |
| Material You / dynamic colour | Only changes the default colour, used when no page colour applies |
| Tab switcher | Thumbnail, title, favicon |
| HTTP page | "Not secure" warning icon; no text on phones |

- **How Blink picks the colour.** `Document::ThemeColor()` returns "the color of the first meta[name=theme-color] element in tree order that matches and is valid", skipping elements whose `media` doesn't match ([document.cc L8399–8410](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/third_party/blink/renderer/core/dom/document.cc#8399)). A change to `content` or `media` is picked up live ([html_meta_element.cc L579–595](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/third_party/blink/renderer/core/html/html_meta_element.cc#579)).
- **When Chrome applies it.** The toolbar uses the tab's theme colour only if theming is allowed and the colour is valid ([TopUiThemeColorProvider.java L149–210](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/chrome/browser/ui/android/theme/java/src/org/chromium/chrome/browser/theme/TopUiThemeColorProvider.java#149)). Theming is refused when any of these hold:
  - Chrome is in night mode;
  - the device is a tablet;
  - the tab shows a native page;
  - the tab is Incognito;
  - the page's security level is `DANGEROUS` ([TabImpl.java L924–932](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/chrome/android/java/src/org/chromium/chrome/browser/tab/TabImpl.java#924)).

  HTTP is `WARNING`, not `DANGEROUS`, so it is themed.
- **Normal tabs vs installed apps.** The normal browser passes `false` for "allow in night mode", "allow bright colours" and "allow on tablets" ([RootUiCoordinator.java L694–701, L2572–2587](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/chrome/android/java/src/org/chromium/chrome/browser/ui/RootUiCoordinator.java#2572)). Only installed web apps get `true` ([BaseCustomTabRootUiCoordinator.java L635–646](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/chrome/android/java/src/org/chromium/chrome/browser/customtabs/BaseCustomTabRootUiCoordinator.java#635)). "Too bright" means HSL lightness > 0.94 ([ColorUtils.java L28, L211–213](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/ui/android/java/src/org/chromium/ui/util/ColorUtils.java#211)). Toolbar icons switch between light and dark by the colour's luminance (TopUiThemeColorProvider L212–222).
- **Sources disagree on dark mode.** MDN lists full support from Chrome Android 92 ([MDN: theme-color](https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Elements/meta/name/theme-color#browser_compatibility)). The commit it cites only lets "WebAPKs and TWAs set the theme colour in night mode" ([Chromium eacbb32](https://chromium.googlesource.com/chromium/src/+/eacbb32d64cb2c3e23e7a27c00ed969c942a84da)). The Chrome 159 source still refuses it for normal tabs. So a `prefers-color-scheme: dark` variant is selected by Blink, but a normal tab would not show it while Chrome is dark (inference; **device test**).
- **Default colour and Material You.** With no usable page colour, the toolbar is Material `colorSurface`, or the fixed Incognito colour ([ChromeColors.java L30–34](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/browser_ui/styles/android/java/src/org/chromium/components/browser_ui/styles/ChromeColors.java#30)). That surface colour follows dynamic colour when it's on (inference). No code was found that drops the page colour because of dynamic colour.
- **Tab switcher.** Each tab card has a title, a favicon and a thumbnail ([TabProperties.java L159–181](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/chrome/android/features/tab_ui/java/src/org/chromium/chrome/browser/tasks/tab_management/TabProperties.java#159)).
  - The tab favicon is scaled to 16 dp ([tab_favicon.cc L191](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/chrome/browser/android/tab_favicon.cc#191); [TabFavicon.java L136–137](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/chrome/android/java/src/org/chromium/chrome/browser/tab/TabFavicon.java#136)).
  - On phones Chrome runs two favicon handlers: "largest `rel=icon`" and "largest touch icon / precomposed / manifest icon", both aiming at 192 px ([favicon_driver_impl.cc L23–45](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/favicon/core/favicon_driver_impl.cc#23); [favicon_handler.cc L29, L181–191](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/favicon/core/favicon_handler.cc#181)).
  - SVG is decoded by the same image downloader with no platform check ([image_downloader_impl.cc L43–44](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/third_party/blink/renderer/modules/image_downloader/image_downloader_impl.cc#43)).
- **"Not secure."**
  - A non-HTTPS page that isn't potentially trustworthy gets security level `WARNING` ([security_state.cc L111–137](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/security_state/core/security_state.cc#111)). A `.local` name or LAN IP is not potentially trustworthy (earlier research).
  - On Android `WARNING` shows the drawable `omnibox_not_secure_warning` ([SecurityStatusIcon.java L41–44](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/components/omnibox/browser/android/java/src/org/chromium/components/omnibox/SecurityStatusIcon.java#41)).
  - The Android omnibox's text label is used only for "Offline" and paint previews, so there is no "Not secure" text ([StatusMediator.java L503–524, L559–562](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/chrome/browser/ui/android/omnibox/java/src/org/chromium/chrome/browser/omnibox/status/StatusMediator.java#503)).
  - On phones, page info has moved to the app menu (flag on by default, [chrome_feature_list.cc L755](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/chrome/browser/flags/android/chrome_feature_list.cc#755); [BrowserUiUtils.java L165–168](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/chrome/browser/util/android/java/src/org/chromium/chrome/browser/util/BrowserUiUtils.java#165)). There, a secure page shows no icon, while a non-secure page still shows the warning icon, without a click action ([StatusMediator.java L689–711](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/chrome/browser/ui/android/omnibox/java/src/org/chromium/chrome/browser/omnibox/status/StatusMediator.java#689)).
  - The exact look (shape, colour) was not checked on a device.

---

## 6. Favicons generally

| | Chrome Android | iOS Safari |
|---|---|---|
| SVG favicon | Yes: caniuse "y" for Chrome Android 158, served as `image/svg+xml`; no Android exclusion in the source | Yes, Safari 26+ |
| `prefers-color-scheme` inside the SVG | Unverified on Android | Unverified |
| Automatic fallback | `/favicon.ico` when no `rel=icon` link | `/apple-touch-icon*.png` probe when no touch-icon link |
| Sizes actually requested | Largest `rel=icon` up to 192 px (tab shows 16 dp); A2HS needs ≥ 48 px | Touch icon closest to the device size (180 px example) |

- **SVG.**
  - caniuse lists Chrome for Android 158 and Chrome 156–161 as supporting SVG favicons, with notes "Requires the served mime-type to be `image/svg+xml`" and "Chromium browsers serve the SVG in secure static mode". It lists iOS Safari 26.4–27.2 as supporting them ([caniuse data: link-icon-svg](https://github.com/Fyrd/caniuse/blob/main/features-json/link-icon-svg.json)).
  - MDN's compat data has no SVG sub-entry. Its `html.elements.link.rel.icon` entry for iOS Safari still says "Does not use favicons at all" ([BCD `link.json`](https://github.com/mdn/browser-compat-data/blob/main/html/elements/link.json), 8.1.12), which is older than Safari 26's "including favicons" ([WebKit: Safari 26.0](https://webkit.org/blog/17333/webkit-features-in-safari-26-0/)).
- **Dark-mode SVG favicon.**
  - web.dev's adaptive-favicon article uses a `@media (prefers-color-scheme: dark)` block inside the SVG and says such favicons "allowing inline media queries are supported in Firefox and Chromium based browsers". Its demos are desktop tabs ([web.dev: Building an adaptive favicon](https://web.dev/articles/building/an-adaptive-favicon)).
  - On Chrome Android the favicon is rasterised once by the image downloader and cached. Whether the dark query matches there, or updates live, is **unverified**.
  - Safari 26.4 fixed "SVGImage did not respect system dark mode changes (140661763)" ([Safari 26.4 release notes](https://developer.apple.com/documentation/safari-release-notes/safari-26_4-release-notes)). Whether that reaches favicons and Home Screen icons is **unverified**.
- **What each consumer looks for.**
  - Blink adds `/favicon.ico` only when the page links no `rel=icon` ([document.cc L8365–8373](https://chromium.googlesource.com/chromium/src/+/dddaafb376caed960222ec039fe068737c3bb2db/third_party/blink/renderer/core/dom/document.cc#8365)). Chrome's Add-to-Home-screen also probes `/favicon.ico` as a last resort (section 4).
  - iOS probes `apple-touch-icon-<size>.png` and `apple-touch-icon.png` at the root when no link is given (section 2).
  - web.dev's article pairs `<link rel="icon" href="/favicon.ico" sizes="any">` with `<link rel="icon" href="/favicon.svg" type="image/svg+xml">`.
  - No primary source states that 16 px and 32 px PNGs are still needed by these two browsers.

---

## 7. Open points and what would settle them

1. **iOS status bar colour with the `default` style** (sampled from the page? follows `prefers-color-scheme`? which text colour?). Test: on iOS 27.2, add a page with and without `theme-color`, with light and dark backgrounds, with and without a top fixed header, then switch system dark mode.
2. **`theme-color` in an iOS Home Screen web app.** MDN says it's used; developer reports say it isn't. Same test as point 1.
3. **`black-translucent` on iOS 27.** The blur band and the status text colour come from developer reports only, and the WebKit engineer calls the value deprecated. Same test, with `viewport-fit=cover`, measuring `env(safe-area-inset-*)`.
4. **iOS name precedence** between `apple-mobile-web-app-title`, manifest `short_name`/`name` and `<title>`, and how many characters show under the icon. Test with deliberately different values in each.
5. **iOS icon fallback** with no touch icon and no manifest icon, and SVG `rel=icon` vs PNG `apple-touch-icon` precedence. Test by adding variants.
6. **iOS dark, clear and tinted Home Screen modes** applied to the icon. Test by switching appearance in the Home Screen edit menu.
7. **iOS launch screen** with no startup image (screenshot, black or white?). Test with a cold start after force-quit.
8. **Android maskable shortcut cropping.** It wasn't traced whether the launcher gets the padded or the raw bitmap. Also, the white-plate treatment of non-maskable icons was read from AOSP Launcher3 only. Test on a Pixel and a Samsung.
9. **Android SVG favicon with an internal dark-mode query.** Test in Chrome in light and dark theme, in the tab strip and in the Add-to-Home-screen dialog.
10. **Chrome Android in dark theme with a `prefers-color-scheme: dark` `theme-color`.** The source says the toolbar ignores it. Confirm on a device.
