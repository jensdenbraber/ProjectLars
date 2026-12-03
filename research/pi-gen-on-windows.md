# Building a pi-gen image under Docker on Windows

Research for [Building a pi-gen image under Docker on Windows](https://github.com/jensdenbraber/ProjectLars/issues/145), on the map [One repo and a Pi image for Lars's software](https://github.com/jensdenbraber/ProjectLars/issues/129). It builds on [research/pi-gen-image.md](https://github.com/jensdenbraber/ProjectLars/blob/research/pi-gen-image/research/pi-gen-image.md) from [Building a Raspberry Pi OS image with pi-gen](https://github.com/jensdenbraber/ProjectLars/issues/130), and feeds [Trial pi-gen build on the laptop](https://github.com/jensdenbraber/ProjectLars/issues/146). **It decides nothing.**

**Checked:** 2026-12-03. Versions, dates and line numbers are as of that day. Code links point at fixed commits or tags.

**Method:**

- Read pi-gen's `build-docker.sh`, `Dockerfile`, `build.sh`, export scripts and README on the `arm64` branch at `ac7da68`, the same commit as the earlier research. Read its issues and pull requests about Docker, WSL, Windows, loop devices and binfmt.
- Read the WSL 2 kernel configuration (5.15.167.4, the one on the laptop, and 6.18.64.1, the newest), WSL's own source and help text (release 3.0.5), and Microsoft's docs for WSL, Hyper-V, `diskpart` and `Optimize-VHD`.
- Read Docker's docs and BuildKit's file-mode code.
- **Build times come from public logs read through the GitHub API:** two desktop builds in TILTpi-v3's CI, pi-gen-action's CI (from the earlier research), and one build log a WSL 2 user posted.
- **On the laptop, read versions and sizes only:** `wsl --version`, `wsl -l -v`, free disk, file sizes, Docker Desktop's settings file, `git config`. Docker Desktop was not started, no container ran, nothing was built or changed.
- **No pi-gen build was run.** Anything not read in a source is marked _inference_.

**Sources (shorthand used below):**

| Shorthand | Source |
|---|---|
| **PG** | pi-gen, branch `arm64` @ [`ac7da68`](https://github.com/RPi-Distro/pi-gen/tree/ac7da68984dee90bee0e581a3dd2af067ec824bd) (2026-11-30, still the branch head on 2026-12-03) |
| **K515** | WSL 2 kernel config, tag [`linux-msft-wsl-5.15.167.4`](https://github.com/microsoft/WSL2-Linux-Kernel/blob/linux-msft-wsl-5.15.167.4/arch/x86/configs/config-wsl) (the laptop's kernel) |
| **K618** | WSL 2 kernel config, tag [`linux-msft-wsl-6.18.64.1`](https://github.com/microsoft/WSL2-Linux-Kernel/blob/linux-msft-wsl-6.18.64.1/arch/x86/configs/config-wsl) (newest, 2026-11-23) |
| **WSL** | `microsoft/WSL` release [3.0.5](https://github.com/microsoft/WSL/releases/tag/3.0.5) @ [`e7ef9a8`](https://github.com/microsoft/WSL/tree/e7ef9a88db1e5e5745ed93bdce3eb9d8ee5f8aee) (2026-11-03) |
| **MSW** | Microsoft's WSL docs: [Comparing WSL versions](https://learn.microsoft.com/en-us/windows/wsl/compare-versions), [Install](https://learn.microsoft.com/en-us/windows/wsl/install), [Basic commands](https://learn.microsoft.com/en-us/windows/wsl/basic-commands), [Advanced settings](https://learn.microsoft.com/en-us/windows/wsl/wsl-config), [Disk space](https://learn.microsoft.com/en-us/windows/wsl/disk-space) |
| **DD** | Docker's docs: [WSL 2 backend](https://docs.docker.com/desktop/features/wsl/), [Custom kernels on WSL](https://docs.docker.com/desktop/features/wsl/custom-kernels/), [Settings](https://docs.docker.com/desktop/settings-and-maintenance/settings/), [Troubleshoot topics](https://docs.docker.com/desktop/troubleshoot-and-support/troubleshoot/topics/), [Multi-platform builds](https://docs.docker.com/build/building/multi-platform/), [`docker run --privileged`](https://docs.docker.com/reference/cli/docker/container/run/) |
| **TILT** | `baronbrew/TILTpi-v3` CI: runs [45094357897](https://github.com/baronbrew/TILTpi-v3/actions/runs/45094357897) (2026-11-23) and [44985269132](https://github.com/baronbrew/TILTpi-v3/actions/runs/44985269132) (2026-11-22) |
| **PIFEX** | [`voidstarsec/pifex-sw` issue 3](https://github.com/voidstarsec/pifex-sw/issues/3) (2025-05-05) and its [build log](https://pastebin.com/LApaJRAN) |

---

## Answer in brief

- **Docker Desktop: probably works, but no one has published it working.** No report of pi-gen's `build-docker.sh` under Docker Desktop on Windows was found, good or bad. pi-gen's maintainers support only native trixie builds, and one of them says they don't "use or look after the docker files".
- **On paper, everything it needs is there.**
  - Docker Desktop's WSL 2 engine runs on Microsoft's WSL 2 kernel. That kernel has loop devices, `binfmt_misc`, ext4, vfat and MBR partitions built in, in both the laptop's 5.15.167.4 and the newest 6.18.
  - Docker Desktop allows privileged containers and ships its own QEMU.
  - `build-docker.sh` creates missing loop device nodes itself. It brings its own static `qemu-aarch64` when the host's doesn't work inside a chroot.
  - _Inference:_ the export step should work. Only a trial can show it.
- **What's known to break is on the Windows side:**
  - CRLF line endings. Git on this laptop has `core.autocrlf=true`, and neither pi-gen nor this repo has a `.gitattributes`.
  - Missing execute bits. pi-gen silently skips a `NN-run.sh` or `prerun.sh` that isn't executable.
  - Git Bash rewriting the `--volume` path.
  - A work folder on NTFS. In Docker the work folder is a Docker volume, so this one doesn't apply.
- **Where to run it from:** `build-docker.sh` is a bash script.
  - From a WSL 2 distro with Docker Desktop's WSL integration: the standard setup.
  - From Git Bash: possible, with an LF checkout and `MSYS_NO_PATHCONV=1` (_inference_).
  - **Not from the WSL 1 Ubuntu:** Docker Desktop's integration needs WSL 2.
- **Other routes on the same laptop:**
  - pi-gen's `build.sh` run natively in a WSL 2 Debian trixie distro, with the work folder inside the distro, not on `/mnt/c`. A WSL 2 user got this working after moving off NTFS.
  - A Hyper-V Debian VM also works on Windows 11 Pro, but adds a whole VM.
- **Disk.** _Inference from pi-gen's code and measured image sizes:_
  - A desktop-sized build (stages 0–4 plus a stage like Lars's) peaks at **about 25–30 GB**. A Lite-sized one peaks at about 10 GB.
  - Under Docker this lands in Docker Desktop's data disk (`docker_data.vhdx`, 40.7 GB now). A native build puts it in the distro's `ext4.vhdx`. Both files grow and never shrink by themselves.
  - **21 GB free is too little for a desktop build** unless space inside the 40.7 GB Docker disk is reused, or freed and compacted first.
- **Time.** Measured on GitHub's 4-CPU x64 runners, with qemu:
  - A trixie desktop image (stages 0–4 plus a small stage with Chromium, Firefox and Node.js) took **48 minutes** of pi-gen time uncompressed, **56 minutes** with xz.
  - Lite-sized builds took 24–63 minutes.
  - One WSL 2 user's x86 PC did stages 0–2 in 22 minutes (2025, Bookworm).
  - _Inference:_ the laptop lands in the same range, roughly 45–90 minutes for a desktop image.
- **WSL 1 Ubuntu: no route needs it converted.**
  - Every Linux route needs *a* WSL 2 distro, but a new one, for example Debian, can sit next to the WSL 1 Ubuntu.
  - Converting is one command, `wsl --set-version Ubuntu 2`. It streams the files into a new disk image; the distro holds 1.8 GB.
  - That Ubuntu is 22.04 with QEMU 6.2. pi-gen's maintainers blame old QEMU for many emulated-build failures.

---

## 1. Does `build-docker.sh` work under Docker Desktop on Windows?

### What `build-docker.sh` does

| Fact | Source |
|---|---|
| Builds an image `FROM debian:trixie` with pi-gen's tools, including Debian's `qemu-user`. Copies the whole pi-gen folder into it (`COPY . /pi-gen/`). Declares `/pi-gen/work` and `/pi-gen/deploy` as volumes | PG [`Dockerfile`](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/Dockerfile#L1-L16), [`build-docker.sh` L85](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build-docker.sh#L85) |
| Runs `build.sh` in a `--privileged` container named `pigen_work`. Only the config file is mounted | PG [`build-docker.sh` L98–L124](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build-docker.sh#L98-L124) |
| **binfmt:** probes arm64 inside an empty chroot. If the host's handler fails there, it registers the image's own `qemu-aarch64` with the `F` flag for the build and removes it at exit | PG [`build-docker.sh` L107–L119](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build-docker.sh#L107-L119) |
| That probe came in [pull request 933](https://github.com/RPi-Distro/pi-gen/pull/933) (merged 2026-09-16). It fixed a Docker build that failed because the host's registration didn't work in chroots ([issue 931](https://github.com/RPi-Distro/pi-gen/issues/931)) | linked |
| **Loop devices:** before `losetup`, `ensure_next_loopdev` creates the next `/dev/loopN` with `mknod` if the container lacks it. `ensure_loopdev_partitions` creates the partition nodes from `lsblk` | PG [`scripts/common` L116–L138](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/scripts/common#L116-L138), [`export-image/prerun.sh` L40–L55](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/export-image/prerun.sh#L40-L55) |
| Those were added for containers that don't see new loop devices in their `/dev` ([issue 482](https://github.com/RPi-Distro/pi-gen/issues/482); pull requests [483](https://github.com/RPi-Distro/pi-gen/pull/483), 2023, and [741](https://github.com/RPi-Distro/pi-gen/pull/741), 2024). "This works when the container has the `--privileged` flag" | linked |
| `--privileged` "Grants access to all host devices" and "Makes `/sys` read-write" | DD `docker run` |
| Afterwards: `docker cp … /pi-gen/deploy - \| tar -xf -` into the **current folder**, then `docker rm -v pigen_work` unless `PRESERVE_CONTAINER=1` | PG [`build-docker.sh` L126–L138](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build-docker.sh#L126-L138) |
| Records `git rev-parse HEAD` on the host before starting | PG [`build-docker.sh` L67](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build-docker.sh#L67) |
| Maintainer: "I don't use or look after the docker files … The official images are built in docker, but not using the docker files from this repo." (2024) | [pi-gen issue 769](https://github.com/RPi-Distro/pi-gen/issues/769) |
| Maintainer: "the supported use case - trixie (host and guest) builds on native hardware" (2026) | [pi-gen issue 915](https://github.com/RPi-Distro/pi-gen/issues/915) |

### What Docker Desktop on Windows provides

| Fact | Source |
|---|---|
| The WSL 2 engine needs "At a minimum WSL version 2.1.5". "Windows Subsystem for Linux (WSL) 2 is a full Linux kernel built by Microsoft." Data is stored under `%LOCALAPPDATA%\Docker\wsl` | DD WSL 2 backend |
| Docker Desktop "depends on several kernel features built into the default WSL 2 Linux kernel distributed by Microsoft". Custom kernels are "not officially supported" | DD Custom kernels |
| **The laptop's kernel (5.15.167.4):** `CONFIG_BLK_DEV_LOOP=y` (8 devices at boot), `CONFIG_BINFMT_MISC=y`, `CONFIG_EXT4_FS=y`, `CONFIG_VFAT_FS=y`, `CONFIG_MSDOS_PARTITION=y` | K515 [L796](https://github.com/microsoft/WSL2-Linux-Kernel/blob/linux-msft-wsl-5.15.167.4/arch/x86/configs/config-wsl#L796), [L853](https://github.com/microsoft/WSL2-Linux-Kernel/blob/linux-msft-wsl-5.15.167.4/arch/x86/configs/config-wsl#L853), [L1684–L1685](https://github.com/microsoft/WSL2-Linux-Kernel/blob/linux-msft-wsl-5.15.167.4/arch/x86/configs/config-wsl#L1684-L1685), [L3230](https://github.com/microsoft/WSL2-Linux-Kernel/blob/linux-msft-wsl-5.15.167.4/arch/x86/configs/config-wsl#L3230), [L3315–L3317](https://github.com/microsoft/WSL2-Linux-Kernel/blob/linux-msft-wsl-5.15.167.4/arch/x86/configs/config-wsl#L3315-L3317) |
| **The newest kernel (6.18.64.1):** the same five, all built in | K618 [L1012](https://github.com/microsoft/WSL2-Linux-Kernel/blob/linux-msft-wsl-6.18.64.1/arch/x86/configs/config-wsl#L1012), [L1066](https://github.com/microsoft/WSL2-Linux-Kernel/blob/linux-msft-wsl-6.18.64.1/arch/x86/configs/config-wsl#L1066), [L2206–L2207](https://github.com/microsoft/WSL2-Linux-Kernel/blob/linux-msft-wsl-6.18.64.1/arch/x86/configs/config-wsl#L2206-L2207), [L6334](https://github.com/microsoft/WSL2-Linux-Kernel/blob/linux-msft-wsl-6.18.64.1/arch/x86/configs/config-wsl#L6334), [L6429–L6431](https://github.com/microsoft/WSL2-Linux-Kernel/blob/linux-msft-wsl-6.18.64.1/arch/x86/configs/config-wsl#L6429-L6431) |
| "Docker Desktop supports running and building multi-platform images under emulation by default", using "the QEMU that's bundled within the Docker Desktop VM". Docker doesn't say which version, or which flags its handlers have | DD Multi-platform |
| Memory and CPU: "In WSL 2 mode, configure memory, CPU, and swap limits on the WSL 2 utility VM." The WSL 2 VM gets "50% of total memory on Windows" and swap of "25% of memory size" by default | DD Settings; MSW Advanced settings |
| WSL 2 "runs Linux distributions as isolated containers inside the managed VM". `.wslconfig` applies "across all installed distributions running on WSL" | MSW Comparing versions, Advanced settings |

- _Inference:_ all WSL 2 distros and Docker Desktop share one kernel, so `binfmt_misc` registrations are shared too. Whichever `qemu-aarch64` handler was registered last, by Docker Desktop or by a distro, is the one pi-gen's probe tests and, if it works, uses.

### What's known to break, and whether it applies

| Problem | Evidence | Under Docker Desktop on Windows |
|---|---|---|
| **Loop devices missing at export** | Old Docker reports ([issue 257](https://github.com/RPi-Distro/pi-gen/issues/257), [issue 320](https://github.com/RPi-Distro/pi-gen/issues/320), both 2019) predate the `mknod` fixes above | _Inference:_ should work. The kernel has loop devices and the container is privileged. **Not verified anywhere.** |
| **binfmt not working in a chroot** | [Issue 931](https://github.com/RPi-Distro/pi-gen/issues/931), fixed by [pull request 933](https://github.com/RPi-Distro/pi-gen/pull/933) | Covered by the probe and fallback |
| **Old QEMU** | Maintainers point to old QEMU for emulated failures ([issue 578](https://github.com/RPi-Distro/pi-gen/issues/578), [issue 804](https://github.com/RPi-Distro/pi-gen/issues/804)). In issue 804 a 2025 comment reports "a similar issue" with `build-docker.sh` "under WSL (Ubuntu 24.10)": QEMU out of memory in `export-image/02-set-sources`. [Issue 893](https://github.com/RPi-Distro/pi-gen/issues/893) (open) has a fresh `arm64` clone failing in stage 0 under `build-docker.sh`, host not stated | _Inference:_ pi-gen's own fallback is Debian trixie's QEMU 10.0. If an older host handler passes the probe, that one is used instead |
| **CRLF line endings** | "Docker containers expect Unix-style line `\n` endings, not Windows style: `\r\n`." pi-gen has no `.gitattributes`. This repo has none either | Applies to a checkout made on Windows. The laptop's Git has `core.autocrlf=true` (system and global), so a Windows clone gets CRLF scripts ([git: `core.autocrlf`](https://git-scm.com/docs/git-config#Documentation/git-config.txt-coreautocrlf)). Fix: clone inside WSL, or with `-c core.autocrlf=false` |
| **Execute bits** | `build.sh` runs `NN-run.sh` and `prerun.sh` only if they're executable, and **skips them without a word** otherwise (PG [`build.sh` L67](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build.sh#L67), [L107](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build.sh#L107)) | This repo's clone has `core.filemode=false`, so Git ignores execute bits in the working tree ([git: `core.fileMode`](https://git-scm.com/docs/git-config#Documentation/git-config.txt-corefileMode)). A stage script made on Windows needs `git add --chmod=+x` ([git-add](https://git-scm.com/docs/git-add#Documentation/git-add.txt---chmod-x)) |
| **File modes from a Windows build context** | BuildKit, which reads the build context, does this on Windows: "Add the x bit: make everything +x from windows" | Run from Git Bash, every file copied into pi-gen's image becomes mode 0755. Scripts then run, but a stage that copies whole folders carries 0755 files into the Pi image unless it sets modes (`install -m`) ([fsutil `stat.go` L43–L50](https://github.com/tonistiigi/fsutil/blob/e075fd9305eb35e7029b1b4082ec95bb8b083c3a/stat.go#L43-L50)) |
| **Git Bash path conversion** | Git Bash rewrites path arguments, which can break volume paths. Docker's workaround: `MSYS_NO_PATHCONV=1` | Applies to `--volume "${CONFIG_FILE}":/config:ro` when run from Git Bash (DD Troubleshoot topics) |
| **Work folder on NTFS** | WSL 2 build with the work folder on `/mnt/c` failed in `debootstrap`; "That was it!" after moving it ([issue 873](https://github.com/RPi-Distro/pi-gen/issues/873)). README: "If your working directory is on an NTFS partition you probably won't be able to build" (PG [README L110](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L102-L110)) | **Doesn't apply:** `work/` is a Docker volume inside Docker's data disk, an ext4 file system |
| **Spaces in the path** | `build.sh` refuses to run (PG [L153](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build.sh#L153)) | Inside the container the path is `/pi-gen`, so only native builds care |
| **A failed build keeps its disk** | With `set -e`, a failing `docker run` ends the script before `docker rm -v` (PG [`build-docker.sh` L97–L138](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build-docker.sh#L97-L138)) | The `pigen_work` container and its work volume stay in Docker's disk until `docker rm -v pigen_work`. `CONTINUE=1` resumes instead (PG [README L300–L338](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L300-L338)) |
| **Stages outside pi-gen** | Only the pi-gen folder (`COPY`) and the config file reach the container | A stage kept in this repo's `pi/` must be copied into pi-gen before the build, or mounted with `PIGEN_DOCKER_OPTS`, as pi-gen-action does ([earlier research](https://github.com/jensdenbraber/ProjectLars/blob/research/pi-gen-image/research/pi-gen-image.md#how-a-stage-works)) |
| **Enhanced Container Isolation** | A Docker Business setting that keeps containers from "breaching the Linux VM" (DD Settings) | Off on the laptop |

### Reports found

| Report | Setup | Outcome |
|---|---|---|
| [pi-gen issue 873](https://github.com/RPi-Distro/pi-gen/issues/873) (2025-09) | Windows 11, WSL 2 Ubuntu 24.04, `build.sh`, `arm64` branch, work folder on `/mnt/c` | Failed in `debootstrap`. Worked after moving the work folder off NTFS |
| PIFEX (2025-05) | Windows 11 PC, WSL 2 Ubuntu 24.04 (kernel 6.6.75.1). `build-docker.sh` with Docker Engine **inside WSL**: the log's builder is the "default" instance, not Docker Desktop's. `arm64` branch, Bookworm era | Stages 0–2 passed in **21 min 36 s**. Stage 3's packages took about 19 min. It then failed in the project's own stage script (`umount … target is busy`), not in pi-gen. Export was never reached |
| [pi-gen issue 804](https://github.com/RPi-Distro/pi-gen/issues/804), comment of 2025-02-27 | `build-docker.sh` "under WSL (Ubuntu 24.10)" | "a similar issue" to the report's QEMU out-of-memory failure in `export-image/02-set-sources` |
| **Docker Desktop on Windows** | – | **None found.** Searched pi-gen's issues; GitHub issues for pi-gen with "Docker Desktop", WSL, WSL2 and Windows; the web |

### Where to run `build-docker.sh` from

| From | Works? | Notes |
|---|---|---|
| The WSL 1 Ubuntu | **No, in practice** | Docker Desktop's integration needs "the distribution runs in WSL 2 mode" (DD WSL 2 backend). The only other way is exposing the daemon on TCP 2375 without TLS, which is off on the laptop. WSL 1 has no real Linux kernel either (MSW Comparing versions) |
| A WSL 2 distro with Docker Desktop's integration on | **Yes** (_inference:_ the standard setup) | Clone pi-gen inside the distro: LF endings and execute bits survive. `work/` lives in Docker's disk, the final `deploy/` in the distro's disk |
| Git Bash on Windows | **Possibly** (_inference_) | Clone pi-gen with `-c core.autocrlf=false`; run `MSYS_NO_PATHCONV=1 ./build-docker.sh`; every file becomes 0755 in the image. `deploy/` lands on `C:`. Git for Windows 2.55 is installed |
| PowerShell or cmd | No | It's a bash script |

---

## 2. The other routes on the same laptop

### pi-gen's `build.sh` natively in WSL 2

| Fact | Source |
|---|---|
| "pi-gen runs on Debian-based operating systems released after 2017." Dependencies: `apt install coreutils quilt parted qemu-user-binfmt debootstrap zerofree zip dosfstools e2fsprogs libcap2-bin grep rsync xz-utils file git curl bc gpg pigz xxd arch-test bmap-tools kmod` | PG [README L14–L35](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L14-L35) |
| "For builds outside Docker, `qemu-user-binfmt` must also be installed and its interpreters registered (`ls /proc/sys/fs/binfmt_misc` should list `qemu-aarch64`)" | PG [README L447–L469](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L447-L469) |
| Must run as root, from a path without spaces, with `WORK_DIR` on a Linux file system | PG [`build.sh` L145–L157](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build.sh#L145-L157); [issue 873](https://github.com/RPi-Distro/pi-gen/issues/873) |
| QEMU in candidate hosts: Debian trixie `qemu-user` **10.0.13**; Ubuntu 24.04 **8.2.2**; the laptop's Ubuntu 22.04 has `qemu-user-static` **6.2** installed | [Debian madison](https://qa.debian.org/madison.php?package=qemu-user); [Launchpad](https://launchpad.net/ubuntu/+source/qemu); read on the laptop |
| Another project found Ubuntu 24.04's QEMU 8.2 can't run GNU tar 1.35 under arm64 emulation (missing `openat2`) | [dekajoule/oos issue 717](https://github.com/dekajoule/oos/issues/717), point 6 |
| `wsl --install <Distro>` installs a distro; new installs are WSL 2 by default. Debian is in WSL's distro list | MSW Install; [WSL distribution list](https://github.com/microsoft/WSL/blob/master/distributions/DistributionInfo.json) |
| WSL's default for `[boot] systemd` is `false`; a distro can ship a `wsl.conf` that turns it on | MSW Advanced settings |

- _Inference:_ a Debian trixie distro matches pi-gen's "supported use case" as a host, apart from being x86. It brings QEMU 10.0, the same QEMU as pi-gen's Docker image.
- _Inference:_ without systemd, `qemu-user-binfmt`'s handlers may not register at distro start. Check `ls /proc/sys/fs/binfmt_misc` before building.
- _Inference:_ the oos finding is from another project, but pi-gen's chroots also run GNU tar under emulation. One more reason to avoid Ubuntu 24.04's QEMU as the host.

### A Hyper-V VM

| Fact | Source |
|---|---|
| Hyper-V needs Windows 11 Pro or Enterprise, a 64-bit CPU with SLAT and VT-c, and at least 4 GB of memory. Enabled with `Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V -All` | [Install Hyper-V](https://learn.microsoft.com/en-us/windows-server/virtualization/hyper-v/get-started/install-hyper-v?pivots=windows) |
| "WSL 2 is running as a Hyper-V virtual machine" | MSW Comparing versions |

- _Inference:_ a Debian VM runs pi-gen as on any Debian PC, still under emulation. It gains nothing over WSL 2 here. It costs a fixed share of the 16 GB, an installer, and a third disk file that grows.

### The routes side by side

| Route | Needs | Build disk lands in |
|---|---|---|
| Docker Desktop, driven from a WSL 2 distro | A WSL 2 distro with integration on | `docker_data.vhdx` (work); the distro's `ext4.vhdx` (final images) |
| Docker Desktop, driven from Git Bash | Nothing new; LF clone; `MSYS_NO_PATHCONV=1` | `docker_data.vhdx`; final images on `C:` |
| `build.sh` in a WSL 2 Debian distro | A new WSL 2 distro and pi-gen's dependencies | The distro's `ext4.vhdx` |
| `build.sh` in a Hyper-V VM | Hyper-V on, a Debian install | The VM's `.vhdx` |

---

## 3. Disk space

### Peak, for a desktop-sized build

How pi-gen uses disk, from its code:

- **Every stage keeps a full copy of the system.** Each stage starts with `rsync` of the previous one, without hard links (PG [`scripts/common` L34–L42](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/scripts/common#L34-L42)). README: "a complete copy of the target system for each build stage, amounting to tens of gigabytes" (PG [README L102–L110](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L102-L110)).
- **Downloaded `.deb` files stay** in each stage's copy. The next stage's copy leaves them out. `apt-get clean` runs only inside the exported image (PG [`export-image/02-set-sources/01-run.sh` L9](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/export-image/02-set-sources/01-run.sh#L6-L10)).
- **The export writes a raw image** sized to content + 20 % + 200 MiB, plus a 512 MiB boot partition, and keeps it in `work/` (PG [`export-image/prerun.sh` L12–L29](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/export-image/prerun.sh#L12-L29)).
- **It then writes the deploy file in full,** through `tee`. With `DEPLOY_COMPRESSION=none` that is a second full-size copy (PG [`export-image/05-finalise/01-run.sh` L130–L175](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/export-image/05-finalise/01-run.sh#L130-L175)).
- **Every stage with an `EXPORT_IMAGE` file exports,** unless it has `SKIP_IMAGES`. Stage 2 (Lite) and stage 4 both have one (PG [`build.sh` L96–L100](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build.sh#L96-L100), [L343–L350](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/build.sh#L343-L350); [README L393–L405](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/README.md#L393-L405)).

What TILT's desktop build measured (run 45094357897, apt's own "After this operation" lines and the final image):

| Stage | apt adds (installed) | apt downloads |
|---|---|---|
| 0 | 424 MB, on top of `debootstrap` | 172 MB |
| 1 | 38 MB | 9 MB |
| 2 | 922 MB | 237 MB |
| 3 | 964 MB | 312 MB |
| 4 | 2,088 MB (includes Chromium and Firefox, still in stage 4 before the 2026-11-30 release) | 710 MB |
| Own stage (Node.js, npm, Bluetooth, build tools) | 205 MB | 37 MB |
| **Image** | 7,121,928,192 B raw (6.63 GiB); root partition 6.1 GiB, so about 5.3 GB of content | – |
| **Deploy** | `.img.xz` 1.5 GB in the xz run | – |

**Estimated peak** (_inference_ from the above; nothing measured the peak itself):

| Item | Desktop-sized (stages 0–4 + own stage) | Lite-sized (stages 0–2 + own stage) |
|---|---|---|
| Stage copies, with their `.deb` files | ~0.9 + 0.9 + 2.0 + 3.1 + 5.6 + 5.4 ≈ **18 GB** | ~0.9 + 0.9 + 2.0 + 2.3 ≈ **6 GB** |
| Raw image in `work/` (a sparse file; about the content is written) | ~5.5 GB (7.1 GB apparent) | ~2.5 GB |
| Lite image as well, if stage 2 keeps its `EXPORT_IMAGE` | +2.5–3 GB | – |
| Deploy file | ~1.5 GB with xz; ~7.1 GB with `none` | ~0.6 GB with xz |
| pi-gen's Docker image (Docker route only) | ~0.85 GB (Debian trixie plus 717 MB of tools) | same |
| **Total** | **≈ 25 GB**, up to ≈ 31 GB with the Lite export and no compression | **≈ 10 GB** |

- This agrees with pi-gen's "tens of gigabytes". It also agrees with pi-gen-action's runner clean-up, which frees "about 30 GB" for "the full image including a desktop environment" ([earlier research](https://github.com/jensdenbraber/ProjectLars/blob/research/pi-gen-image/research/pi-gen-image.md#on-github-actions)).
- The final `deploy/` is copied out of Docker as well: another 1.5 GB (xz) wherever the build was started.

### Where the space is taken

| Route | Where | Source |
|---|---|---|
| Docker | `work/` and `deploy/` are volumes in Docker's engine, so inside Docker Desktop's data disk. On the laptop that's `%LOCALAPPDATA%\Docker\wsl\disk\docker_data.vhdx`, **40.7 GB**, last written 2026-11-12 | PG [`Dockerfile` L16](https://github.com/RPi-Distro/pi-gen/blob/ac7da68984dee90bee0e581a3dd2af067ec824bd/Dockerfile#L16); DD WSL 2 backend; read on the laptop |
| WSL 2 distro | The distro's `ext4.vhdx`. New distros go to `%LocalAppData%\wsl` by default | MSW Disk space, Advanced settings (`distributionInstallPath`) |
| Swap | WSL 2's swap file `%Temp%\swap.vhdx`, 4 GB by default on 16 GB | MSW Advanced settings |
| All of it | On `C:`, the laptop's only drive | – |

- WSL 2's disk files grow on demand, up to 1 TB by default (MSW Disk space).
- Dynamically expanding disk files "increase in size as you add files, but they do not automatically reduce in size when you delete files" ([`compact vdisk`](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/compact-vdisk)).
- _Inference:_ the ext4 file system inside reuses its own free space before the file grows. If most of the 40.7 GB in Docker's disk is old, prunable data, a desktop build may fit inside it with little growth. `docker system df` shows what's inside. That wasn't read: Docker Desktop was stopped.
- **Not checked:** Docker Desktop's settings file on the laptop has `"DiskSizeMiB": 65536`. Docker's settings page lists the disk limit for Mac, Linux and Hyper-V, not WSL 2. Whether 64 GiB caps `docker_data.vhdx` is unknown.

### Getting it back

**Docker route:**

1. On success, `build-docker.sh` removes the container and its volumes itself. After a failure: `docker rm -v pigen_work`.
2. `docker image rm pi-gen` and `docker builder prune` remove the build image and its cache.
3. That frees space *inside* `docker_data.vhdx` only. To shrink the file:
   - quit Docker Desktop;
   - run `wsl --shutdown`, which "Immediately terminates all running distributions and the WSL 2 lightweight utility virtual machine" (MSW Basic commands);
   - then either:
     - `Optimize-VHD -Path <file> -Mode Full`. This needs the Hyper-V PowerShell module. "Full" needs the disk attached read-only; without that it falls back to Prezeroed ([Optimize-VHD](https://learn.microsoft.com/en-us/powershell/module/hyper-v/optimize-vhd));
     - or `diskpart`: `select vdisk file=<file>`, `attach vdisk readonly`, `compact vdisk`, `detach vdisk`. It works only on disks "detached or attached as read-only" ([`compact vdisk`](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/compact-vdisk)).
4. No Docker page on compacting was found. Community guides use the same two tools.

**WSL 2 distro route:**

1. Delete `work/` inside the distro.
2. Then one of:
   - `wsl --manage <Distro> --compact`: "Compact the VHDX file of a WSL 2 distribution" (WSL [help text L484–L501](https://github.com/microsoft/WSL/blob/e7ef9a88db1e5e5745ed93bdce3eb9d8ee5f8aee/localization/strings/en-US/Resources.resw#L484-L501)). It works on a stopped distro and has "No special handling for Docker-managed VHDs" ([WSL pull request 40481](https://github.com/microsoft/WSL/pull/40481), merged 2026-08-12, first in the 2.9.8 pre-release and in today's release, 3.0.5);
   - `Optimize-VHD` or `diskpart`, as above;
   - `wsl --manage <Distro> --set-sparse true`, so freed space goes back by itself. WSL warns: "Sparse VHDs are currently experimental" (WSL [L1218–L1219](https://github.com/microsoft/WSL/blob/e7ef9a88db1e5e5745ed93bdce3eb9d8ee5f8aee/localization/strings/en-US/Resources.resw#L1218-L1219));
   - `wsl --unregister <Distro>` deletes the distro and its whole disk (MSW Basic commands).
3. **The laptop has WSL 2.4.11** (February 2025). `wsl --manage` needs WSL 2.5 or newer (MSW Disk space), and `--compact` came after 2.9. `wsl --update` would be needed first.

---

## 4. Build time

| Source | Host | Build | pi-gen time |
|---|---|---|---|
| TILT 45094357897 | GitHub `ubuntu-24.04` x64 (4 CPUs, 16 GB), qemu | trixie arm64, stages 0–4 + own stage, no compression, 6.63 GiB image | **47 min 56 s** |
| TILT 44985269132 | same | same, xz level 6, 1.5 GB `.img.xz` | **55 min 41 s** |
| pi-gen-action CI ([earlier research](https://github.com/jensdenbraber/ProjectLars/blob/research/pi-gen-image/research/pi-gen-image.md#on-github-actions)) | GitHub `ubuntu-latest` x64, qemu | trixie arm64, Lite-sized, xz level 1 | 24 min 15 s – 63 min |
| same | GitHub `ubuntu-24.04-arm`, native | same | ~4 min 40 s |
| PIFEX | Windows 11 PC, WSL 2, Docker Engine in WSL | Bookworm arm64, stages 0–2, no export | 21 min 36 s |

Per stage in TILT 45094357897:

| Stage 0 | 1 | 2 | 3 | 4 | Own stage | Export |
|---|---|---|---|---|---|---|
| 9:15 | 0:36 | 7:11 | 6:04 | 7:41 | 3:41 | 13:24 |

- The export includes two `initramfs` rebuilds under emulation, about 3½ minutes. xz at level 6 added about 8 minutes to it.
- The desktop build downloaded about 1.5 GB of packages (sum of apt's "Need to get"), plus `debootstrap`'s own. The runners' network is fast; a home line adds minutes. _Inference._
- **The laptop** has an Intel Core i7-10850H: 6 cores, 12 threads.
  - _Inference:_ qemu-user runs each emulated process on one core, and apt installs packages one at a time. So per-core speed matters more than the core count.
  - _Inference:_ expect the same order as the runners: roughly 25–60 minutes Lite-sized, 45–90 minutes desktop-sized, more if the laptop throttles.
- No measured build on this CPU, and no measured Docker Desktop build, was found.

---

## 5. Moving a WSL 1 distro to WSL 2

| Fact | Source |
|---|---|
| `wsl --set-version Ubuntu 2` "will set your Ubuntu distribution to use WSL 2" | MSW Install |
| "Switching between WSL 1 and WSL 2 can be time-consuming and result in failures … For distributions with large projects, we recommend backing up files before attempting a conversion." `wsl --export <Distro> <File>` makes a tar backup | MSW Basic commands |
| **How it converts:** it creates a new disk image, streams the distro's files into it with `bsdtar` through a socket, and deletes the WSL 1 files only after success | WSL [`LxssUserSession.cpp` L2163–L2233](https://github.com/microsoft/WSL/blob/e7ef9a88db1e5e5745ed93bdce3eb9d8ee5f8aee/src/windows/service/exe/LxssUserSession.cpp#L2163-L2233) |
| Machines that installed WSL by hand may also need the Virtual Machine Platform component and the kernel package | MSW Install |
| After conversion: a real kernel and systemd support, but slower access to Windows files ("Performance across OS file systems": WSL 1 ✅, WSL 2 ❌). NAT networking with its own IP. Memory from the shared WSL 2 VM | MSW Comparing versions |

- _Inference:_ the conversion needs about the distro's size again while it runs, 1.8 GB here. It doesn't need the Virtual Machine Platform turned on: `docker-desktop` already runs as WSL 2 on the laptop.
- **Does any route need it? No.**
  - Docker Desktop from Git Bash needs no WSL 2 distro.
  - Docker Desktop from a distro, and native `build.sh`, need *a* WSL 2 distro. A new Debian (`wsl --install Debian`, WSL 2 by default) does that and leaves the Ubuntu on WSL 1.
  - A native build in the existing Ubuntu would need the conversion, plus a newer QEMU than its 6.2.
- _Inference:_ after a conversion, that Ubuntu's `qemu-user-static` 6.2 could register arm64 handlers in the shared WSL 2 kernel, where pi-gen's Docker build might pick them up.

---

## 6. The laptop, as read on 2026-12-03

Read-only checks. Nothing was started except one read-only command in the WSL 1 Ubuntu.

| Item | Value |
|---|---|
| Windows | 11 Pro, build 26200 |
| CPU, memory | Intel Core i7-10850H (6 cores, 12 threads), 15.8 GB |
| Free on `C:` (the only drive) | **21.3 GB** |
| WSL | **2.4.11.0**, kernel **5.15.167.4**. No `.wslconfig`, so the WSL 2 VM gets half the memory and 4 GB of swap |
| Distros | `Ubuntu` on **WSL 1**: Ubuntu 22.04.2, 1.8 GB, `qemu-user-static` 6.2 installed. `docker-desktop` on WSL 2 |
| Docker Desktop | **4.93.0**, CLI 29.8.1. WSL 2 engine on. Enhanced Container Isolation off |
| Docker's data disk | `docker_data.vhdx`, **40.7 GB**. Contents not read |
| Git for Windows | 2.55.0. `core.autocrlf=true` in the system and global config. `core.filemode=false` in this repo's clone |

---

## 7. What a trial build should watch for

For [Trial pi-gen build on the laptop](https://github.com/jensdenbraber/ProjectLars/issues/146):

- **Room first.** Run `docker system df` and prune. Compact `docker_data.vhdx` if needed. A desktop build wants about 25–30 GB across free space on `C:` and free space inside Docker's disk; a Lite-sized build about 10 GB. Note `C:` free space and the disk file's size before and after.
- **Start Lite-sized.** It proves loop devices, binfmt and export at a third of the disk and time.
- **Where to run it.** Use a WSL 2 distro with Docker Desktop's integration and pi-gen cloned inside it. Or use Git Bash, with `git clone -c core.autocrlf=false` and `MSYS_NO_PATHCONV=1 ./build-docker.sh`.
- **Pin pi-gen** to `2026-11-30-raspios-trixie-arm64`.
- **Lars's stage:** copy it into the pi-gen folder, or mount it. It needs LF endings, and execute bits on `prerun.sh` and every `NN-run.sh`; pi-gen silently skips one without.
- **One export:** for a desktop image, put `SKIP_IMAGES` in `stage2` so the Lite image isn't exported as well.
- **Compression:** `DEPLOY_COMPRESSION=xz` with a low `COMPRESSION_LEVEL` saves time and disk. `none` writes a second full-size copy.
- **Record:**
  - which `qemu-aarch64` handler is active, and its flags (`cat /proc/sys/fs/binfmt_misc/qemu-aarch64*`);
  - the time per stage, from the `[hh:mm:ss] Begin/End` lines in `build.log`;
  - the peak in Docker's disk, with `docker system df` during the build.
- **The export is the untested part.** Watch for "Creating loop device…", "Error in losetup", and the vfat mount.
- **If it fails,** the `pigen_work` container and its tens of GB stay. `CONTINUE=1 ./build-docker.sh` resumes; `docker rm -v pigen_work` frees the space. Don't let `C:` fill up.
- **Memory:** a QEMU out-of-memory failure in `export-image/02-set-sources` has been reported under WSL. The WSL 2 VM gets about 8 GB by default; `memory=` in `.wslconfig` changes that.
- **Keep the laptop on mains power and awake** for an hour or more.
- **Afterwards,** compact Docker's disk, or the distro's, to get the space back.

---

## Gaps and open questions

- **No pi-gen build under Docker Desktop on Windows** was found or run. The export's loop devices are untested there.
- **The peak disk is computed, not measured.**
- **What fills the 40.7 GB Docker disk now,** and whether `"DiskSizeMiB": 65536` caps it under the WSL 2 engine.
- **Which QEMU version Docker Desktop bundles,** and whether its arm64 handler has the `F` flag, which decides whether pi-gen uses it.
- **Whether `binfmt_misc` registrations are shared** between WSL 2 distros and Docker Desktop. That is inferred from the single kernel.
- **Build time on this CPU.**
- From the earlier research, still open: the size and build time of an image with Lars's actual software (Chromium, Node.js 22 or 24, Zigbee2MQTT).
