# Sharing an MQTT topic contract across TypeScript, C++ and Python

Research for [Sharing an MQTT topic contract across TypeScript, C++ and Python](https://github.com/jensdenbraber/ProjectLars/issues/134), on the map [One repo and a Pi image for Lars's software](https://github.com/jensdenbraber/ProjectLars/issues/129). It maps the options for [The protocol/ folder: format, and the Dashboard's protocol module](https://github.com/jensdenbraber/ProjectLars/issues/140). It designs nothing and picks no winner.

**Checked:** 2026-11-30. Versions, dates and line numbers are as of that day. Source links point at fixed tags or commits where the source has them.

**Method:**

- Read this repo's decisions: the resolution of [Live-state layer: from MQTT to Readings and control states](https://github.com/jensdenbraber/ProjectLars/issues/86#issuecomment-7244117761), the answer on [What data does Lars publish today?](https://github.com/jensdenbraber/ProjectLars/issues/70#issuecomment-7226545213), the resolution of [History on the Dashboard: loading past Readings for the Verloop chart](https://github.com/jensdenbraber/ProjectLars/issues/118#issuecomment-7256493258), the resolution of [Accepting pin-mapping changes only from the Panel](https://github.com/jensdenbraber/ProjectLars/issues/98#issuecomment-7256448810), and the open question in [Contract between the Dashboard and the pin service](https://github.com/jensdenbraber/ProjectLars/issues/102).
- Read `jensdenbraber/ProjectLars.Devices` at [`412dfdb`](https://github.com/jensdenbraber/ProjectLars.Devices/tree/412dfdb3df96e52582926908de964211192081ce).
- Read the primary docs and source of: the AsyncAPI specification 3.1.0, its MQTT bindings 0.2.0, the AsyncAPI generator 3.5.2, CLI 6.3.1 and Modelina 5.10.1; the JSON Schema site; quicktype 26.0.0; json-schema-to-typescript 16.0.0; datamodel-code-generator 0.106.0; Ajv 8.20.0 and ajv-cli 5.0.0; python-jsonschema 4.26.0; ts-json-schema-generator 2.10.0; Zod 4; Node.js, Vite and Python docs; ArduinoJson 7.4.3; the ESP8266 Arduino core 3.1.2; PubSubClient 2.8; Zigbee2MQTT.
- **Compiled the committed Fresh water sketch and four throwaway variants** with arduino-cli 1.6.0, core 3.1.2, PubSubClient 2.8.0 and ArduinoJson 7.4.3, for the board the repo's CI uses (`esp8266:esp8266:d1`, default options), with placeholder Wi-Fi credentials. Sizes are in [On the ESP8266](#on-the-esp8266).
- **Did not run** the AsyncAPI CLI, Modelina, quicktype, json-schema-to-typescript or datamodel-code-generator. What they emit is read from their docs and source. Anything not confirmed is marked _inference_ or _not verified_ and collected under [Open gaps](#open-gaps).

**Effort scale** (judgement, for one person who knows the stack, in spare time): **S** = an evening to a day. **M** = a weekend to a few days. **L** = a week or more.

**Source labels** in the tables: DV = `ProjectLars.Devices` at `412dfdb`; SPEC = AsyncAPI spec at `v3.1.0`; BIND = AsyncAPI MQTT bindings; GEN = AsyncAPI generator 3.5.2; MOD = Modelina `v5.10.1`; QT = quicktype `v26.0.0`; DMCG = datamodel-code-generator `0.106.0`; AJ = ArduinoJson `v7.4.3`; CORE = ESP8266 Arduino core `3.1.2`; PSC = PubSubClient `v2.8`. "Local compile" means the measurements described under Method.

## The question

How can one MQTT topic contract (topics, payload formats, retained or not, who publishes and who subscribes) live in one place and be used from the Dashboard (TypeScript, React, Vite, mqtt.js), the ESP8266 firmware (an Arduino sketch with PubSubClient), and a pin service on the Pi whose language is still open (perhaps Python)? The ticket asks about:

- AsyncAPI 3, with its docs and code-generation tooling;
- JSON Schema with a generator such as quicktype, or a plain data file;
- TypeScript as the source;
- a hand-written Markdown contract with conformance tests on each side;
- what fits the ESP8266 and the Arduino toolchain;
- how CI catches a side that has drifted.

## Answer in brief

- **A contract has two halves.** The topic table (address, direction, retained, QoS, who publishes, who subscribes) and the payload shapes. Only AsyncAPI holds both in one format. JSON Schema holds only payloads. A data file, a TypeScript file or Markdown hold whatever you put in them.
- **AsyncAPI 3 is mature as a spec, thin as a code generator for this mix.**
  - 3.0.0 shipped in December 2023 and 3.1.0 in January 2026 (its only listed feature is ROS 2 bindings). Its MQTT bindings carry `qos` and `retain` per operation and the last will per connection.
  - HTML and Markdown docs generators are maintained.
  - Code generation is weak here. Modelina generates **payload models only**. Its C++ output is C++17 structs with **no JSON code**. The official MQTT client template (Python, Paho) is archived, and so are the TypeScript and Node.js ones. The generator's own "baked-in" templates are experimental and have no MQTT client. Nothing maintained targets Arduino or the ESP8266.
  - So topic constants and the firmware's JSON code stay hand-written, or need a template you write yourself.
  - An AsyncAPI document describes one application. Several programs sharing topics means one document per program with shared components, or one document from a single point of view (_inference_).
- **JSON Schema (2020-12) has good TypeScript and Python tools, and none that fits the ESP8266.**
  - TypeScript: json-schema-to-typescript (types only) and Ajv (validation).
  - Python: datamodel-code-generator (with a `--check` flag made for CI drift) and `jsonschema`.
  - C++: quicktype's output depends on nlohmann/json and throws exceptions. **The ESP8266 core builds with exceptions off, and a `throw` fails to compile there (measured).**
  - Topics, retain and direction need a separate file.
- **A plain data file plus a small generator of your own** is the only route that gives all three languages plain constants, including a C++ header the ESP8266 can use as is.
  - **Measured: a generated header of `constexpr` constants adds 112 bytes of flash and 20 bytes of RAM.** Constants a sketch doesn't use cost nothing.
  - The Dashboard can import JSON directly through Vite. Python reads JSON with its standard library. YAML would need PyYAML.
- **TypeScript as the source** is possible with no build step, because Node now runs `.ts` files natively. A script can export the module's data as JSON, a C++ header or JSON Schema (ts-json-schema-generator, or Zod's `z.toJSONSchema()`). The firmware and the pin service then depend on generated files.
- **A hand-written Markdown contract** is the cheapest to write. It catches drift only through each side's own tests. The **shared payload fixtures** that the live-state decision already plans (captured from the real Lars) are the core of every option's drift check.
- **On the ESP8266, payload code matters more than the contract format.**
  - Today's sketch builds JSON by string concatenation, with no library.
  - **ArduinoJson 7 adds about 3.9 KB of flash to serialize a Reading, and about 8.1 KB to also parse a Command (measured).** The sketch area is ~1 MB.
  - PubSubClient publishes at QoS 0 only, retained or not, and caps a packet at 256 bytes by default.
- **Drift checks come in four layers.**
  - **Contract valid:** `asyncapi validate`, or compiling the schemas.
  - **Generated files current:** regenerate in CI and fail on a diff.
  - **Each side compiles against the contract's constants:** `tsc`, `arduino-cli compile` (CI already compiles the sketch), a Python import.
  - **Each side behaves:** encode and decode tests against shared fixtures, and schema validation of what the simulated Lars and the firmware produce.
  - Broker and Zigbee2MQTT configuration in `pi/` is a further "side" a contract could be checked against (_inference_).

## What the contract has to cover

Facts from this repo that any format must handle.

| Fact | Source |
|---|---|
| **The Dashboard's protocol module** is one TypeScript module, `dashboard/src/live/protocol.ts`, holding "topics and payloads, both ways". The simulated Lars uses it too, so the two can't disagree | [Live-state layer: from MQTT to Readings and control states](https://github.com/jensdenbraber/ProjectLars/issues/86#issuecomment-7244117761), "Layout" and "Simulated Lars and tests" |
| **Bad payloads are dropped by hand-written checks** in the protocol module. A schema library (Valibot or Zod) was considered and not chosen | Same, "What the core decides" and "Considered and not chosen" |
| **Payloads captured from the real Lars become test fixtures** for decoding. They are what checks the code against the real Lars | Same, "Simulated Lars and tests" |
| **Today's topics:** Fresh water `camper/sensors/watertanklevels/<MAC>/out` (retained); four Zigbee temperatures `camper/sensors/{vriezer,koelkast,binnen,buiten}`; boiler and water pump Commands on `camper/actuators/{boiler,waterpump}/in` | [What data does Lars publish today?](https://github.com/jensdenbraber/ProjectLars/issues/70#issuecomment-7226545213) |
| **Some topics carry a parameter:** the Fresh water topic contains the sensor's MAC address | Same; DV [`WaterTankLevels.ino` L182–L186](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L182-L186) |
| **Not every payload is JSON:** on connect, the sketch publishes the plain text `connected <MAC>`, retained, on the root topic `camper/sensors/watertanklevels` | DV [`WaterTankLevels.ino` L121](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L121), [`config.h` L9](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/config.h#L9) |
| **The sketch writes its JSON by `String` concatenation**, with no JSON library | DV [`WaterTankLevels.ino` L170–L180](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino#L170-L180) |
| **Some publishers aren't Lars's own code.** Zigbee2MQTT forms each device's topic from its base topic and the device's `friendly_name`; retain is per device and off by default. The contract can describe these topics but not generate them | [Zigbee2MQTT: MQTT](https://www.zigbee2mqtt.io/guide/configuration/mqtt.html), [devices and groups](https://www.zigbee2mqtt.io/guide/configuration/devices-groups.html) |
| **History payloads are nested:** one retained series per Reading per range, made of slots with mean, min and max, and one series of runs per state. "Adding History later changes only the protocol module" | [History on the Dashboard: loading past Readings for the Verloop chart](https://github.com/jensdenbraber/ProjectLars/issues/118#issuecomment-7256493258) |
| **The pin service's topics aren't designed yet.** They include the mapping, mapping changes and their results, Appliance state with two times, and the pin service's own state with a last will | [Contract between the Dashboard and the pin service](https://github.com/jensdenbraber/ProjectLars/issues/102) |
| **Who may publish is enforced at the broker.** Network listeners may write only listed topic roots. A root missing from the grants has its publishes dropped silently | [Accepting pin-mapping changes only from the Panel](https://github.com/jensdenbraber/ProjectLars/issues/98#issuecomment-7256448810), "Network listeners" |

_Inference:_ the "who publishes" column of a contract is the same list the broker's write grants need. A topic-only data file can't express History's nested series well; a schema language (AsyncAPI or JSON Schema) can.

## Option 1: AsyncAPI 3

**The spec**

| Fact | Source |
|---|---|
| **3.0.0** released 2023-12-05. **3.1.0**, the latest, released 2026-01-31; its only listed feature is ROS 2 bindings | [spec releases](https://github.com/asyncapi/spec/releases/tag/v3.1.0); [v3.0.0](https://github.com/asyncapi/spec/releases/tag/v3.0.0) |
| A document describes **an application's API**. "An application is any kind of computer program or a group of them. It MUST be a sender, a receiver, or both." An IoT device is given as an example | SPEC [L17](https://github.com/asyncapi/spec/blob/v3.1.0/spec/asyncapi.md?plain=1#L17), [L127](https://github.com/asyncapi/spec/blob/v3.1.0/spec/asyncapi.md?plain=1#L127) |
| An operation's `action` is `send` or `receive`, **from that application's point of view** | SPEC [L839](https://github.com/asyncapi/spec/blob/v3.1.0/spec/asyncapi.md?plain=1#L839) |
| A channel's `address` is "typically the 'topic name'" and may hold expressions in braces, such as `{clientId}`, each declared under `parameters` | SPEC [L645–L651](https://github.com/asyncapi/spec/blob/v3.1.0/spec/asyncapi.md?plain=1#L645-L651), [L731](https://github.com/asyncapi/spec/blob/v3.1.0/spec/asyncapi.md?plain=1#L731) |
| Payloads use the AsyncAPI Schema Object, "a superset of the JSON Schema Specification Draft 07", or another format such as JSON Schema Draft 07 or Avro | SPEC [L1879–L1890](https://github.com/asyncapi/spec/blob/v3.1.0/spec/asyncapi.md?plain=1#L1879-L1890), [L1928](https://github.com/asyncapi/spec/blob/v3.1.0/spec/asyncapi.md?plain=1#L1928) |
| A document "may reference other files for additional details or shared fields" | SPEC [L17](https://github.com/asyncapi/spec/blob/v3.1.0/spec/asyncapi.md?plain=1#L17) |
| **MQTT bindings 0.2.0:** an operation carries `qos` (0, 1 or 2) and `retain`; a server (connection) carries `clientId`, `cleanSession`, `keepAlive` and `lastWill` with its topic, QoS, message and retain. The channel binding is empty | BIND [L16–L30](https://github.com/asyncapi/bindings/blob/6faa002cf71e766e5072b3015fe9fbc2448a525a/mqtt/README.md?plain=1#L16-L30), [L74–L89](https://github.com/asyncapi/bindings/blob/6faa002cf71e766e5072b3015fe9fbc2448a525a/mqtt/README.md?plain=1#L74-L89) |

_Inference:_ because a document is one application's view, Lars's programs (Dashboard, Fresh water firmware, pin service, simulated Lars) would each need a document that references shared channels and messages, or the team writes one document from one point of view (for example the broker's) and accepts that `send`/`receive` then mean something else.

**Tooling**

| Fact | Source |
|---|---|
| **Docs:** `@asyncapi/html-template` 3.5.6 (2026-03-14, single-file option) and `@asyncapi/markdown-template` 2.0.0 (2025-12-17) are maintained. Both declare the generator's parser API `v3` | [html-template `package.json`](https://github.com/asyncapi/html-template/blob/v3.5.6/package.json), [markdown-template `package.json`](https://github.com/asyncapi/markdown-template/blob/v2.0.0/package.json); GitHub releases |
| **Client templates:** `python-paho-template`, `nodejs-template`, `ts-nats-template` and most others are **archived** and "no longer maintained". No C++ template is listed | GEN README [L10–L29](https://github.com/asyncapi/generator/blob/8bbc5ee839e0b327e1063f329388ed733775808c/apps/generator/README.md?plain=1#L10-L29) (generator 3.5.2) |
| **Baked-in templates** are an "Experimental Feature … not recommended for production use". They cover a Kafka client (Java) and WebSocket clients (Dart, Java, JavaScript, Python). **None is MQTT** | GEN README [L34](https://github.com/asyncapi/generator/blob/8bbc5ee839e0b327e1063f329388ed733775808c/apps/generator/README.md?plain=1#L34); [`packages/templates/clients`](https://github.com/asyncapi/generator/tree/8bbc5ee839e0b327e1063f329388ed733775808c/packages/templates/clients) |
| **Writing your own template** is a documented path. The official tutorial builds a Python Paho MQTT client from an AsyncAPI 3.0.0 document, in about six files with the React render engine | [Generator template tutorial](https://www.asyncapi.com/docs/tools/generator/generator-template) |
| **Modelina 5.10.1** (latest stable, 2025-10-19; 6.0 is in pre-release) reads AsyncAPI **2.0.0 to 3.0.0** and "generates models for all the defined message payloads". Outputs include TypeScript, Python and C++ | MOD README [L193](https://github.com/asyncapi/modelina/blob/v5.10.1/README.md?plain=1#L193), [L234–L266](https://github.com/asyncapi/modelina/blob/v5.10.1/README.md?plain=1#L234-L266); [releases](https://github.com/asyncapi/modelina/releases) |
| **Modelina's C++:** "We use v17 of C++ as our baseline." JSON serialization: "Currently not supported." Types are `std::string`, `std::optional`, `std::vector`, `std::map`, `std::variant`, `std::any` | [`Cplusplus.md` L16, L25–L26](https://github.com/asyncapi/modelina/blob/v5.10.1/docs/languages/Cplusplus.md?plain=1#L16-L26); [`CplusplusConstrainer.ts` L19–L101](https://github.com/asyncapi/modelina/blob/v5.10.1/src/generators/cplusplus/CplusplusConstrainer.ts#L19-L101) |
| **Modelina's Python** has presets for Pydantic, dataclasses, attrs and a JSON serializer. Its TypeScript output can add marshal and unmarshal functions | [`python/presets`](https://github.com/asyncapi/modelina/tree/v5.10.1/src/generators/python/presets); MOD README [L234](https://github.com/asyncapi/modelina/blob/v5.10.1/README.md?plain=1#L234) |
| **datamodel-code-generator** also reads AsyncAPI and writes Python models | DMCG README [L39](https://github.com/koxudaxi/datamodel-code-generator/blob/0.106.0/README.md?plain=1#L39) |
| **CLI 6.3.1:** `asyncapi validate` fails at a chosen `--fail-severity`; `asyncapi generate models <language>` (including `typescript`, `python`, `cplusplus`); `asyncapi generate fromTemplate`; `asyncapi bundle` joins split files. It needs **Node 24.11 or later**. The GitHub Action for the CLI is archived | [CLI usage](https://www.asyncapi.com/docs/tools/cli/usage); [`package.json` L110](https://github.com/asyncapi/cli/blob/v6.3.1/package.json#L110); [github-action-for-cli](https://github.com/asyncapi-archived-repos/github-action-for-cli) |
| **ESP32/C++ community efforts** found on GitHub have 0–1 stars and were last pushed in 2021–2023. None targets the ESP8266 | GitHub search: [Metatavu/asyncapi-esp32-mqtt](https://github.com/Metatavu/asyncapi-esp32-mqtt), [dickeyf/esp32-asyncapi-codegen](https://github.com/dickeyf/esp32-asyncapi-codegen), [davibss-tcc/asyncapi-cpp-template](https://github.com/davibss-tcc/asyncapi-cpp-template) |
| **Message examples** must validate against the message's payload | SPEC [L1463](https://github.com/asyncapi/spec/blob/v3.1.0/spec/asyncapi.md?plain=1#L1463) |

**Fit for a small hobby project (judgement):** the spec is long (2,766 lines of Markdown in 3.1.0), but a document for today's ten or so topics is short. Its strengths are a standard place for retain, QoS and last will, and generated docs. Its weakness here is that the three languages' code still comes from elsewhere.

## Option 2: JSON Schema with generators

| Fact | Source |
|---|---|
| The current JSON Schema version is **2020-12** | [json-schema.org/specification](https://json-schema.org/specification) |
| JSON Schema describes JSON values. **Topics, retain, QoS and direction need a separate file** (_inference_ from what the spec covers) | — |
| **quicktype 26.0.0** (2026-07-20) generates "strongly-typed models and serializers" from JSON Schema (and JSON samples, TypeScript, GraphQL) into many languages, including TypeScript, Python and C++. It recommends committing the schema and generating code in the build | QT README [L6–L31](https://github.com/glideapps/quicktype/blob/v26.0.0/README.md?plain=1#L6-L31), [L81–L96](https://github.com/glideapps/quicktype/blob/v26.0.0/README.md?plain=1#L81-L96) |
| **quicktype's C++** includes `nlohmann/json.hpp`, throws `std::runtime_error` on bad input, and pulls in `<regex>` for some constraints. Without Boost it needs C++17. A `--just-types` option emits plain types only | QT C++ [`language.ts` L72, L105–L106](https://github.com/glideapps/quicktype/blob/v26.0.0/packages/quicktype-core/src/language/CPlusPlus/language.ts#L72-L106); [`CPlusPlusRenderer.ts` L562](https://github.com/glideapps/quicktype/blob/v26.0.0/packages/quicktype-core/src/language/CPlusPlus/CPlusPlusRenderer.ts#L562), [L1810](https://github.com/glideapps/quicktype/blob/v26.0.0/packages/quicktype-core/src/language/CPlusPlus/CPlusPlusRenderer.ts#L1810), [L2807](https://github.com/glideapps/quicktype/blob/v26.0.0/packages/quicktype-core/src/language/CPlusPlus/CPlusPlusRenderer.ts#L2807) |
| quicktype also has a **C target using cJSON** | [`language/CJSON`](https://github.com/glideapps/quicktype/tree/v26.0.0/packages/quicktype-core/src/language/CJSON) (not tried on the ESP8266) |
| quicktype's **Python** output targets Python 3.5 to 3.7+ features (type hints, dataclasses) and can emit Pydantic models | [`Python/language.ts` L33–L76](https://github.com/glideapps/quicktype/blob/v26.0.0/packages/quicktype-core/src/language/Python/language.ts#L33-L76) |
| **json-schema-to-typescript** 16.0.0 compiles a schema to TypeScript **type declarations only**. Some 2020-12 keywords (such as `prefixItems`) are ignored. Needs Node 22.19+ | [README](https://github.com/bcherny/json-schema-to-typescript) |
| **Ajv** 8.20.0 validates drafts 04 to 2020-12 and JTD. **ajv-cli** 5.0.0 (2023) validates data files against a schema (`--spec=draft2020`) and exits with 1 when a file is invalid; `ajv test --valid/--invalid` checks expectations | [ajv.js.org](https://ajv.js.org/); [ajv-cli](https://github.com/ajv-validator/ajv-cli) |
| **datamodel-code-generator** 0.106.0 (2026-11-30) turns JSON Schema (and AsyncAPI, OpenAPI and more) into Pydantic v2, dataclasses, TypedDict or msgspec. "`datamodel-codegen --check` exits with 1 when the files on disk differ from what the schema generates, so CI catches drift." Needs Python 3.11+ | DMCG README [L32–L42](https://github.com/koxudaxi/datamodel-code-generator/blob/0.106.0/README.md?plain=1#L32-L42); [`pyproject.toml` L15](https://github.com/koxudaxi/datamodel-code-generator/blob/0.106.0/pyproject.toml#L15) |
| **python-jsonschema** 4.26.0: "Full support for Draft 2020-12" and older drafts; `validate()` raises on invalid data | [docs](https://python-jsonschema.readthedocs.io/en/stable/) |

_Inference:_ on the ESP8266, quicktype's C++ (full mode) is ruled out by the default build (see [On the ESP8266](#on-the-esp8266)). The firmware would use a hand-written ArduinoJson encoder checked against the schema in CI. In the Dashboard, generated types could sit under the hand-written checks the live-state decision chose, with Ajv used only in tests, so nothing is added to the bundle.

## Option 3: A plain data file and a small generator

| Fact | Source |
|---|---|
| **Vite imports JSON directly**, including named imports of root fields, which "helps with tree-shaking". The page doesn't mention YAML | [Vite features: JSON](https://vite.dev/guide/features#json) |
| **Python's standard library reads JSON** (and TOML via `tomllib`), but **has no YAML module** | [Python docs: File Formats](https://docs.python.org/3/library/fileformats.html) |
| **The ESP8266 can't read a data file at build time by itself**; Arduino code needs the data turned into C++ (a header). A **generated header of `constexpr` constants costs ~nothing** (measured, below) | Local compile |
| A data file holds whatever columns are chosen: topic, parameters, publisher, subscribers, retain, QoS, payload fields and units (_inference_) | — |

_Inference:_ the generator is a small script (Node or Python) that writes a TypeScript module, a C++ header and a Python module from one JSON or YAML file. It's code Lars owns and has to maintain. Nested payloads (History's series) need either a schema inside the data file or JSON Schema beside it.

## Option 4: TypeScript as the source

| Fact | Source |
|---|---|
| **Node runs `.ts` files natively:** type stripping is enabled by default since v23.6.0 and v22.18.0, and stable since v25.2.0 and v24.12.0. No type checking is performed. `enum`, `namespace` with runtime code and parameter properties raise an error | [Node.js: Modules: TypeScript](https://nodejs.org/api/typescript.html) |
| **ts-json-schema-generator** 2.10.0 generates JSON Schema "from your Typescript sources" (interfaces, type aliases, unions, literal types) | [README](https://github.com/vega/ts-json-schema-generator) |
| **Zod 4** converts a Zod schema to JSON Schema with `z.toJSONSchema()`, targeting Draft 2020-12 by default. `z.fromJSONSchema()` is experimental | [zod.dev/json-schema](https://zod.dev/json-schema) |
| The live-state decision chose hand-written checks over Zod or Valibot, for runtime checks in the Dashboard | [Live-state layer](https://github.com/jensdenbraber/ProjectLars/issues/86#issuecomment-7244117761), "Considered and not chosen" |
| quicktype and Modelina can also read TypeScript types as input (quicktype marks this "Experimental") | QT README [L103–L105](https://github.com/glideapps/quicktype/blob/v26.0.0/README.md?plain=1#L103-L105); MOD README [L212–L213](https://github.com/asyncapi/modelina/blob/v5.10.1/README.md?plain=1#L212-L213) |

_Inference:_ the protocol module mixes data (topics, field names) with code (decoding, checks). Exporting it means keeping the data in plain exported constants a script can read and write out as JSON, a C++ header or Markdown. The C++ and Python sides then get generated files exactly as in Option 3. Whether Zod used only at build time conflicts with the live-state decision is a decision, not a fact.

## Option 5: A hand-written Markdown contract with conformance tests

| Fact | Source |
|---|---|
| The Dashboard already plans **captured payloads as fixtures**, shared by the protocol module and the simulated Lars | [Live-state layer](https://github.com/jensdenbraber/ProjectLars/issues/86#issuecomment-7244117761) |
| **ArduinoJson runs off the board:** "Usable on any C++ project (not limited to Arduino)", header-only, tested with GCC 4.8 to 12 and Clang | AJ README [L42–L46](https://github.com/bblanchon/ArduinoJson/blob/v7.4.3/README.md?plain=1#L42-L46), [L82](https://github.com/bblanchon/ArduinoJson/blob/v7.4.3/README.md?plain=1#L82) |
| **The ESP8266 core can build a sketch for the PC** ("Sketch emulation on host"). Networking goes through the host's sockets and Wi-Fi is "trivially emulated", so a sketch can talk to a real broker in CI. Caveats: functions must be declared before use, and analog reads return 512 | CORE [`tests/host/README.txt` L9–L14](https://github.com/esp8266/Arduino/blob/3.1.2/tests/host/README.txt#L9-L14), [L58–L61](https://github.com/esp8266/Arduino/blob/3.1.2/tests/host/README.txt#L58-L61), [L111](https://github.com/esp8266/Arduino/blob/3.1.2/tests/host/README.txt#L111) |
| **EpoxyDuino** compiles Arduino programs natively on Linux and macOS (v1.6.0, 2024-07-25) | [EpoxyDuino](https://github.com/bxparks/EpoxyDuino) |

_Inference:_ Markdown is read by people only, so nothing checks the document against the code. What gets checked is the fixtures. Each side encodes or decodes them in its own tests: Vitest in the Dashboard, pytest in the pin service, and a host build of the firmware's encoder. A topic or retain flag that lives only in Markdown can drift unnoticed.

## On the ESP8266

**Measured sizes.** Compiled 2026-11-30: arduino-cli 1.6.0, core 3.1.2, PubSubClient 2.8.0, ArduinoJson 7.4.3, `esp8266:esp8266:d1`, default options. Each variant changes only what is named.

| Variant | `.bin` bytes | Code in flash | RAM for globals (of 80,192) | Change vs. committed |
|---|---|---|---|---|
| Committed sketch (JSON by `String` concatenation) | 286,064 | 251,572 | 28,696 | — |
| + topic root, suffixes, retain flag, interval and field names from a generated-style header of `constexpr char[]` / `constexpr bool` | 286,176 | 251,668 | 28,716 | **+112 B flash, +20 B RAM** |
| Same header **plus 80 unused constants** (40 topics, 40 field names) | 286,176 | 251,668 | 28,716 | Same as above: **unused constants cost nothing** |
| Header + payload built with ArduinoJson (`JsonDocument`, `serializeJson`) | 289,984 | 255,284 | 28,896 | **+3,920 B flash, +200 B RAM** |
| Header + ArduinoJson out + parsing a Command `{"state":"on"\|"off"}` with `deserializeJson` | 294,144 | 259,156 | 29,060 | **+8,080 B flash, +364 B RAM** |

The sketch area on this board is ~1 MB (see [Updating Lars's software without a laptop](https://github.com/jensdenbraber/ProjectLars/blob/research/software-updates-in-place/research/software-updates-in-place.md#what-fits-in-flash)). Heap used by a `JsonDocument` at run time was not measured.

| Fact | Source |
|---|---|
| **String literals sit in RAM on the ESP8266** unless marked: "`const char * xyz = "this is a string"` will place this string in RAM, not flash." `PROGMEM`, `PSTR()` and `F()` keep them in flash | CORE [`doc/PROGMEM.rst` L10, L25–L27](https://github.com/esp8266/Arduino/blob/3.1.2/doc/PROGMEM.rst?plain=1#L10-L27) |
| That is why the header variant adds 20 bytes of RAM: four field names became separate constants (_inference_ from the `RODATA` count, 1,252 → 1,272) | Local compile |
| **C++17, exceptions off, RTTI off** by default: `-std=gnu++17`, `-fno-exceptions`, `-fno-rtti`. The board menu's first (default) choice is "C++ Exceptions: Disabled (new aborts on oom)" | CORE [`platform.txt` L41–L43, L90](https://github.com/esp8266/Arduino/blob/3.1.2/platform.txt#L41-L90); [`boards.txt` L4989–L4994](https://github.com/esp8266/Arduino/blob/3.1.2/boards.txt#L4989-L4994) |
| **Measured:** a sketch with `throw std::runtime_error(...)` (as quicktype's C++ emits) fails: "exception handling disabled, use '-fexceptions' to enable" | Local compile |
| **ArduinoJson 7** needs C++11 or later, supports Flash strings, deduplicates strings. `JsonDocument` "always allocates its memory on the heap". "Version 7 is significantly bigger than version 6"; the author recommends 6 only for 8-bit microcontrollers. Latest release 7.4.3 (2026-03-02) | AJ README [L30–L46](https://github.com/bblanchon/ArduinoJson/blob/v7.4.3/README.md?plain=1#L30-L46); [upgrade from v6](https://arduinojson.org/v7/how-to/upgrade-from-v6/); [JsonDocument](https://arduinojson.org/v7/api/jsondocument/) |
| ArduinoJson has **no JSON Schema support** | AJ README (none mentioned) |
| **PubSubClient 2.8:** "It can only publish QoS 0 messages. It can subscribe at QoS 0 or QoS 1." Default maximum message size 256 bytes including header, changeable with `setBufferSize()`. `publish()` takes a `retained` flag; `publish_P()` takes a payload in flash, but the topic is always a plain `const char*` | PSC [README L13–L16](https://github.com/knolleary/pubsubclient/blob/v2.8/README.md?plain=1#L13-L16); [`PubSubClient.h` L24–L26, L151–L156](https://github.com/knolleary/pubsubclient/blob/v2.8/src/PubSubClient.h#L24-L156) |
| CI installs PubSubClient unpinned and compiles the sketch for `esp8266:esp8266:d1` on every push | DV [`embedded_devices.yml` L57](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/.github/workflows/embedded_devices.yml#L57) |

## Drift: what CI can check

| Check | What it catches | Tools | Options it applies to |
|---|---|---|---|
| **The contract itself is valid** | Typos, broken references, examples that don't match their schema | `asyncapi validate` ([CLI](https://www.asyncapi.com/docs/tools/cli/usage)); Ajv compiling the schemas; a JSON or YAML parse | 1, 2, 3 (4 through `tsc`) |
| **Generated files are current** | Someone edited the contract and not the generated code, or the reverse | Regenerate and `git diff --exit-code` (_inference_, generic); `datamodel-codegen --check` ([README L35](https://github.com/koxudaxi/datamodel-code-generator/blob/0.106.0/README.md?plain=1#L35)) | 1, 2, 3, 4 |
| **Each side compiles against the contract's constants** | A side using a topic or field the contract renamed or removed | `tsc` in `dashboard/`; `arduino-cli compile` (already in the firmware's CI); importing or type-checking the Python module (_inference_) | 3, 4 (1 and 2 for payload types only) |
| **Each side's payloads match** | Wrong field names, types, ranges, missing fields | Fixture files validated with ajv-cli or `jsonschema`; Vitest decoding fixtures and validating the simulated Lars's output; pytest; a host build of the firmware's encoder (ESP8266 host emulation, EpoxyDuino or plain g++ with ArduinoJson) | All; the only check in 5 |
| **The real Lars matches** | Firmware actually flashed, Zigbee2MQTT output | A capture from Lars's broker ([Watch live MQTT traffic on Lars's broker](https://github.com/jensdenbraber/ProjectLars/issues/77)) becoming fixtures. Not automatic | All |
| **Broker and Zigbee2MQTT configuration match** | A publisher missing from the network listeners' write grants (dropped silently); a `friendly_name` that no longer gives the contract's topic | A script comparing `pi/`'s ACL and Zigbee2MQTT configuration with the contract (_inference_; no tool for this was looked for) | Any option that records publishers |

_Inference:_ with every side in one repo, a single pull request can change the contract and every side together, and CI can run all of the checks above on it.

## Comparison

| Option | Source of truth | TypeScript | C++ (ESP8266) | Python | ESP8266 cost | Drift checks in CI | Rough effort |
|---|---|---|---|---|---|---|---|
| **AsyncAPI 3** | One or more YAML documents: channels with parameters, operations (`send`/`receive`), payloads, `qos`/`retain`/last will | Modelina models (payloads only). Topic constants not generated | Nothing usable: Modelina gives C++17 structs with no JSON code, and no maintained Arduino template exists. Hand-written, or an own template | Modelina (Pydantic, dataclasses) or datamodel-code-generator. Paho template archived | Same as hand-written: ~0 for constants, +4–8 KB if ArduinoJson | `asyncapi validate`; regenerate and diff models; fixtures per side | **M** to write and wire docs and models; **M–L** with an own template for constants in three languages |
| **JSON Schema + generators** | Schemas for payloads, **plus a separate topic file** | json-schema-to-typescript (types), Ajv (tests), quicktype | quicktype C++ needs nlohmann/json and exceptions, which the default build lacks. Hand-written ArduinoJson checked against the schema | datamodel-code-generator (`--check`), quicktype, `jsonschema` | +4–8 KB if ArduinoJson; generated full C++ not measured | ajv-cli on fixtures; `datamodel-codegen --check`; regenerate and diff TS | **M** |
| **Data file + own generator** | One JSON or YAML file with whatever columns are chosen | Import the JSON in Vite, or a generated module | Generated `constexpr` header | `json` module (YAML needs PyYAML), or a generated module | **+112 B flash, +20 B RAM** (measured); unused constants free | Regenerate and diff; each side compiles; fixtures | **S–M** (the generator is Lars's own code) |
| **TypeScript as source** | The TypeScript protocol module, or a TS file in `protocol/` | Native | Generated header via an export script run by Node | Generated module or JSON | As the data file | `tsc`; export and diff; fixtures | **S–M** |
| **Markdown + conformance tests** | A Markdown document, plus fixture files | Hand-written, tested on fixtures | Hand-written, tested on fixtures by a host build | Hand-written, tested on fixtures | 0 (strings copied by hand) | Only the fixture tests; the document itself is unchecked | **S** for the document, **M** for tests on three sides |

Every option benefits from **shared payload fixtures in `protocol/`** (_inference_): the live-state decision already plans them, and they are the only check that reaches the firmware's actual output in every option.

## Open gaps

- **Not run:** no AsyncAPI document, schema or generator was run. AsyncAPI 3.1.0 support in Modelina (its README says 2.0.0 to 3.0.0) and in the CLI is **not verified**. Whether the CLI checks message examples against their payloads is **not verified**.
- **Not measured:** run-time heap use of ArduinoJson on the Fresh water sensor; quicktype C++ with exceptions turned on, or `--just-types`; the cJSON target.
- **The pin service's language** is open in [The pin service: build or reuse, runtime and storage](https://github.com/jensdenbraber/ProjectLars/issues/100). If it is TypeScript on Node, it could import the TypeScript module directly (_inference_).
- **Zigbee2MQTT's payloads** are third-party. The contract can describe them, and only captured fixtures check them.
- **CI checks the repo, not what runs in Lars** (_inference_). The Fresh water sensor needs a USB flash to change until OTA exists ([Updating Lars's software without a laptop](https://github.com/jensdenbraber/ProjectLars/issues/115)), so a contract change can leave the flashed firmware behind.
- **Checking `pi/`'s Mosquitto ACL and Zigbee2MQTT configuration against the contract** isn't named by [The protocol/ folder: format, and the Dashboard's protocol module](https://github.com/jensdenbraber/ProjectLars/issues/140) or [Mosquitto and Zigbee2MQTT configuration in pi/](https://github.com/jensdenbraber/ProjectLars/issues/143).
