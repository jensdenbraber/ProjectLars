# Effort for a 3D camper view on the redesigned Dashboard

Research for [Effort for a 3D camper view on the redesigned Dashboard](https://github.com/jensdenbraber/ProjectLars/issues/117), on the map [Gap inventory for Lars](https://github.com/jensdenbraber/ProjectLars/issues/109). It maps options and rough effort for [Verdicts: next, later or never](https://github.com/jensdenbraber/ProjectLars/issues/116). It designs no screen, doesn't reopen the [Dashboard UX redesign spec](https://github.com/jensdenbraber/ProjectLars/issues/68), and picks no winner.

**Checked:** 2026-11-29. Versions, dates and line numbers are as of that day. Source links point at fixed tags or commits where the source has them.

**Method:**

- Read the old 3D view on branch `37-3d-model-version-branch` at [`76af8e5`](https://github.com/jensdenbraber/ProjectLars/tree/76af8e56f8163302edb5396c0b90d14bed48c793) with `git show` and `git ls-tree`, plus the history of `dev` and `gh-pages`. The branch was never checked out.
- **Parsed every `.glb` file in the history** with a small Node script that reads the glTF header and JSON chunk, and with glTF-Transform 4.5.1 (`inspect`, `optimize`).
- **Built six throwaway Vite 8.4.0 + React 19.3.1 apps** to measure what each 3D library adds to the bundle. Each loads one `.glb` and nothing else.
- Read the npm registry, the libraries' own source at their release tags, and the official docs of React Three Fiber, three.js, `<model-viewer>`, Mesa, Raspberry Pi and Chromium.
- **Nothing was run on the Pi or the Panel in Lars**, and no Pi was at hand. Anything not confirmed is marked _inference_ or _not verified_ and collected under [Open gaps](#open-gaps).

**Effort scale** used below (judgement, for one person who knows React, in spare time, as in the earlier research): **S** = an evening to a day. **M** = a weekend to a few days. **L** = a week or more.

## The question

What would a 3D camper view on the redesigned Dashboard take, and at what effort? [What each candidate feature is worth](https://github.com/jensdenbraber/ProjectLars/issues/110) rated it **medium**: no usage moment needs it, but it's fun and showing Lars off counts. The UX map's flat, glanceable UI stands.

- What the old 3D view on `37-3d-model-version-branch` shows, which libraries it uses, where its camper model comes from and under what licence, and how much could carry over.
- Which 3D libraries fit the redesigned Dashboard (Vite 8, React 19, TypeScript 7, from [Toolchain and repo layout for the fresh Dashboard](https://github.com/jensdenbraber/ProjectLars/issues/85)), and their size cost.
- WebGL on the Panel (Chromium kiosk under labwc on a Pi 4 at 1024×600, from [Serving the app and running a kiosk on a Raspberry Pi](https://github.com/jensdenbraber/ProjectLars/issues/83)): frame rate, memory and heat, and how a Phone copes.
- If the old model doesn't carry over: the options for a camper model, and the work to show Lars's Appliance and Reading states on it.

## Answer in brief

- **The old view is a backdrop, not a state display.** It draws one stock camper model with a single light, and tapping a box moves the camera to a fixed spot. Every Reading and Appliance state sits in HTML boxes on top. The model itself shows nothing about Lars.
- **Its code doesn't carry over.** It's about 60 lines of React Three Fiber 7 on React 17 and Create React App. It renders 60 times a second forever and sets React state on every frame. Rewriting it for React 19 costs less than porting it.
- **Its model is not Lars, and its licence is unknown.**
  - It's a 10.7 m long, 4.2 m tall American motorhome ("RV Trailer Truck doors closed", with a Chevrolet Silverado dashboard texture).
  - It was converted from a third-party OBJ file. No author, source or licence is recorded in the files, commits or issues.
  - It's 4.2 MB with 117,191 triangles. glTF-Transform shrinks it to about 1 MB.
  - It has kitchen, bathroom and fridge parts, but no tanks, batteries, boiler or gas locker.
- **Drawing a model on the redesigned Dashboard is S–M with any of three libraries.** All support React 19. Measured gzip cost on top of a bare React 19 app:
  - plain three.js: **+153 kB**
  - React Three Fiber 9 + drei 10: **+277 kB**
  - `<model-viewer>`: **+290 kB**

  React Three Fiber 9 pins React to `>=19 <19.4`. drei and `<model-viewer>` fetch their Draco and KTX2 decoders from Google's CDN by default, which fails on a Lars without internet.
- **The Panel should be able to run WebGL, but nobody has measured it.**
  - The Pi 4's GPU has a conformant OpenGL ES 3.1 driver in Mesa, which is enough for WebGL 2.
  - Chromium's GPU blocklist has no entry for it.
  - No primary source gives three.js frame rates on a Pi 4.
  - **Rendering on demand** (only while something moves) keeps the GPU idle the rest of the time. That avoids the heat and throttling a continuous loop would cause in a warm cupboard (_inference_).
- **Phones cope easily.** WebGL 2 has been in every major Phone browser since iOS Safari 15. Capping the pixel ratio and rendering on demand keeps battery use low.
- **Getting a model of Lars is the biggest part:**
  - **M** for a stock model of Lars's base vehicle, plus parts added in Blender. It costs €0–130 and needs a licence that allows use in an app.
  - **M–L** to make one in Blender.
  - **L, and uncertain,** from a manufacturer's CAD files. Those sit behind business portals for body builders.
  - **Showing states:** labels pinned to points on the model are **S**, recoloured parts **S** each once the parts are separate meshes, and fill levels in see-through tanks **M**.

## The old 3D view

### What it shows and how

| Fact | Source |
|---|---|
| A Create React App app: `react-scripts` 4.0.3, React and React DOM `^17.0.2`, MUI `^5.0.4`, mqtt `^4.2.8` | OLD [`package.json` L10–L23](https://github.com/jensdenbraber/ProjectLars/blob/76af8e56f8163302edb5396c0b90d14bed48c793/package.json#L10-L23) |
| 3D libraries: `three` `^0.134.0`, `@react-three/fiber` `^7.0.17`, `@react-three/drei` `^7.19.2`. The lockfile resolves them to three 0.134.0, fiber 7.0.17, drei 7.19.6 and three-stdlib 2.5.4 | OLD [`package.json` L11–L23](https://github.com/jensdenbraber/ProjectLars/blob/76af8e56f8163302edb5396c0b90d14bed48c793/package.json#L11-L23); `package-lock.json` at the same commit |
| A `<Canvas>` covering 85% × 70% of the window, camera at (−10, 10, 10) with a 50° field of view, lit by one `ambientLight` | OLD [`src/App.js` L177–L179](https://github.com/jensdenbraber/ProjectLars/blob/76af8e56f8163302edb5396c0b90d14bed48c793/src/App.js#L177-L179) |
| It loads one model, `Truck_y.glb`, with drei's `useGLTF`, under GitHub Pages' `/ProjectLars/` path | OLD [`src/App.js` L22](https://github.com/jensdenbraber/ProjectLars/blob/76af8e56f8163302edb5396c0b90d14bed48c793/src/App.js#L22) |
| `OrbitControls`, `Sky` and a debug grid are commented out, so the user can't rotate the model | OLD [`src/App.js` L184–L188](https://github.com/jensdenbraber/ProjectLars/blob/76af8e56f8163302edb5396c0b90d14bed48c793/src/App.js#L184-L188) |
| **Camera moves:** tapping a box tweens the camera to a fixed position and rotation over 50 frames. Three positions exist: Home, Water and Boiler. The "camera positions" commit (5b9241e) added them with `Truck_y.glb` | OLD [`src/App.js` L156–L172](https://github.com/jensdenbraber/ProjectLars/blob/76af8e56f8163302edb5396c0b90d14bed48c793/src/App.js#L156-L172), [`HeadsUpDisplay.js` L18](https://github.com/jensdenbraber/ProjectLars/blob/76af8e56f8163302edb5396c0b90d14bed48c793/src/components/HeadsUpDisplay.js#L18), [`Boiler.js` L18–L25](https://github.com/jensdenbraber/ProjectLars/blob/76af8e56f8163302edb5396c0b90d14bed48c793/src/components/Boiler/Boiler.js#L18-L25), [`waterTankLevels.js` L9–L16](https://github.com/jensdenbraber/ProjectLars/blob/76af8e56f8163302edb5396c0b90d14bed48c793/src/components/WaterTankLevels/waterTankLevels.js#L9-L16) |
| **States are shown only in HTML boxes over the canvas:** Fresh water and Gray water sliders, the boiler mode ("uit", "50 graden", "70 graden"), a night screen and a clock. Power and gas boxes are commented out. Nothing on the model changes with a Reading or Appliance state | OLD [`HeadsUpDisplay.js` L18–L32](https://github.com/jensdenbraber/ProjectLars/blob/76af8e56f8163302edb5396c0b90d14bed48c793/src/components/HeadsUpDisplay.js#L18-L32), [`Boiler.js` L57–L61](https://github.com/jensdenbraber/ProjectLars/blob/76af8e56f8163302edb5396c0b90d14bed48c793/src/components/Boiler/Boiler.js#L57-L61) |
| **It renders continuously.** The `<Canvas>` has no `frameloop` prop, so it uses the default loop, which runs "60 times a second" | OLD [`src/App.js` L178](https://github.com/jensdenbraber/ProjectLars/blob/76af8e56f8163302edb5396c0b90d14bed48c793/src/App.js#L178); [R3F docs: Scaling performance](https://r3f.docs.pmnd.rs/advanced/scaling-performance) |
| **It sets React state on every frame.** `useFrame` calls `setCameraPosition(...)` each frame, so the whole `App` re-renders 60 times a second. The R3F docs call "`setState` in useFrame" bad: "mutate inside `useFrame`!" | OLD [`src/App.js` L29, L54–L59](https://github.com/jensdenbraber/ProjectLars/blob/76af8e56f8163302edb5396c0b90d14bed48c793/src/App.js#L54-L59); [R3F docs: Pitfalls](https://r3f.docs.pmnd.rs/advanced/pitfalls) |
| The broker address `ws://192.168.68.53:9001` is hard-coded | OLD [`src/App.js` L76](https://github.com/jensdenbraber/ProjectLars/blob/76af8e56f8163302edb5396c0b90d14bed48c793/src/App.js#L76) |
| **History:** [3D model version branch](https://github.com/jensdenbraber/ProjectLars/issues/37) was opened on 2022-05-10, with no text. The `<Canvas>` left the main line three days later in "new menu part 1" (e25ad6a, 2022-05-13). The 3D packages left `package.json` in "upgrade to react v18" (7b59aaf, 2023-11-05), and the model files were deleted in "cleanup code" (d8b2ced, 2024-02-08). The branch tip is an ancestor of `dev` | `git log -S'<Canvas'`, `git log --diff-filter=D`, `git merge-base` on `origin/dev` |

### The models in the history

Parsed from each file's glTF header and JSON chunk. "Extent" applies the node's scale and rotation; glTF units are metres.

| File | Where | Bytes | Made by | Meshes / primitives | Triangles | Vertices | Materials | Textures | Extent |
|---|---|---|---|---|---|---|---|---|---|
| `Truck_y.glb` (the one the code loads) | `public/` on the branch, added in 5b9241e (2021-11-12) | 4,246,676 | Khronos glTF Blender I/O v1.3.48 | 1 mesh, "RV Trailer Truck doors closed", 49 primitives | 117,191 | 84,050 | 49 | 17 JPEGs, 807,894 bytes, up to 2564×272 and 2040×696 px | ~10.75 × 4.21 × 3.39 m |
| `Truck_test.glb` | `public/`, added in 01ef6b7 (2021-10-24) | 3,996,988 | Same | Same mesh | 117,191 | 76,289 | 49 | Same 17 | Same |
| `RV_Trailer_Truck_doors_closed.glb` | `gh-pages` only, at 35fe772 (2021-10-25) | 3,942,136 | **Open Asset Import Library (assimp v5.0.5eb040c7)**, root node `input.obj` | 11 meshes, 58 primitives | 117,665 | 77,024 | 50, same names | None | Same |
| `untitled.glb` | `dashboard/src/`, 01ef6b7, deleted in eede0d2 | 1,326,236 | Blender I/O v1.4.40 | Cube, Plane, Sphere, Suzanne | 16,718 | 10,293 | 4 | 1 PNG | Blender's test objects, not a camper |

Also on `gh-pages`: a Sketchfab download `scene.gltf` (asset extras: "Car coupe" by Real state gamerz, `CC-BY-4.0`) and `Alfa_Romeo_33_Stradale_1968.glb` (made by Microsoft "3D Builder"). Both look like trials of other models; the code never loaded them.

**What the camper model contains.**

- **Material names** include `default_refrigerator`, `default_stove`, `default_sink`, `default_kitchen_sink_stuff`, `default_bath_extras`, `default_sofa`, `default_rv_matress`, `default_tv`, `default_tires_rv_truck` and `default_chasis2`. There is **no tank, battery, boiler, pump or gas locker**.
- **The parts are separable by material only.** The model is one mesh with 49 primitives. three.js turns a mesh with several primitives into a `Group` with one `Mesh` per primitive ([`GLTFLoader.js` r187 L4062–L4086](https://github.com/mrdoob/three.js/blob/r187/examples/jsm/loaders/GLTFLoader.js#L4062-L4086)), so the fridge, say, would be addressable as its own `Mesh`.
- **Most triangles are hidden detail:** the chassis has 44,228, the body 18,796 and the inner lining and seats 17,460.
- **It needs no glTF extensions,** so three.js r187 loads it as is.
- **One texture is named `2013-Silverado-INT-Dash-2`:** the cab's dashboard is a Chevrolet Silverado photo.

### Origin and licence

- **No source is recorded anywhere:**
  - No author, licence, source or copyright field in any of the files (`asset`, `extras`).
  - No licence or credits file in any branch.
  - No commit message or issue naming where it came from.
  - [3D model version branch](https://github.com/jensdenbraber/ProjectLars/issues/37) has no description and no comments.
- **It came from a third-party OBJ file.** The earliest form is an assimp conversion of `input.obj`, typical of an online OBJ-to-GLB converter (_inference_). It was then re-exported from Blender with textures. The texture names and the American RV shape suggest a stock model, not one made for Lars (_inference_).
- **Searches found no listing under its name.** Free3D, Sketchfab, TurboSquid and CGTrader were searched for "RV Trailer Truck" and "doors closed".
- **It has been published.** The repo is public (GitHub API: `visibility: PUBLIC`, no licence), and the model sat on `gh-pages`, the GitHub Pages site. Whether that use was allowed depends on the unknown licence.

### What could carry over

| Piece | Carries over? | Why |
|---|---|---|
| 3D code (`App.js`, ~60 lines) | **No** | Written for React 17, R3F 7, drei 7 and Create React App. The redesign is React 19, so it needs R3F 9 and drei 10, with their own migration changes. It also renders continuously and sets state every frame. A rewrite with drei's `CameraControls` or `<model-viewer>`'s `camera-orbit` is shorter than a port (_judgement_) |
| HTML boxes, MQTT code | **No** | The redesign has its own flat components and a separate live-state layer, [Live-state layer: from MQTT to Readings and control states](https://github.com/jensdenbraber/ProjectLars/issues/86) |
| The three camera positions | **Only with this model** | They are coordinates in this model's space |
| The model | **Technically yes, otherwise doubtful** | Loads in three.js r187 and shrinks to ~1 MB (see [Shrinking a model](#shrinking-a-model)). But the licence is unknown, and it's a 10.7 m American RV, not Lars. It has no parts for tanks, batteries, boiler or gas |
| The idea | Yes | Camper backdrop, camera move per Area, states in flat boxes |

## 3D libraries for the redesigned Dashboard

### Versions, React 19 and upkeep

| Library | Latest (date) | React 19 | Upkeep | Source |
|---|---|---|---|---|
| **three.js** | 0.187.0 (2026-10-30) | Not a React library; used from a `useEffect` | 10 releases in the last 12 months, roughly monthly. 119.7k stars, MIT | npm `three`; GitHub `mrdoob/three.js` |
| **React Three Fiber** | 9.8.2 (2026-10-14). 10.0.0-alpha.6 out (2026-10-17) | "@react-three/fiber@9 pairs with react@19". **Peer range `react >=19 <19.4`**, so React 19.4 would need a new R3F release first. React today is 19.3.1. Peer `three >=0.156` | 9 stable releases in the last 12 months. 31 open issues, MIT | [README L22 at v9.8.2](https://github.com/pmndrs/react-three-fiber/blob/v9.8.2/readme.md?plain=1#L22); [`packages/fiber/package.json` L66–L67](https://github.com/pmndrs/react-three-fiber/blob/v9.8.2/packages/fiber/package.json#L66-L67); npm |
| **drei** (R3F helpers: `useGLTF`, `CameraControls`, `Html`) | 10.7.9 (2026-09-25). 11.0.0-alpha.7 out | Peer `react ^19`, `@react-three/fiber ^9.0.0` | 2 stable releases in the last 12 months. 153 open issues. Loads glTF through `three-stdlib`, a pmndrs copy of three's examples. Its last release was 2.36.1 (2025-11-10) | npm `@react-three/drei`, `three-stdlib`; [drei `Gltf.tsx` L2 at v10.7.9](https://github.com/pmndrs/drei/blob/v10.7.9/src/core/Gltf.tsx#L2) |
| **`<model-viewer>`** (Google web component) | 4.4.0 (2026-10-09) | A custom element. "React 19 adds full support for custom elements". Its types declare `HTMLElementTagNameMap` but not a JSX element, so TypeScript needs a short declaration. **Peer `three ^0.183.0`**, so it can't share three 0.187 with another 3D library in the same app | 4 releases in the last 12 months. Apache-2.0 | npm `@google/model-viewer`; [React 19 blog](https://react.dev/blog/2024/12/05/react-19); `lib/model-viewer.d.ts` L32–L33 in the 4.4.0 package; [`package.json` L90 at v4.4.0](https://github.com/google/model-viewer/blob/v4.4.0/packages/model-viewer/package.json#L90) |
| **Babylon.js** | 9.38.0 (2026-11-26) | Not a React library | Very active (138 releases in 12 months). Apache-2.0 | npm `@babylonjs/core` |

### Measured bundle cost

Built 2026-11-29 with Vite 8.4.0, `@vitejs/plugin-react` 6.3.0 and React 19.3.1, production mode, gzip as Vite reports it. Each app loads one `.glb` and nothing else. "Added" is on top of the bare React app.

| Variant | Minified JS | gzip | Added (gzip) |
|---|---|---|---|
| Bare React 19 app | 219.0 kB | 68.5 kB | — |
| three r187 + `GLTFLoader`, imperative in a `useEffect` | 834.8 kB | 221.7 kB | **+153 kB** |
| React Three Fiber 9.8.2 + three's `GLTFLoader` (`frameloop="demand"`) | 1,185.5 kB | 324.3 kB | **+256 kB** |
| R3F + drei 10.7.9 (`useGLTF`, `CameraControls`, `Html`) | 1,265.2 kB | 345.2 kB | **+277 kB** |
| `<model-viewer>` 4.4.0 (with its own three 0.183.2), with a hotspot | 1,244.5 kB | 358.6 kB | **+290 kB** |
| Babylon.js 9.38.0 core + glTF loader, tree-shaken imports | 1,466.2 kB first chunk, plus 74 shader chunks loaded on demand | 365.9 kB first chunk | **+297 kB** first chunk |

- **R3F costs about 100 kB gzip more than plain three.js.** Its `Canvas` registers "the entire THREE namespace by default". Its comment says users can register their own elements "by using the createRoot API instead" ([`Canvas.tsx` L62–L65 at v9.8.2](https://github.com/pmndrs/react-three-fiber/blob/v9.8.2/packages/fiber/src/web/Canvas.tsx#L62-L65)).
- **Every 3D variant tripped Vite's 500 kB chunk warning.** Loading the 3D view as its own chunk (`React.lazy` with a dynamic `import()`) would keep it off the Overview's first load (_inference: not measured on the Panel_).
- **Download size hardly matters on Lars's Wi-Fi.** What matters on the Pi 4 is parsing and compiling ~0.6–1.2 MB of extra JavaScript (_inference, not measured_).

### Offline gotcha: decoders fetched from a CDN

The Dashboard must work with no internet, as [ADR 0001](https://github.com/jensdenbraber/ProjectLars/blob/b50bc1b/docs/adr/0001-static-spa-asks-nothing-of-its-server.md) and the earlier research assume.

- **drei's `useGLTF`** sets the Draco decoder path to `https://www.gstatic.com/draco/versioned/decoders/1.5.5/` by default ([`Gltf.tsx` L7](https://github.com/pmndrs/drei/blob/v10.7.9/src/core/Gltf.tsx#L7)).
- **drei's `Environment` presets** load lighting maps from `raw.githack.com` ([`useEnvironment.tsx` L16](https://github.com/pmndrs/drei/blob/v10.7.9/src/core/useEnvironment.tsx#L16)).
- **`<model-viewer>`** loads its Draco decoder and KTX2 transcoder from `www.gstatic.com` by default ([`loading.ts` L29–L33](https://github.com/google/model-viewer/blob/v4.4.0/packages/model-viewer/src/features/loading.ts#L29-L33)).
- **three's own `DRACOLoader` and `KTX2Loader`** need a decoder path set by the app ([`DRACOLoader.js` L102](https://github.com/mrdoob/three.js/blob/r187/examples/jsm/loaders/DRACOLoader.js#L102), [`KTX2Loader.js` L191](https://github.com/mrdoob/three.js/blob/r187/examples/jsm/loaders/KTX2Loader.js#L191)).
- **The Meshopt decoder carries its WebAssembly inline** and fetches nothing ([`meshopt_decoder.module.js` L26](https://github.com/mrdoob/three.js/blob/r187/examples/jsm/libs/meshopt_decoder.module.js#L26)).
- **So:** a model compressed with Meshopt and plain WebP textures needs no extra files. Draco or KTX2 means copying the decoder files into the build and pointing the loader at them.

## Running on the Panel

### GPU, driver and Chromium

| Fact | Source |
|---|---|
| The Pi 4's BCM2711 has a VideoCore VI 3D unit at up to 500 MHz. Raspberry Pi lists "OpenGL ES, 3.0 graphics" | [Raspberry Pi docs: Processors, BCM2711](https://www.raspberrypi.com/documentation/computers/processors.html) |
| Mesa's V3D stack "includes a conformant GLES3.1 driver called V3D and a Vulkan graphics driver called V3DV, notably used on the Raspberry Pi 4 and Raspberry Pi 5". Pi 4 is V3D 4.2 | [Mesa docs: V3D](https://docs.mesa3d.org/drivers/v3d.html) |
| Vulkan 1.2 conformance for the Pi 4 was announced in 2022 | [Raspberry Pi news](https://www.raspberrypi.com/news/vulkan-update-version-1-2-conformance-for-raspberry-pi-4/) |
| WebGL 2 "conforms closely to the OpenGL ES 3.0 API", so a GLES 3.1 driver is enough for it (_inference, not checked on the Panel_) | [Khronos WebGL 2.0 specification](https://registry.khronos.org/webgl/specs/latest/2.0/), abstract |
| **Chromium's software-rendering blocklist has no entry for Broadcom, V3D or VideoCore.** Its only blanket Linux entry disables GPU acceleration when the GL renderer is a software one (`llvmpipe`, `softpipe`) | [`gpu/config/software_rendering_list.json`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/gpu/config/software_rendering_list.json), `main` on 2026-11-29, entry 3 |
| **User report, Pi 4:** a `chrome://gpu` export from Chrome 138 on X11 shows `ANGLE (Broadcom, V3D 4.2, OpenGL 2.1 Mesa 22.3.6)` with "WebGL: Hardware accelerated" and "WebGL2: Hardware accelerated". WebGPU and Vulkan are disabled | [LinuxCNC forum attachment, 2025-07-15](https://forum.linuxcnc.org/media/kunena/attachments/43960/about-gpu-2025-07-15T18-56-59-578Z.txt) |
| **User report, Trixie:** Chromium 144 on a Pi 3B+ shows "WebGL: Hardware accelerated" through `ANGLE (Broadcom, VC4 V3D 2.1, OpenGL ES 2.0 Mesa 25.0.7-2+rpt3)`. A Raspberry Pi engineer replied that the status page "is sometimes less accurate than ideal" | [Raspberry Pi Forums, Feb 2026](https://forums.raspberrypi.com/viewtopic.php?p=2362931) |
| On the Pi 4, "the 3D component of the GPU has its own memory management unit (MMU), and does not use memory from the `gpu_mem` allocation. Instead memory is allocated dynamically within Linux." So GPU memory is ordinary RAM shared with Chromium | [Raspberry Pi docs, `memory.adoc` L14](https://github.com/raspberrypi/documentation/blob/b01a5c1a6e17bacd7682df0fb28a64f9b1667a1e/documentation/asciidoc/computers/legacy_config_txt/memory.adoc#L14) |
| Thermal: "When the core temperature is between 80°C and 85°C, the Arm cores will be progressively throttled back. If the temperature reaches 85°C, both the Arm cores and the GPU will be throttled back." The Pi 4 has "no soft limit defined". "A heatsink or small fan can reduce thermal throttling" | [Raspberry Pi docs: Frequency management and thermal control](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html#frequency-management-and-thermal-control) |

### What to expect

- **Frame rate: no primary source measures three.js on a Pi 4.** The forum results found were for other setups (Pi 3B+, Pi 5, other boards, other browsers) and don't transfer.
- **The scene is small for a GLES 3.1 GPU** (_inference_). The old model is 117k triangles in 49 draw calls, or about 80k after glTF-Transform. The Panel is 1024×600 at a pixel ratio of 1. R3F's docs advise "no more than 1000 [draw calls] as the very maximum, and optimally a few hundred or less" ([Scaling performance](https://r3f.docs.pmnd.rs/advanced/scaling-performance)).
- **The frame rate only matters while something moves.** With rendering on demand, the GPU draws only during a camera move of about a second, or when a Reading changes. A choppy 15–30 fps would then show only during those moves (_inference_). Measuring it on the Panel is an open gap.
- **Memory** (not measured on the Pi):
  - glTF-Transform estimates the old model's textures at **24.5 MB of GPU memory** (17 JPEGs decoded to RGBA). Capped at 1024 px, that drops to 14.9 MB. Geometry is 3.4 MB before and 1.2 MB after.
  - All of it comes out of the Pi's ordinary RAM.
  - Chromium's own cost for a WebGL context comes on top and was not measured.
  - The Pi 4's RAM is asked in [Survey the Pi and Panel in Lars](https://github.com/jensdenbraber/ProjectLars/issues/84) (item 12).
- **Heat** (_inference_):
  - A continuous loop, like the old view's, keeps the GPU and one CPU core busy all day. R3F's docs call constant rendering "what generally drains batteries the most and makes fans spin up".
  - In a closed cupboard in a summer camper, that moves the Pi towards the 80 °C throttle point.
  - Rendering on demand leaves the GPU idle while nothing moves.

### What to do about it

| Measure | How, per library | Source |
|---|---|---|
| **Render on demand** | R3F: `<Canvas frameloop="demand">`, and `invalidate()` after a change made outside React. three.js: "render once at the start and then render only when something changes". `<model-viewer>` does this by itself: a scene renders only while "dirty", and an off-screen element is skipped | [R3F: Scaling performance](https://r3f.docs.pmnd.rs/advanced/scaling-performance); [three.js manual, `rendering-on-demand.html` L38–L44](https://github.com/mrdoob/three.js/blob/r187/manual/pages/rendering-on-demand.html#L38-L44); [model-viewer `ModelScene.ts` L189–L190](https://github.com/google/model-viewer/blob/v4.4.0/packages/model-viewer/src/three-components/ModelScene.ts#L189-L190), [`Renderer.ts` L458–L464](https://github.com/google/model-viewer/blob/v4.4.0/packages/model-viewer/src/three-components/Renderer.ts#L458-L464) |
| **Lower the resolution under load** | R3F: `dpr` and drei's `PerformanceMonitor`. `<model-viewer>` scales its render down in steps when frames take over 60 ms, and back up under 40 ms | [R3F: Scaling performance](https://r3f.docs.pmnd.rs/advanced/scaling-performance); [`Renderer.ts` L41–L44](https://github.com/google/model-viewer/blob/v4.4.0/packages/model-viewer/src/three-components/Renderer.ts#L41-L44) |
| **Never set React state per frame** | Mutate inside `useFrame`, or use `CameraControls` transitions | [R3F: Pitfalls](https://r3f.docs.pmnd.rs/advanced/pitfalls) |
| **Shrink the model** | glTF-Transform (Meshopt, WebP, smaller textures). See below | [glTF-Transform CLI](https://gltf-transform.dev/cli) |
| **Load the 3D view as its own chunk** | `React.lazy` + dynamic `import()`, so the Overview doesn't wait for it | Vite's chunk warning in the builds above (_inference_) |
| **Check WebGL on the Panel first** | `chrome://gpu` should list WebGL and WebGL2 as hardware accelerated, with a `V3D 4.2` renderer, not SwiftShader or llvmpipe | Survey item; [`software_rendering_list.json`](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/gpu/config/software_rendering_list.json) entry 3 |

### Shrinking a model

Run 2026-11-29 on `Truck_y.glb` with glTF-Transform 4.5.1 `optimize --compress meshopt --texture-compress webp --texture-size 1024`:

| Variant | File | Triangles | Primitives (≈ draw calls) | Texture GPU memory (estimate) |
|---|---|---|---|---|
| Original | 4.25 MB | 117,191 | 49 | 24.5 MB |
| Optimised, parts kept (`--join false --palette false --instance false`) | 1.04 MB | 79,429 | 49 | 14.9 MB |
| Optimised with defaults | 1.02 MB | 76,118 | **19**: parts merged | 14.9 MB |
| Defaults + `--simplify-ratio 0.25` | 0.82 MB | 39,868 | 19 | 14.9 MB |

- **The defaults merge parts.** `join` and `palette` combine meshes and untextured materials, so a fridge or boiler can no longer be recoloured on its own. To keep parts addressable, switch them off.
- **KTX2 textures would cut GPU memory further.** They weren't tried, because they need the KTX-Software tools installed and a transcoder file in the build.

## Phones

- **WebGL 2 is in every major Phone browser:** Chrome for Android since 58, Safari and iOS Safari since 15, Firefox since 51 ([MDN browser-compat-data, `WebGL2RenderingContext.json`](https://github.com/mdn/browser-compat-data/blob/c32d327dc586ff2b193a27b0df3199a6b666ad84/api/WebGL2RenderingContext.json)).
- **A Phone's GPU is far stronger than a Pi 4's, so the scene above is light for it** (_inference_).
- **What costs a Phone is battery and pixels.**
  - Continuous rendering "drains batteries the most" ([R3F docs](https://r3f.docs.pmnd.rs/advanced/scaling-performance)), so the same render-on-demand setting helps.
  - Phones have a pixel ratio of 2–3, which means 4–9 times the pixels at full ratio. The old code capped it at 2 (`pixelRatio={[1, 2]}`, [`App.js` L178](https://github.com/jensdenbraber/ProjectLars/blob/76af8e56f8163302edb5396c0b90d14bed48c793/src/App.js#L178)). R3F 9 calls this prop `dpr`.
- **The first visit downloads the model** (about 1 MB after glTF-Transform) and the 3D code over Lars's Wi-Fi. After that the HTTP cache serves them (_inference_).

## Getting a model of Lars

**Lars's base vehicle and body are not recorded anywhere in the repo or issues.** Searches for common makes found nothing. Which stock models fit depends on that, so it's a survey item.

| Route | What it takes | Cost | Licence | Rough effort |
|---|---|---|---|---|
| **Reuse the old model** | glTF-Transform to ~1 MB, keeping parts | €0 | **Unknown.** Origin not recorded | **S** technically, but blocked on the licence. And it isn't Lars |
| **Stock model of Lars's base vehicle or a similar camper** | Buy or download, convert to glTF in Blender, cut hidden detail, name or split the parts that show states, add simple blocks for tanks, batteries, boiler and gas locker, then optimise | €0 to about €130. Examples: a Fiat Ducato campervan, $29, 86k polygons, FBX/OBJ/MAX, "Editorial Use Only Restriction" ([RenderHub](https://www.renderhub.com/sky3dstudios69/fiat-ducato-campervan)). Ducato chassis models are listed on CGTrader from $129 (search results only). A free, CC BY low-poly GMC motorhome, 43.4k triangles ([Sketchfab](https://sketchfab.com/3d-models/free-gmc-motorhome-reimagined-low-poly-6hiH0iyDqXqtdD9wbqSbyLLhKmz)) | Must allow use in an app or website. **Editorial-only licences don't fit.** CC BY needs a credit line somewhere in the Dashboard. Sketchfab's own Standard licence has looser terms, but its page doesn't address app use ([Sketchfab licences](https://sketchfab.com/licenses)) | **M** |
| **Make one in Blender** | A low-poly body from photos or bought side and top drawings, with the parts that show states modelled separately and named | €0, or about €25 for drawings (search results) | Own work | **M–L**: M for someone who knows Blender, L when learning it (_judgement_) |
| **Manufacturer CAD** | Ask through a body builders' portal. For example, Mercedes-Benz Vans lets its registered "eXpertUpfitters" "download 3D data" ([mbvans.com](https://www.mbvans.com/en/upfitter/program-overview)). Then convert CAD to a mesh and cut it down from what is usually millions of triangles (_inference_) | €0 if granted | Portal terms, written for upfitters | **L**, and access is uncertain for a private owner. No public download was found for Fiat Ducato |
| **3D scan with a Phone** | Photogrammetry or LiDAR apps, then cleanup and cutting down | €0 or more | Own work | **Not researched.** Exterior only, and a whole vehicle outdoors is a hard subject (_judgement_) |

### Showing Appliance and Reading states on it

The live-state layer from [Live-state layer: from MQTT to Readings and control states](https://github.com/jensdenbraber/ProjectLars/issues/86) gives every screen the same Readings and control states, so a 3D view would read them like any other screen (_inference from that ticket's scope_).

| Technique | Needs from the model | Library support | Rough effort |
|---|---|---|---|
| **Labels pinned to a 3D point** (for example "Fresh water 62%" over the tank) | Only a 3D position per Sensor or Appliance | drei `<Html>`. `<model-viewer>` hotspots (`slot="hotspot-…"` with `data-position`), as built in the measured variant | **S** |
| **Camera move per Area** (Water, Climate, Energy), as the old view did | Nothing | drei `CameraControls`. `<model-viewer>` `camera-orbit` and `camera-target` | **S** |
| **Recolour or highlight a part** (boiler on, Gray water nearly full) | That part as its own primitive or material | Change the material's colour in three.js or R3F. `<model-viewer>` has a material API (`setBaseColorFactor`, [`pbr-metallic-roughness.ts` L84](https://github.com/google/model-viewer/blob/v4.4.0/packages/model-viewer/src/features/scene-graph/pbr-metallic-roughness.ts#L84)) | **S** per part, once the parts are split |
| **Fill level in a see-through tank** | Tank geometry inside a see-through shell | Custom geometry or a clipping plane, three.js or R3F. Transparency adds GPU work (_inference_) | **M** |
| **No WebGL at all: pre-rendered pictures** | Any model, rendered in Blender from a few fixed angles | None. Plain images with the same HTML labels on top. No rotation, and no GPU work on the Panel | **S** once a model exists |

## Routes and rough effort

All efforts are judgement, for one person in spare time. A whole feature is a **model** route plus a **view** route plus a **states** technique, plus the Panel checks.

| Part | Route | Rough effort | Main catch |
|---|---|---|---|
| View | React Three Fiber 9 + drei 10 | **S–M** | +277 kB gzip. React pinned to `<19.4` until R3F updates. drei's Draco path points at a CDN |
| View | Plain three.js in a component | **S–M** | +153 kB gzip. More hand-written code for camera moves and labels |
| View | `<model-viewer>` | **S** | +290 kB gzip, with its own three 0.183. Least code and least control. CDN decoder defaults |
| View | Pre-rendered pictures, no WebGL | **S** once a model exists | No rotation |
| Model | Reuse the old one | **S** | Licence unknown. Not Lars |
| Model | Stock model of the base vehicle, adapted in Blender | **M** | Lars's base vehicle unknown. Licence must allow an app |
| Model | Made in Blender | **M–L** | Blender skills |
| Model | Manufacturer CAD | **L** | Access through body builders' portals |
| States | Pinned labels, camera per Area | **S** | — |
| States | Recoloured parts | **S** each | Parts must be separate |
| States | See-through tank fill levels | **M** | GPU cost of transparency on the Pi |
| Panel | `chrome://gpu` check, lazy chunk, render on demand, self-hosted decoders, frame rate and temperature test | **S** | Needs a visit to Lars |

**Two end-to-end examples** (_judgement_):

- **Cheapest working view: about M** (3–6 days). A stock model, `<model-viewer>` with pinned labels and camera moves, and a Panel check.
- **Fullest: about L** (1–3 weeks). A model made in Blender with separate parts, React Three Fiber with recoloured parts and fill levels, and a Panel check.

## Open gaps

- **Whether WebGL is hardware accelerated on the Panel**, and on which renderer. Only user reports for other setups were found. `chrome://gpu` on the Panel settles it.
- **Frame rate, memory and temperature on the Pi 4:** not measured. No primary source gives three.js numbers for a Pi 4.
- **The old model's origin and licence:** not found. The person who added it may remember where it was downloaded.
- **Lars's base vehicle and body** (make, model, year, length, roof), which decide whether a stock model fits.
- **Where the Appliances and Sensors sit in Lars**, which places labels and parts on any model.
- **Not tried:**
  - KTX2 textures.
  - Draco against Meshopt decode time on the Pi.
  - R3F with a hand-picked catalogue instead of the whole `THREE` namespace.
  - WebGL in Vitest Browser Mode's headless Chromium, which [Toolchain and repo layout for the fresh Dashboard](https://github.com/jensdenbraber/ProjectLars/issues/85) chose for component tests.
  - Whether Chromium stops drawing while labwc has the Panel switched off.
- **Prices** for stock models are from listing pages or search results on the day, and licences vary per model.
- **Phone scanning and AI image-to-3D tools:** not researched.
