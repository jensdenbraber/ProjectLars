---
status: accepted
---

# All of Lars's software lives in one repo

Everything that runs in Lars is kept in ProjectLars: the Dashboard in `dashboard/`, the firmware in `firmware/`, the Pi's image and its pushed configuration in `pi/`, the pin service in `pin-service/`, the Panel's backlight program in `backlight/`, and the MQTT contract between them in `protocol/`. `ProjectLars.Devices` and `ProjectLars.OS` are archived. The Fresh water level sketch comes back from ProjectLars's own history rather than being imported from `ProjectLars.Devices`.

A reader may wonder why a TypeScript web app, ESP8266 firmware, Python programs and an OS image share one repo. There are three reasons. First, what reaches the Pi is always one whole commit: a push or an image carries the Dashboard, the pin service, the backlight program and the configuration together, and every piece's version is that commit's `git describe`. Separate repos would need a version each, and a way to combine them into one release. Second, the contract in `protocol/` binds all three languages. A change to it and to its readers lands in one pull request, and CI checks every side against the same fixtures. Third, the other two repos held little. `ProjectLars.Devices` was a copy of ProjectLars's own `EmbeddedDevices/` history plus six small commits, and `ProjectLars.OS` held only a README.

## Considered options

- **Keeping three repos** (the Dashboard here, firmware in `ProjectLars.Devices`, the image in `ProjectLars.OS`): see above.
- **Importing `ProjectLars.Devices` with its history:** it adds nothing to the sketch. None of the import methods tried kept both `git log --follow` and `git blame` reaching 2021, which a restore with the pre-deletion commit as a second parent does.

## Consequences

- One repo-wide series of tags (`vYYYY.M.N`, made by hand on `dev` commits) and no GitHub Releases. A folder's version moves whenever any folder changes.
- CI is one workflow per folder, filtered to the paths it reads, and no check is required on `dev`. A required check that a path filter skips would stay pending and block the merge.
- A root `.gitattributes` forces LF line endings across the repo. pi-gen silently skips a stage script with CRLF endings.
- A new firmware sketch or Pi program (Gray water, the History service) joins as a folder, with no new decision.
- `GLOSSARY.md` covers all of Lars, not only the Dashboard.

Decided while charting [One repo and a Pi image for Lars's software](https://github.com/jensdenbraber/ProjectLars/issues/129), with [Bringing the firmware into firmware/: restore or import](https://github.com/jensdenbraber/ProjectLars/issues/144) and [The protocol/ folder: format, and the Dashboard's protocol module](https://github.com/jensdenbraber/ProjectLars/issues/140).
