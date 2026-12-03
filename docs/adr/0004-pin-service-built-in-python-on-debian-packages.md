---
status: accepted
---

# The pin service is our own Python program, on Debian's own packages

The pin service is the program on the Pi that keeps the Pin mapping and drives the Pins the water pump and the boiler are wired to. We write it ourselves, in Python 3, using only what Debian trixie packages for it: the official gpiod v2 bindings (`python3-libgpiod`), `python3-paho-mqtt` and the standard library. Nothing is pip-installed on the Pi, and there is no venv. Its tests run against the same apt packages, in a Debian trixie distro on the laptop and a `debian:trixie` container in CI.

A reader may wonder why Lars has Python next to a TypeScript Dashboard, and why an existing GPIO-to-MQTT bridge wasn't used. No bridge fits. mqtt-io, the closest, reads its Pins from a YAML file at start, so a mapping change chosen in Settings would mean rewriting that file and restarting it, and every restart switches every relay off for a moment. Its outputs are on/off only, so the boiler's three Positions and today's command topics would need translating somewhere else. It also can't report when an Appliance last changed. Node-RED could do all of this, but only as a flow we'd write ourselves. Among the languages we'd build in, Python has the strongest GPIO support on Raspberry Pi OS. Node has only small community native add-ons for libgpiod v2. .NET is well supported, but it would add a runtime to the image and a third language to the repo. Taking every library from Debian means the image needs no pinned downloads for the pin service, and the tests use exactly the versions the Pi runs.

## Considered options

- **mqtt-io with a wrapper that owns the mapping:** see above.
- **TypeScript on Node:** the Dashboard's language, and it could run inside the simulated Lars with a fake GPIO. But its GPIO libraries are the weakest, and it would depend on the Node.js pinned for Zigbee2MQTT.
- **.NET with `System.Device.Gpio`:** well maintained, but a runtime and a language that nothing else in Lars uses.
- **gpiozero instead of gpiod:** preinstalled and friendlier, but it doesn't show which Pins the kernel already has in use, and it decides for itself what happens to the Pins when it exits.

## Consequences

- A new or newer library means a new image, since apt never runs on the Pi. Library versions follow Debian trixie, not PyPI, and Dependabot can't track them.
- The simulated Lars (Node) can't run the pin service in-process. It starts it as a separate program, or imitates it.
- The pin service's code is checked by Python tools (pytest, ruff, mypy `--strict`), not by the Dashboard's toolchain.

Decided in [The pin service: build or reuse, runtime and storage](https://github.com/jensdenbraber/ProjectLars/issues/100).
