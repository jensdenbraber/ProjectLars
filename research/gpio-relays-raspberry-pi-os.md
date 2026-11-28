# Driving relays from GPIO on Raspberry Pi OS

Research for [Driving relays from GPIO on Raspberry Pi OS](https://github.com/jensdenbraber/ProjectLars/issues/94), part of the map [Settings screen and pin service spec](https://github.com/jensdenbraber/ProjectLars/issues/93).

- **Checked:** 2026-11-28. Every fact links to its source. Inferences and things I couldn't confirm are marked as such.
- **Scope:** a long-running program on the Pi (a Raspberry Pi 4) switching relay outputs on header Pins for the water pump and the boiler. Sensors on Pins are out of scope.
- **Vocabulary:** Pi, Pin, Appliance, Panel and Settings as in `GLOSSARY.md`. A Pin is named the way the Pi names it (GPIO17). "Pin service" is the map's working name for the program still to be designed.

## TL;DR

1. **The interface to use is the GPIO character device (`/dev/gpiochip0`) through libgpiod v2** or a library built on it. sysfs GPIO is deprecated but still compiled into the Raspberry Pi kernels. Register-poking libraries (RPi.GPIO, pigpio, and .NET's default Pi 4 driver) bypass the kernel's ownership of Pins.
2. **Today's Raspberry Pi OS is Trixie** (Debian 13, kernel 6.18). Bookworm remains available as "Legacy" (kernel 6.12). On Trixie, pigpio is gone and libgpiod is 2.2.1. On Bookworm, Debian's libgpiod is the old 1.6.3 API.
3. **Python** is the best-supported language: official libgpiod v2 bindings and gpiozero, both in the image. **.NET** is fine with `System.Device.Gpio` if you explicitly choose its libgpiod driver. **Node/TypeScript** has only thin, small community libraries.
4. **All of them run as a non-root systemd service** when the service user is in the `gpio` group, which owns `/dev/gpiochip*` and `/dev/gpiomem*` on Raspberry Pi OS.
5. **Boot:** at power-on every Pin is an input with a default pull. GPIO0–8 are pulled **high** (GPIO2/3 hard, by 1.8 kΩ resistors on the board) and GPIO9–27 are pulled **low**. `config.txt` `gpio=` lines take effect only **"a few seconds"** after power-on. The first line of defence is therefore the hardware: pick Pins whose default pull is the relay's off level, and add an external pull resistor.
6. **Exit or crash:** the kernel always releases a crashed program's lines. **On Raspberry Pi kernels as shipped, a released output stays an output at its last level** (`persist_gpio_outputs` defaults to on), so a relay that was on stays on with nobody in control. `dtparam=strict_gpiod` in `config.txt` makes released Pins fall back to inputs, so the relay drops to whatever the pull gives it.
7. **Runtime re-mapping works without a reboot:** drive the old Pin to off, release it, then request the new one. Requests fail if the kernel or another process already uses the line. The Trixie kernel also refuses Pins muxed to I2C, SPI or UART.
8. **Never offer** GPIO0, GPIO1, GPIO2, GPIO3, GPIO14 and GPIO15 in Settings. **Prefer** GPIO17 and GPIO22–27 (low at boot, no function in the default config). Treat the rest as "only if that interface is unused".

---

## 1. Supported userspace interface and the status of the old ones

**The character device v2 is the interface to use.** The kernel's sysfs page says the sysfs API "is obsoleted by the GPIO Character Device Userspace API", that "new developments should use" it, and that sysfs "will be removed in the future" ([kernel sysfs doc](https://docs.kernel.org/userspace-api/gpio/sysfs.html)). The v1 chardev ABI is itself obsoleted by v2 ([kernel chardev v1 doc](https://docs.kernel.org/userspace-api/gpio/chardev_v1.html)). v2 was added in kernel 5.10 ([kernel chardev doc](https://docs.kernel.org/userspace-api/gpio/chardev.html)). The same page warns: "Do NOT abuse userspace APIs to control hardware that has proper kernel drivers."

**libgpiod is the reference userspace library for it.** Its docs say it "replaces the older, legacy GPIO sysfs interface" and that the chardev "guarantees all allocated resources are freed after closing the device file descriptor" ([libgpiod docs index](https://git.kernel.org/pub/scm/libs/libgpiod/libgpiod.git/tree/docs/index.rst), rendered at [libgpiod.readthedocs.io](https://libgpiod.readthedocs.io/en/master/)).
- Latest core release: v2.3.2. Latest Python bindings: v2.6.0 ([tags](https://git.kernel.org/pub/scm/libs/libgpiod/libgpiod.git/refs/tags)).
- v2.0 "breaks compatibility with the v1.6.x series" ([NEWS](https://git.kernel.org/pub/scm/libs/libgpiod/libgpiod.git/tree/NEWS)).
- v2.2 added a D-Bus daemon, `gpio-manager`, built for "state persistence after releasing the lines … (similarly to how the sysfs ABI works)" ([dbus.rst](https://git.kernel.org/pub/scm/libs/libgpiod/libgpiod.git/tree/docs/dbus.rst)). Debian Trixie doesn't package it: there's no such binary in the trixie arm64 index (`deb.debian.org/debian/dists/trixie/main/binary-arm64/Packages.xz`, checked 2026-11-28).

**Which Raspberry Pi OS is current:**

| | Current "Raspberry Pi OS" | "Legacy" image |
|---|---|---|
| Debian base | 13 Trixie | 12 Bookworm |
| Kernel | 6.18 (package `6.18.60-1+rpt1`) | 6.12 (package `6.12.115-1+rpt1`) |
| Image date | 6 Oct 2026 | 6 Oct 2026 |

Sources: [Raspberry Pi OS downloads](https://www.raspberrypi.com/software/operating-systems/), the [Trixie launch post](https://www.raspberrypi.com/news/trixie-the-new-version-of-raspberry-pi-os/), and the kernel packages in the [Raspberry Pi archive pool](http://archive.raspberrypi.com/debian/pool/main/l/linux/).

**Status per interface or library on Bookworm and Trixie:**

| Interface / library | How it reaches the hardware | Bookworm (legacy) | Trixie (current) | Notes |
|---|---|---|---|---|
| **Chardev + libgpiod** | `/dev/gpiochipN` | Debian ships libgpiod **1.6.3** (`libgpiod2`, `python3-libgpiod`, `gpiod`). This is the old v1.x API. Bookworm-backports has 2.1.3. ([packages.debian.org libgpiod2/bookworm](https://packages.debian.org/bookworm/libgpiod2), [sources.debian.org libgpiod](https://sources.debian.org/src/libgpiod/)) | Debian ships libgpiod **2.2.1** (`libgpiod3`, `python3-libgpiod`, `gpiod`) ([packages.debian.org libgpiod3/trixie](https://packages.debian.org/trixie/libgpiod3)) | `gpiod` tools and `python3-libgpiod` are in the default image on both ([pi-gen stage2 packages, master](https://github.com/RPi-Distro/pi-gen/blob/master/stage2/01-sys-tweaks/00-packages), [bookworm branch](https://github.com/RPi-Distro/pi-gen/blob/bookworm/stage2/01-sys-tweaks/00-packages)). |
| **sysfs** `/sys/class/gpio` | kernel gpiolib | Deprecated. Still built: `CONFIG_GPIO_SYSFS=y` in the Pi 4 kernel config ([rpi-6.12.y bcm2711_defconfig](https://github.com/raspberrypi/linux/blob/rpi-6.12.y/arch/arm64/configs/bcm2711_defconfig)) | Same ([rpi-6.18.y bcm2711_defconfig](https://github.com/raspberrypi/linux/blob/rpi-6.18.y/arch/arm64/configs/bcm2711_defconfig)). 6.18 adds `GPIO_SYSFS_LEGACY`, which defaults to y when sysfs is on ([Kconfig](https://github.com/raspberrypi/linux/blob/rpi-6.18.y/drivers/gpio/Kconfig)). | The Pi 4 GPIO driver now asks for a dynamic base (`.base = -1`, [driver](https://github.com/raspberrypi/linux/blob/rpi-6.18.y/drivers/pinctrl/bcm/pinctrl-bcm2835.c)). Dynamic bases start at 512 ([gpiolib.c](https://github.com/raspberrypi/linux/blob/rpi-6.18.y/drivers/gpio/gpiolib.c), `GPIO_DYNAMIC_BASE`). So the sysfs number for GPIO17 is no longer 17. The kernel doc says sysfs numbers "are not always stable". *Inference: likely 529, not checked on a running Pi.* |
| **RPi.GPIO** | registers through `/dev/gpiomem` (falls back to `/dev/mem`) ([c_gpio.c](https://sourceforge.net/p/raspberry-gpio-python/code/ci/default/tree/source/c_gpio.c)) | Debian has `python3-rpi.gpio` 0.7.1~a4, but the image ships **`python3-rpi-lgpio`** instead ([pi-gen bookworm](https://github.com/RPi-Distro/pi-gen/blob/bookworm/stage2/01-sys-tweaks/00-packages)) | Same: Debian `python3-rpi.gpio` 0.7.1~a4-1.2 exists; the image ships `python3-rpi-lgpio` 0.6 ([pi-gen master](https://github.com/RPi-Distro/pi-gen/blob/master/stage2/01-sys-tweaks/00-packages)) | Last release 0.7.1, Feb 2022 ([PyPI](https://pypi.org/project/RPi.GPIO/)). gpiozero lists it as "not Pi 5" ([gpiozero pins](https://gpiozero.readthedocs.io/en/latest/api_pins.html)). It still works on a Pi 4 but bypasses kernel ownership of Pins. |
| **rpi-lgpio** | chardev, via lgpio | in image | in image | Drop-in `RPi.GPIO` module "on top of kernels that only support the gpiochip device". It can't be installed alongside RPi.GPIO ([rpi-lgpio docs](https://rpi-lgpio.readthedocs.io/en/latest/)). |
| **lgpio** | chardev ("ALL GPIO are identified by their gpiochip line number", [lg README](https://github.com/joan2937/lg)) | `liblgpio1`, `python3-lgpio` 0.2.2 in the Raspberry Pi archive | same, 0.2.2 `+trixie` | gpiozero's first-choice pin factory ([gpiozero pins](https://gpiozero.readthedocs.io/en/latest/api_pins.html)). PyPI's last release is 0.2.2.0, Mar 2024 ([PyPI](https://pypi.org/project/lgpio/)). |
| **pigpio** | `/dev/mem` + DMA. The daemon must start as root: "requires sudo privileges to launch the library" ([pigpiod](https://abyz.me.uk/rpi/pigpio/pigpiod.html)) | `pigpio`, `pigpiod`, `python3-pigpio` 1.79 in the image ([pi-gen bookworm](https://github.com/RPi-Distro/pi-gen/blob/bookworm/stage2/01-sys-tweaks/00-packages)) | **Not packaged:** no `pigpio` or `pigpiod` in the Raspberry Pi trixie archive (`archive.raspberrypi.com/debian/dists/trixie/main/binary-arm64/Packages.gz`). Debian only has the client libraries (`python3-pigpio`, `libpigpiod-if*`). Users build v79 from source ([pigpio#632](https://github.com/joan2937/pigpio/issues/632)). | Last release v79, Mar 2021. Doesn't run on a Pi 5 ([pigpio#589](https://github.com/joan2937/pigpio/issues/589), still open). |

## 2. Maintained libraries per language, and running as a non-root service

### Permissions (all languages)

**Group ownership on Raspberry Pi OS.** The udev rules in `raspberrypi-sys-mods` give the `gpio` group read and write access to the GPIO character devices and the gpiomem device: `SUBSYSTEM=="*gpiomem*", GROUP="gpio", MODE="0660"` and `SUBSYSTEM=="gpio", GROUP="gpio", MODE="0660"`. They also chgrp `/sys/class/gpio` to `gpio`. The rules are identical on [Trixie](https://github.com/RPi-Distro/raspberrypi-sys-mods/blob/pios/trixie/usr/lib/udev/rules.d/99-com.rules) and [Bookworm](https://github.com/RPi-Distro/raspberrypi-sys-mods/blob/bookworm/etc.armhf/udev/rules.d/99-com.rules).

**Who is in the group.** "The primary user account in Raspberry Pi OS is a member of the `gpio` group by default"; others are added with `usermod -a -G gpio` ([Raspberry Pi docs, GPIO permissions](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html#gpio-permissions)).

**Running as a systemd service.** Run it as a dedicated user, with `User=` plus `SupplementaryGroups=gpio` ([systemd.exec](https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html#SupplementaryGroups=)) or with that user added to `gpio`. Root isn't needed for the chardev, sysfs or gpiomem libraries below. Only pigpio's daemon needs root.

**Kernel line names.** The Pi 4 device tree names the header lines on `gpiochip0` `"GPIO2"` … `"GPIO27"`; lines 0 and 1 are `"ID_SDA"` and `"ID_SCL"` ([bcm2711-rpi-4-b.dts](https://github.com/raspberrypi/linux/blob/rpi-6.18.y/arch/arm/boot/dts/broadcom/bcm2711-rpi-4-b.dts)). So a Pin as the glossary names it (GPIO17) can be requested by line name. The chip offsets equal the BCM numbers ([dotnet/iot libgpiod doc](https://github.com/dotnet/iot/blob/main/Documentation/gpio-linux-libgpiod.md)).

### Python

| Library | Interface | Maintained? | Notes |
|---|---|---|---|
| **`gpiod`** (official libgpiod bindings) | chardev v2 | Yes. v2.6.0, 2026-11-04 ([PyPI](https://pypi.org/project/gpiod/)) | The PyPI package vendors libgpiod ("independent from your system package") and ships aarch64 wheels for CPython 3.10–3.15. So it gives the v2 API on Bookworm too, inside a venv. Trixie's `python3-libgpiod` is 2.2.1 (v2 API). Bookworm's is 1.6.3 (v1 API, incompatible). |
| **gpiozero** | default factory order: lgpio → RPi.GPIO → pigpio → native ([pins doc](https://gpiozero.readthedocs.io/en/latest/api_pins.html)) | Yes. 2.0.1 in the image, 2.0.1.post3 on PyPI, 2026-07 ([PyPI](https://pypi.org/project/gpiozero/)) | The library Raspberry Pi's own docs teach ([Using GPIO from Python](https://www.raspberrypi.com/documentation/computers/os.html#use-gpio-from-python)). High level (`OutputDevice`, `active_high=`). On interpreter exit it closes devices from an `atexit` hook ([devices.py](https://github.com/gpiozero/gpiozero/blob/master/gpiozero/devices.py)), and the lgpio pin's `close()` re-claims the Pin as **input with no pull** ([lgpio.py](https://github.com/gpiozero/gpiozero/blob/master/gpiozero/pins/lgpio.py)). See section 4. |
| lgpio / rpi-lgpio | chardev | Low activity (see section 1) | Fine, but adds nothing over `gpiod` for a relay service. |
| RPi.GPIO, pigpio | registers / DMA | No (2022 / 2021) | Avoid: they bypass the kernel's ownership and release semantics. |

### .NET

**`System.Device.Gpio` (dotnet/iot) is maintained:** 4.2.0, 2026-03-26 ([NuGet](https://www.nuget.org/packages/System.Device.Gpio)); the repo was last pushed 2026-11-26.

**Watch the default driver on a Pi 4.** `GpioController` with no driver argument picks `RaspberryPi3Driver` on a Pi 4 ([GpioController.cs](https://github.com/dotnet/iot/blob/main/src/System.Device.Gpio/System/Device/Gpio/GpioController.cs), `GetBestDriverForBoardOnLinux`). That driver maps `/dev/gpiomem` and pokes registers ([RaspberryPi3LinuxDriver.cs](https://github.com/dotnet/iot/blob/main/src/System.Device.Gpio/System/Device/Gpio/Drivers/RaspberryPi3LinuxDriver.cs)), so the kernel doesn't know which Pins it uses, and its `ClosePin` doesn't touch the hardware.

**Pass `new LibGpiodDriver(...)` explicitly to get chardev semantics.** dotnet/iot supports libgpiod v1 (`LibGpiodDriverVersion.V1`, for Bookworm's 1.6.3 `libgpiod.so.2`) and v2 (`V2`, for Trixie's 2.2.1 `libgpiod.so.3`), and auto-detects which one is installed ([gpio-linux-libgpiod.md](https://github.com/dotnet/iot/blob/main/Documentation/gpio-linux-libgpiod.md)). With the V2 driver, `ClosePin` disposes the line request ([LibGpiodV2Driver.cs](https://github.com/dotnet/iot/blob/main/src/System.Device.Gpio/System/Device/Gpio/Drivers/LibGpiodV2Driver.cs)).

**Permissions:** both drivers work non-root for a `gpio` group member.

### Node / TypeScript

**There's no official binding, and every option is a small community project.** Versions and dates below are from the npm registry, checked 2026-11-28.

| Package | Interface | Status | Notes |
|---|---|---|---|
| [`node-libgpiod`](https://github.com/sombriks/node-libgpiod) | libgpiod **1.5/1.6 only** ("Linux libgpiod (version **1.5** or **1.6**)", README) | 0.6.0, 2026-01-02; 45 stars | Builds on Bookworm's libgpiod 1.6.3. **Won't build on Trixie**, which has only libgpiod 2.x. |
| [`opengpio`](https://www.npmjs.com/package/opengpio) | libgpiod **2.x** C++ bindings | 2.0.2, 2025-07-04; 10 stars | TypeScript API with Pi 4/5 board maps. Its README says to install libgpiod 2.x dev files from Debian sid or build from source. |
| [`@iiot2k/gpiox`](https://www.npmjs.com/package/@iiot2k/gpiox) | chardev v2 directly ("uses the gpio character devices interface (V2)") | 3.0.6, 2025-09-10 | "Works only on Raspberry Pi with 64bit OS". Ships `.d.ts`. No source repository is linked from npm. |
| [`onoff`](https://github.com/fivdi/onoff) | **sysfs** ("Internally onoff uses sysfs files located at /sys/class/gpio", README) | 6.0.3, 2021-04-26 | Uses the deprecated interface, and the global numbers moved to 512+ (section 1). |
| `rpio`, `pigpio` (npm), `rpi-gpio` | registers / pigpio / sysfs | last releases 2020–2021 | Unmaintained. |

**Another option: spawn the libgpiod tools.** `gpioset -i` ("set the lines then wait for additional set commands") holds lines for as long as the child process lives ([gpioset.c](https://git.kernel.org/pub/scm/libs/libgpiod/libgpiod.git/tree/tools/gpioset.c)). That's an option for Node, but the child process becomes part of the safety story.

**Bottom line for the language choice:** Python has first-party v2 bindings in the image. .NET has a maintained library with a v2 driver you must pick explicitly. Node needs a small third-party native module, and the right one depends on Bookworm vs Trixie.

## 3. Pin state from power-on until a program claims it

**Raspberry Pi's documented boot sequence for Pins** ([Device pins during boot sequence](https://www.raspberrypi.com/documentation/computers/configuration.html#device-pins-during-boot-sequence)):

1. Power-on: Pins default to inputs with default pulls.
2. Setting by the bootrom, then `bootcode.bin` (on a Pi 4, the EEPROM bootloader).
3. Setting by `dt-blob.bin`.
4. The `gpio` command in `config.txt`.
5. Additional firmware Pins (for example, UARTs).
6. Kernel and device tree.

> "On a soft reset, the same procedure applies, except for default pulls, which are only applied on a power-on reset. It might take a few seconds to run through the process. During this time, the GPIO pins might not be in the state expected by attached peripherals … you should do one of the following: Choose a GPIO pin that defaults to pulls as required by the peripheral on reset; Delay the peripheral's startup until the actions are completed; Add an appropriate pull-up/pull-down resistor."

### Power-on defaults on a Pi 4 (BCM2711)

**Every Pin starts as an input.** "All pins reset to normal GPIO input operation" ([BCM2711 peripherals datasheet](https://datasheets.raspberrypi.com/bcm2711/bcm2711-peripherals.pdf), §5.2 GPFSEL0). The default pulls come from the "Pull" column of Table 94, §5.3, "applied after a power down". Raspberry Pi's docs point to the BCM2835 datasheet for this. I read the BCM2711 one, which is the Pi 4's SoC.

| Pins | Default pull at power-on | Level an unconnected Pin reads |
|---|---|---|
| GPIO0–GPIO8 | **pull-up** | high |
| GPIO2, GPIO3 | plus a fixed **1.8 kΩ pull-up to 3.3 V on the board** ([Raspberry Pi docs, Inputs](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html#inputs)) | high, and strongly so: this can't be overridden in software |
| GPIO9–GPIO27 | **pull-down** | low |

The internal pull resistors on BCM2711 are **33–73 kΩ** ([Raspberry Pi docs, BCM2711 voltage specifications](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html#bcm2711-products)). They're weak: enough to define a floating input, not to override a relay module's own input circuit.

### What touches header Pins during boot (Pi 4)

**GPIO0/1 (HAT ID).** They're "switched to ALT0 (I2C-0) mode and probed for an EEPROM at boot time. These pins will revert to inputs once the probe sequence has completed." If a HAT EEPROM is found, its GPIO setup map is applied to the bank 0 Pins ([HAT design guide](https://github.com/raspberrypi/hats/blob/master/designguide.md)).

**GPIO14/15 (UART).**
- The master firmware blob for "Pi4 Model B" sets `pin@p14 { function = "uart0" … }` and `pin@p15 { function = "uart0" … }` ([dt-blob.dts, `pins_4b`](https://github.com/raspberrypi/firmware/blob/master/extra/dt-blob.dts)).
- The bootloader's `BOOT_UART=1` sends firmware debug output on GPIO14/15 (default 0) ([bootloader config](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html#BOOT_UART)).
- On a Pi 4 the primary UART (mini UART) is on GPIO14/15, and `enable_uart` defaults to 0 for a mini-UART primary ([UARTs](https://www.raspberrypi.com/documentation/computers/configuration.html#primary-and-secondary-uart)).

**Every other Pin (`dt-blob` default).** The same `pins_4b` block has `pin@default { termination = "pull_down"; startup_state = "inactive"; function = "input"; }`. The docs say `pin@default` holds "the default settings for anything not specifically named" ([dt-blob sections](https://www.raspberrypi.com/documentation/computers/configuration.html#change-the-default-pin-configuration)). Custom dt-blobs are deprecated.
- **Not confirmed:** whether the blob built into the Pi 4 firmware applies this to every unnamed header Pin. If it does, GPIO4–8 would switch from pull-up to pull-down partway through boot. The HAT design guide says pins keep their default pulls and "will require positive software configuration to change". Measure on Lars's Pi with `pinctrl get` ([pinctrl](https://github.com/raspberrypi/utils/tree/master/pinctrl)).

**GPIO3 (wake from halt).** The default Pi 4 bootloader config sets `WAKE_ON_GPIO=1`: after `halt`, the Pi waits until GPIO3 is shorted to ground ([WAKE_ON_GPIO](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html#WAKE_ON_GPIO)). On a Pi 4, halt runs through the bootloader, which checks `PM_RSTS` and enables a GPIO3 wake interrupt ([EEPROM boot flow](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html#eeprom-boot-flow)).

**The kernel** only configures header Pins that the device tree or an enabled overlay asks for. The default `config.txt` leaves I2C, I2S and SPI commented out (`#dtparam=i2c_arm=on`, `#dtparam=i2s=on`, `#dtparam=spi=on`) ([pi-gen config.txt](https://github.com/RPi-Distro/pi-gen/blob/master/stage1/00-boot-files/files/config.txt)).

### Can `config.txt` set a safe level before any program runs?

**Yes, but only after a delay.** `gpio=` sets "specific modes and values at boot time". Examples:
- `gpio=12=op,dh` makes GPIO12 an output driving high.
- `gpio=18,20=pu` sets a pull-up.
- Attributes: `ip`, `op`, `a0`–`a5`, `dh`, `dl`, `pu`, `pd`, `pn`/`np`.
- Lines respect `[…]` conditional filters, and later lines override earlier ones.

Source for all of these: [config.txt GPIO control](https://www.raspberrypi.com/documentation/computers/config_txt.html#gpio-control).

**Caveats from the same page:**
- "there is a delay of a few seconds between power being applied and the changes taking effect – longer if booting over the network or from a USB mass storage device."
- The lines "do not have any direct effect on the kernel" and "can be overridden by `pinctrl` entries in the Device Tree as well as utilities like `pinctrl`."

**So `gpio=` is a second layer, not the first.** For the first few seconds after power-on only the hardware defaults above apply. A relay module whose input turns the relay on at the Pin's default pull level **will switch on during boot**.

## 4. What happens to an output when the program exits or crashes

**The kernel side: release is guaranteed, the level afterwards is not.**
- libgpiod's `gpioset` help says: "When a process exits, any GPIO lines it has requested are automatically released. Once released, the state of a line may be modified by the kernel or another process." ([gpioset.c](https://git.kernel.org/pub/scm/libs/libgpiod/libgpiod.git/tree/tools/gpioset.c))
- The kernel chardev doc doesn't specify the state after release ([chardev](https://docs.kernel.org/userspace-api/gpio/chardev.html)). That state is up to the pin controller driver.

**The Pi 4 driver (`pinctrl-bcm2835`).** Its free hook `bcm2835_pmx_free` leaves an input alone. It leaves an **output** alone if `persist_gpio_outputs` is set; otherwise it switches the Pin to input ("disable by setting to GPIO_IN"). It doesn't touch the pull setting ([driver source, rpi-6.18.y](https://github.com/raspberrypi/linux/blob/rpi-6.18.y/drivers/pinctrl/bcm/pinctrl-bcm2835.c)).

| Kernel | `persist_gpio_outputs` default | A released output … |
|---|---|---|
| Mainline Linux | off ([upstream source](https://github.com/torvalds/linux/blob/master/drivers/pinctrl/bcm/pinctrl-bcm2835.c), [upstream commit](https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git/commit/?id=8ff05989b44e1a8f7d2bbe67320990ebc2fbb5e5)) | becomes an input. The pull decides the level. |
| **Raspberry Pi OS kernels (6.12 Bookworm, 6.18 Trixie)** | **on.** "Having accepted the upstream change to add the persist_gpio_outputs parameter, make it true by default" ([commit d61c12f](https://github.com/raspberrypi/linux/commit/d61c12f36d8d66cce1b03805d12921e79d300418)) | **stays an output at its last level.** |
| Raspberry Pi OS with `dtparam=strict_gpiod` | off. The dtparam adds `pinctrl_bcm2835.persist_gpio_outputs=n` to the kernel command line ([bcm270x-rpi.dtsi](https://github.com/raspberrypi/linux/blob/rpi-6.18.y/arch/arm/boot/dts/broadcom/bcm270x-rpi.dtsi)); "Return GPIOs to inputs when they are released" ([overlays README](https://github.com/raspberrypi/linux/blob/rpi-6.18.y/arch/arm/boot/dts/overlays/README)) | becomes an input. The pull decides the level. |

**Both shipped builds include the persist-by-default commit.** I checked that the commits named in the package changelogs contain it: `6.18.60-1+rpt1` is built from Linux commit `0b41724` and `6.12.115-1+rpt1` from `2569533` (changelogs in the [Raspberry Pi archive pool](http://archive.raspberrypi.com/debian/pool/main/l/linux/)). The parameter is read-only at runtime (mode 0444), so it's set at boot only.

**Raspberry Pi's own reasoning,** from the PR that added the switch ([raspberrypi/linux#6117](https://github.com/raspberrypi/linux/pull/6117)):

> "GPIOs should always be returned to being inputs when they are released so that, for example, a heater is switched off or a motor stops when the controlling application crashes. That is how the upstream pinctrl drivers work, but in the downstream RPi kernels this behaviour has been modified so that GPIO outputs remain as outputs with whatever drive they had, in order that changes from gpioset will persist."

**Per interface or library:**

| Interface / library | Clean exit | Crash, SIGKILL, or SIGTERM not handled by the program |
|---|---|---|
| chardev: libgpiod (C, Python `gpiod`), lgpio, rpi-lgpio, .NET `LibGpiodDriver`, Node chardev modules | lines released → kernel rule above | lines released by the kernel when the fd closes → kernel rule above. **Default Raspberry Pi OS: the relay keeps its state.** With `strict_gpiod`: input, so the pull decides. |
| gpiozero (lgpio factory) | `atexit` hook closes devices and re-claims each Pin as **input with no pull** ([lgpio.py](https://github.com/gpiozero/gpiozero/blob/master/gpiozero/pins/lgpio.py)), so the relay input floats | `atexit` doesn't run when "killed by a signal not handled by Python" ([Python atexit](https://docs.python.org/3/library/atexit.html)). systemd's default stop signal is SIGTERM, so a plain `systemctl stop` lands here too unless the program handles SIGTERM. → kernel rule |
| sysfs (`onoff`, shell scripts) | an exported line stays exported until someone writes `unexport` ([kernel sysfs doc](https://docs.kernel.org/userspace-api/gpio/sysfs.html)), so the level persists | same: the export belongs to the kernel, not the process. *Inference from the ABI; unexport then follows the kernel rule.* |
| register access: RPi.GPIO, .NET default `RaspberryPi3Driver`, pigpio, `pinctrl` | RPi.GPIO `cleanup()` returns used channels "back to inputs with no pull up/down" ([RPi.GPIO wiki](https://sourceforge.net/p/raspberry-gpio-python/wiki/BasicUsage/)). .NET `ClosePin` leaves the hardware as is ("If allowed by the driver, the state of the pin is not changed", [GpioController.cs](https://github.com/dotnet/iot/blob/main/src/System.Device.Gpio/System/Device/Gpio/GpioController.cs)) | nothing resets the registers, so **the output keeps its level** |

**After a reboot or halt,** Pins go through the boot sequence in section 3 again. A soft reset doesn't re-apply the default pulls ([boot sequence](https://www.raspberrypi.com/documentation/computers/configuration.html#device-pins-during-boot-sequence)), so a pull the pin service set survives a reboot. *Not confirmed: the Pin state while a Pi 4 sits halted.*

## 5. Releasing one Pin and claiming another at runtime

**It works without a reboot.** Line requests belong to a process and can be released and made at any time. The Python bindings show this as `request_lines()` and `release()` ([PyPI gpiod](https://pypi.org/project/gpiod/)); in C it's `gpiod_chip_request_lines` and `gpiod_line_request_release` ([gpiod.h](https://git.kernel.org/pub/scm/libs/libgpiod/libgpiod.git/tree/include/gpiod.h)).

**A new Pin needs a new request.** `gpiod_line_request_reconfigure_lines` changes settings of lines already in a request; "overrides for lines that have not been requested are silently ignored" ([gpiod.h](https://git.kernel.org/pub/scm/libs/libgpiod/libgpiod.git/tree/include/gpiod.h)).

**A request fails when the line is already in use.**
- libgpiod: "It may have been requested by another process or hogged by the kernel … can't be requested until released by the existing consumer" (`gpiod_line_info_is_used`, [gpiod.h](https://git.kernel.org/pub/scm/libs/libgpiod/libgpiod.git/tree/include/gpiod.h)).
- rpi-lgpio: sharing a Pin between two processes "is simply not permitted by the Linux gpiochip device", and kernel-reserved Pins "cannot be used" ([rpi-lgpio differences](https://rpi-lgpio.readthedocs.io/en/latest/differences.html)).
- The chardev reports this as `GPIO_V2_LINE_FLAG_USED` ([chardev](https://docs.kernel.org/userspace-api/gpio/chardev.html)). The pin service can query it before offering or applying a Pin.

**Pins muxed to a function (Trixie kernel only).** The rpi-6.18.y driver enables strict pinmux "so GPIO requests on function pins are rejected" ([commit 825dba6](https://github.com/raspberrypi/linux/commit/825dba6c63eeb40a62699d1f8a4aa3f02b0eaf49)). That commit is in the shipped `6.18.60` build. The rpi-6.12.y (Bookworm) driver has no strict flag.
- *Not tested:* whether a request on an I2C/SPI-muxed Pin succeeds on Bookworm and takes the Pin away from the interface.

**Mind the persist rule when switching.** On a default Raspberry Pi OS kernel, releasing the old Pin leaves it at its last level. The safe order is:
1. set the old Pin to off;
2. release it;
3. request the new Pin with its initial output value already off. libgpiod `LineSettings(direction=OUTPUT, output_value=…)` sets the level atomically with the request ([PyPI gpiod example](https://pypi.org/project/gpiod/)).

**Register-access libraries** can switch Pins at any time too, but nothing stops them from fighting the kernel or another process over a Pin.

## 6. Unsafe or reserved header Pins on a Pi 4

The physical pin numbers and functions below come from the Raspberry Pi docs pin table ([Pin functions](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html#gpio)). The pulls come from the BCM2711 datasheet. Overlay defaults are from the [overlays README](https://github.com/raspberrypi/linux/blob/rpi-6.18.y/arch/arm/boot/dts/overlays/README).

| Pin | Phys. | Power-on pull | Default use / conflicts | Verdict for Settings |
|---|---|---|---|---|
| GPIO0, GPIO1 | 27, 28 | up | HAT ID EEPROM. "The only allowed connections to the ID_ pins are an ID EEPROM plus 3.9K pull up resistors. Do not connect anything else" ([HAT design guide](https://github.com/raspberrypi/hats/blob/master/designguide.md)). Toggled at boot by the EEPROM probe. | **Never** |
| GPIO2, GPIO3 | 3, 5 | up + 1.8 kΩ on board | I2C1 (`dtparam=i2c_arm`). Always high at boot. GPIO3 is the wake-from-halt input (`WAKE_ON_GPIO=1` by default on Pi 4) and `gpio-shutdown`'s default. | **Never** |
| GPIO14, GPIO15 | 8, 10 | down | Primary UART: firmware sets `uart0` on them at boot (dt-blob); `BOOT_UART` output; serial console when `enable_uart=1`. | **Never** |
| GPIO4 | 7 | **up** | GPCLK0; 1-Wire (`w1-gpio`) default | Avoid: high at boot |
| GPIO5, GPIO6 | 29, 31 | **up** | none by default | Only for a relay board that is off when its input is high (section 7) |
| GPIO7, GPIO8 | 26, 24 | **up** | SPI0 CE1/CE0 | Avoid |
| GPIO9, 10, 11 | 21, 19, 23 | down | SPI0 MISO/MOSI/SCLK | Avoid if SPI is or may be enabled |
| GPIO12, GPIO13 | 32, 33 | down | PWM0/PWM1; `gpio-fan` default is 12 | Avoid unless known free |
| GPIO16 | 36 | down | SPI1 CE2 (only with an SPI1 overlay) | OK if SPI1 unused |
| GPIO17 | 11 | down | SPI1 CE1 (only with an SPI1 overlay) | **Preferred** |
| GPIO18–21 | 12, 35, 38, 40 | down | PCM/I2S, used by audio HATs (`dtparam=i2s`); GPIO18 also SPI1 CE0 | Avoid unless known free |
| GPIO22–25, GPIO27 | 15, 16, 18, 22, 13 | down | none by default; JTAG only with `enable_jtag_gpio=1` ([config.txt](https://www.raspberrypi.com/documentation/computers/config_txt.html#gpio-control)) | **Preferred** |
| GPIO26 | 37 | down | none by default; `gpio-poweroff` default if that overlay is enabled | **Preferred** |

**Touchscreens.** Raspberry Pi's own Touch Display and Touch Display 2 take video and touch over the DSI ribbon and use the header only for **5 V and GND**. On Touch Display 2 that's pin 2 and pin 6 ([Touch Display 2](https://www.raspberrypi.com/documentation/accessories/touch-display-2.html), [Touch Display](https://www.raspberrypi.com/documentation/accessories/display.html)).
- *Not confirmed:* which Panel Lars has. HAT-style touchscreens commonly use SPI and extra Pins; check the actual model.

**The list in Settings should be an allowlist, filtered at runtime** by asking the kernel which lines are already used (section 5).

## 7. Relay boards: active-high vs active-low, and 3.3 V logic

**What the Pi side guarantees (Pi 4).**
- Pins are 3.3 V and "aren't 5 V tolerant … Never apply 5 V directly to a GPIO pin".
- A Pin "can supply up to 16 mA", and all Pins together 50 mA ([Inputs/Outputs](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html#outputs)).
- BCM2711 levels: V<sub>OH</sub> ≥ 2.6 V at 4 mA (default drive strength), V<sub>IH</sub> ≥ 2.0 V, V<sub>IL</sub> ≤ 0.8 V ([BCM2711 voltage specifications](https://www.raspberrypi.com/documentation/computers/raspberry-pi.html#bcm2711-products)).

**A relay coil can't hang directly off a Pin.** A common 5 V relay, the Songle SRD-05VDC-SL-C, has a 70 Ω coil (≈71 mA, 360 mW), and its must-operate voltage is 75 % of rated, i.e. 3.75 V. *Distributor listing, lower trust: [LCSC C35449](https://www.lcsc.com/product-detail/C35449.html).* So relay modules contain a driver stage (transistor and/or optocoupler) fed from 5 V. The Pi only drives that stage's input.

**Polarity is a property of the module's input stage**: "high-level trigger" (input high = relay on) or "low-level trigger" (input low = relay on). Three things decide safety, and none is documented generically by a primary source, so check them on the actual board:
1. **Off level vs the Pin's boot pull.** For a high-level-trigger board, use a Pin pulled low at power-on (GPIO9–27), and add a pull-down on the input. For a low-level-trigger board, the input must sit high or floating-high while the Pi boots. The Pi's 33–73 kΩ pull-down on GPIO9–27 *probably* won't sink enough current to light an opto LED. Measure that. A pull-up Pin (GPIO5/6) or an external pull-up to 3.3 V avoids the question.
2. **Does 3.3 V switch it fully off and on?** Low-level-trigger opto modules often tie the input through the opto LED to the module's 5 V VCC. A 3.3 V "high" may leave current flowing, so the relay doesn't release. Look for boards rated for 3.3 V logic, power the input side from 3.3 V (many boards separate VCC and JD-VCC with a jumper), or add a transistor stage. *Engineering guidance, not from a primary source.*
3. **Voltage on the input with the Pi disconnected.** If the module pulls its input up to 5 V, that 5 V reaches a Pi Pin whenever the Pin is an input: at boot, and after a release under `strict_gpiod`. Measure it before connecting. Above 3.3 V the board needs level shifting.

**Software can hide polarity, the hardware can't.** libgpiod has a per-line active-low flag (`gpioset -l, --active-low`, [gpioset.c](https://git.kernel.org/pub/scm/libs/libgpiod/libgpiod.git/tree/tools/gpioset.c); `active_low` in line settings), and gpiozero has `active_high=False`. So the pin service can work in "on/off" terms. But boot and release states are physical: the polarity must be known to pick Pins and write `config.txt` lines.

---

## What this means for the pin service

**Boot: keep relays off before any software runs.**
- Safety in the first seconds rests on hardware: Pins whose power-on pull equals the relay's off level, plus an external pull resistor on each relay input. That's Raspberry Pi's own advice (section 3).
- For a high-level-trigger board that means the GPIO17/22–27 group.
- As a second layer, add `gpio=` lines in `/boot/firmware/config.txt` for **every Pin in the allowlist**, not just the mapped ones: `op,dl` for a high-level-trigger board, `op,dh` for a low-level-trigger board. Then a mapping change never needs a `config.txt` edit, which would need root, and the off level is held from a few seconds after power-on until the pin service claims the Pin.
- When claiming, request each Pin as an output with its initial value already off, so there's no glitch.
- Verify once on Lars: power-cycle while watching the relays, and check `pinctrl get` after boot.

**Exit and crash: on stock Raspberry Pi OS, a relay keeps its last state.**
- When the pin service exits or crashes, a relay that was on (boiler, pump) **stays on with no one in control**.
- To fail safe, add `dtparam=strict_gpiod` to `config.txt`. Released Pins then become inputs, and the boot pull plus the external resistor switch the relay off.
- The cost: every restart or update of the pin service briefly drops both Appliances. The service should restore the wanted state when it starts again, for example via systemd `Restart=`.
- Use a chardev library. Avoid register-access drivers: RPi.GPIO, pigpio, and .NET's default `RaspberryPi3Driver`. A crash leaves their outputs driven, and the kernel can't see which Pins they own.
- If Python and gpiozero are chosen, note that a clean exit floats the Pins (input, no pull) while SIGTERM or SIGKILL leaves them driven. Either way the external pull resistor decides the off state.
- *Suggestion, not researched:* a hung process (as opposed to a crash) keeps its lines; a systemd watchdog would cover that.

**Re-claiming Pins at runtime: no reboot needed.**
- On a mapping change: set the old Pin off, release it, then request the new Pin with initial value off.
- Expect the request to fail ("busy") for lines used by the kernel (enabled overlays or interfaces, hogs) or by another process.
- The Trixie kernel also rejects Pins muxed to I2C, SPI or UART. On Bookworm the pin service must enforce that itself.
- Check the line's "used" flag before applying a mapping, and report a failure back to Settings rather than half-applying it.

**Pins never to offer in Settings.**
- **Never:** GPIO0, GPIO1 (HAT ID), GPIO2, GPIO3 (I2C1, high at boot, GPIO3 wakes from halt) and GPIO14, GPIO15 (UART).
- **Default allowlist:** GPIO17, GPIO22, GPIO23, GPIO24, GPIO25, GPIO26, GPIO27.
- **Add only when the matching interface is unused:** GPIO16, GPIO12/13, GPIO18–21, GPIO9–11.
- **GPIO4–8** are high at boot. They suit only a low-level-trigger board.
- Filter the allowlist at runtime by the kernel's "used" flag.
- Name Pins as the kernel does (`GPIO17`), which matches the glossary.

**Language.** Python is the lowest-risk choice: the official `gpiod` v2 bindings are in the Trixie image and on PyPI with wheels, and `gpiozero` is preinstalled. .NET works if `LibGpiodDriver` is chosen explicitly. Node/TypeScript works only through a small third-party native module, and which one depends on Bookworm vs Trixie.

## Open gaps (not confirmed)

1. **Firmware `pin@default` on a Pi 4:** does the built-in firmware blob set every unnamed header Pin to input with pull-down? If so, GPIO4–8 flip from pull-up to pull-down partway through boot. The source blob says so; the HAT guide implies the opposite. Measure with `pinctrl get`.
2. **Real timings on Lars's Pi:** how long each boot stage takes before `gpio=` applies ("a few seconds" per the docs).
3. **Pin state while the Pi 4 is halted,** and through the reboot window. Not documented.
4. **Lars's actual hardware:** which relay board (polarity, input circuit, 3.3 V compatibility, voltage on its inputs), whether a HAT with an ID EEPROM is fitted, which Panel model and what header Pins it uses. This needs the wiring survey; nothing in source says what's on the Pins today.
5. **Bookworm vs Trixie on Lars's Pi:** decides the libgpiod version (1.6.3 vs 2.2.1) and whether strict pinmux is in the kernel.
6. **Bookworm 6.12 without strict pinmux:** does requesting an I2C/SPI-muxed Pin succeed and take it from the interface? Not tested.
7. **Node libraries:** health judged from npm and GitHub metadata only. `@iiot2k/gpiox` links no source repository.
8. **pigpio's exit behaviour:** not checked. It isn't packaged for Trixie, so it's out of the running anyway.
9. **Relay module circuits:** no primary source covers generic "low/high-level trigger" boards. The relay coil figures come from a distributor listing.
