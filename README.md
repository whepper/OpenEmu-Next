# OpenEmu Next

OpenEmu Next is an independent, modernized fork of [OpenEmu](https://openemu.org)
focused on modern Apple Silicon Macs. It keeps OpenEmu's native macOS front end
and modular game-engine plugin architecture, while updating the app, frameworks,
shader library, and emulator cores for current Apple Silicon hardware and
current Xcode/macOS releases.

## What is OpenEmu Next?

OpenEmu Next brings macOS game emulation forward for Apple Silicon with a
compatibility-preserving update of the OpenEmu codebase:

- **Apple Silicon only:** builds are arm64-only and require macOS 27.0 or later,
  built with a current Xcode release on an Apple Silicon Mac.
- **Updated components:** OpenEmu frameworks, the shader library, and core
  submodules are updated from the existing OpenEmu repositories, with
  compatibility and build fixes for current Xcode/macOS. This includes a Metal 4
  shader compilation fix on macOS 26/27, updated Mednafen, mGBA, and other
  existing submodules, and arm64 compatibility fixes.
- **Visible branding:** the app presents itself as **OpenEmu Next** while
  intentionally preserving the OpenEmu bundle ID, paths, helper names, and
  plugin compatibility.
- **Updated app links:** the donation prompt has been removed, and the Help and
  About links point to the [GitHub repository](https://github.com/whepper/OpenEmu-Next)
  and [issue tracker](https://github.com/whepper/OpenEmu-Next/issues).
- **Independent update feeds:** Sparkle app updates and arm64 core updates are
  served from this repository's [GitHub Releases](https://github.com/whepper/OpenEmu-Next/releases)
  (its own app update feed and arm64 core feed); OpenEmu Next no longer pulls
  upstream OpenEmu update feeds.
- **Compatibility:** existing libraries, save states, and core IDs continue to
  use the OpenEmu compatibility paths.

## Included Cores

OpenEmu Next currently builds 18 arm64 game-engine cores from its configured
submodules:

- Atari 5200 / Atari 8-bit — [Atari800](https://github.com/atari800/atari800)
- Atari 2600 — [Stella](https://github.com/stella-emu/stella)
- Atari 7800 — [ProSystem](https://gitlab.com/jgemu/prosystem)
- ColecoVision — [CrabEmu](https://sourceforge.net/projects/crabemu/) and
  [JollyCV](https://gitlab.com/jgemu/jollycv)
- Game Boy / Game Boy Color — [Gambatte](https://gitlab.com/jgemu/gambatte)
- Game Boy Advance — [mGBA](https://github.com/mgba-emu/mgba)
- Intellivision — [Bliss](https://github.com/jeremiah-sypult/BlissEmu)
- Nintendo Entertainment System (NES) / Famicom — [FCEU](https://github.com/TASEmulators/fceux)
  and [Nestopia](https://gitlab.com/jgemu/nestopia)
- Famicom Disk System — [Nestopia](https://gitlab.com/jgemu/nestopia)
- Nintendo 64 — [Mupen64Plus](https://github.com/mupen64plus)
- Odyssey² / Videopac+ — [O2EM](https://sourceforge.net/projects/o2em/)
- Sega 32X — [Picodrive](https://github.com/notaz/picodrive)
- Sega Genesis / Mega Drive, Sega CD / Mega CD, Sega Master System, Game Gear,
  and SG-1000 — [Genesis Plus](https://github.com/ekeeke/Genesis-Plus-GX)
- Super Nintendo (SNES) — [BSNES](https://github.com/bsnes-emu/bsnes) and
  [Snes9x](https://github.com/snes9xgit/snes9x)
- Vectrex — [VecXGL](https://github.com/james7780/VecXGL)
- Atari Lynx, Neo Geo Pocket, PC Engine / TurboGrafx-16, PC Engine CD /
  TurboGrafx-CD, PC-FX, PlayStation, Sega Saturn, Virtual Boy, and WonderSwan —
  [Mednafen](https://mednafen.github.io)

These are the cores currently built and distributed by OpenEmu Next. Other
engines from the historical upstream OpenEmu list (such as Dolphin, PPSSPP, and
DeSmuME) are not built by OpenEmu Next.

## Minimum Requirements

- Apple Silicon Mac (arm64)
- macOS 27.0
- A current Xcode release for building on an Apple Silicon Mac

## Building from Source

Clone the repository and initialize all submodules (including nested
submodules) with the helper script:

```bash
git clone https://github.com/whepper/OpenEmu-Next.git
cd OpenEmu-Next
./Scripts/init-submodules.sh
```

Some nested submodules (notably picodrive's `platform/libpicofe` and
`cpu/cyclone`) use `git@github.com:` SSH URLs. The helper rewrites those URLs
to HTTPS for the command only, without requiring SSH keys or changing your
global Git configuration. To initialize manually instead:

```bash
GIT_CONFIG_COUNT=1 \
GIT_CONFIG_KEY_0='url.https://github.com/.insteadOf' \
GIT_CONFIG_VALUE_0='git@github.com:' \
git submodule update --init --recursive
```

## Downloads and Feedback

- Download releases from [GitHub Releases](https://github.com/whepper/OpenEmu-Next/releases).
- Report issues and share feedback on the [GitHub issue tracker](https://github.com/whepper/OpenEmu-Next/issues).

## Attribution

OpenEmu Next is based on [OpenEmu](https://openemu.org) and credits the OpenEmu
Team and the upstream emulator core authors. OpenEmu Next is an independent fork
and is not affiliated with the original OpenEmu project. The license and
attribution notices of OpenEmu and the bundled components remain in effect.

## Releasing

Releases are built and published by the `Release` GitHub Actions workflow.
See [RELEASING.md](RELEASING.md) for Sparkle signing key setup, the
`SPARKLE_PRIVATE_KEY` secret, versioning, the `update-feed` appcast release
flow, and the rolling `cores` core feed (`oecores.xml`, per-core appcasts and
arm64 core zips generated by `Scripts/generate_core_feed.py`).
