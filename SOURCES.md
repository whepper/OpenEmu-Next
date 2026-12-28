# Vendored Sources

OpenEmu Next is a single-repository monorepo. All emulator cores, support
frameworks, shader sources, and Swift packages are vendored as ordinary tracked
files, so a plain clone builds without submodules or remote package fetches.

The source trees below were exported from the exact submodule commits pinned by
`origin/master` at `3d542d6a0095cf46aec0261f09b806a2da1a263b`, using each pinned tree recursively
(including the nested commits recorded in those pinned trees). Git submodule
links, `.git` link files, and `.gitmodules` files were removed; file modes and
symlinks were preserved. No upstream Git histories were imported. The source
repository column names the upstream project; for trees upgraded locally before
consolidation, the imported commit hash came from a temporary fork that has
since been removed and may not exist in the upstream repository. The vendored
files in this repository are authoritative.

Total vendored source trees: 43 (30 top-level folders and 13 nested trees).

## Vendored source trees

| Folder | Imported commit | Source repository |
| --- | --- | --- |
| `4DO` | `0756b4de1a5a3480ed837f595022c5fd966ce49c` | https://github.com/OpenEmu/4DO-Core.git |
| `Atari800` | `a3d2ca4c98cc5274c0672907fa2dc861536cac0d` | https://github.com/OpenEmu/Atari800-Core.git |
| `Bliss` | `efdd9f803b15a914d9e1ab82e124aaf2337a1dd0` | https://github.com/OpenEmu/Bliss-Core.git |
| `blueMSX` | `a52d859eb4d732c95bd4d87de38e597203f21a4a` | https://github.com/OpenEmu/blueMSX-Core.git |
| `BSNES` | `c21062858b35a7a3434e956885faf4351fda9a51` | https://github.com/OpenEmu/BSNES-Core.git |
| `CrabEmu` | `3fe5b1a41de6c54a68eeabbcdbabcc51c5a5a2a1` | https://github.com/OpenEmu/CrabEmu-Core.git |
| `DeSmuME` | `42d926603872451f1a1fb8aef16a2e65acdba76f` | https://github.com/OpenEmu/DeSmuME-Core.git |
| `FCEU` | `83c473309be025997cc1ffbed9a93f7b5fb2f931` | https://github.com/OpenEmu/FCEU-Core.git |
| `Gambatte` | `ef91ce464c450838d245311c1e45a80d0c5ca93f` | https://github.com/OpenEmu/Gambatte-Core.git |
| `GenesisPlus` | `1d652d0593453a8d477214ba6a53a12d2c15e9e3` | https://github.com/OpenEmu/GenesisPlus-Core.git |
| `JollyCV` | `6152bc61eb26559201c0927f96a5c84410d91dc6` | https://github.com/OpenEmu/JollyCV-Core.git |
| `Mednafen` | `a02bb7b1ad8a79ca0abf3a888ef51c0e3c45a4bd` | https://github.com/OpenEmu/Mednafen-Core.git |
| `mGBA` | `3d5a7b453e2808f0aa6cf6c6955e1f3ca1ec801b` | https://github.com/OpenEmu/mGBA-Core.git |
| `Mupen64Plus` | `8de7bb98fa28eb911343d091e845902bdf9e4ca6` | https://github.com/OpenEmu/Mupen64Plus-Core.git |
| `Nestopia` | `35c565406286e7804b99be94429dd19d6e6198cc` | https://github.com/OpenEmu/Nestopia-Core.git |
| `O2EM` | `e92cf384b9ca393f4fb2cc5d5eac14e62edcfa97` | https://github.com/OpenEmu/O2EM-Core.git |
| `OpenEmu-SDK` | `c849d831f302323fd94a50103c6ed64c5cf0500d` | https://github.com/OpenEmu/OpenEmu-SDK.git |
| `OpenEmu-Shaders` | `f006a1531193b0f35a4aec0cec07c80c985d638e` | https://github.com/OpenEmu/OpenEmu-Shaders.git |
| `OpenEmuKit` | `b04276ca8b459e232d6434675a54b23a2e0b056b` | https://github.com/OpenEmu/OpenEmuKit.git |
| `picodrive` | `712a9dd03559a31b215029e639968dbfc735235d` | https://github.com/OpenEmu/picodrive.git |
| `PokeMini` | `36d31b40324c02a1a00aa683c3364dcabc9ec886` | https://github.com/OpenEmu/PokeMini-Core |
| `Potator-Core` | `c0d920164409fcc3cadc59bc2ed4688ccb55a1c4` | https://github.com/OpenEmu/Potator-Core.git |
| `ProSystem` | `9a3eeff43986098c7edf443e55066f4623916b0d` | https://github.com/OpenEmu/ProSystem-Core.git |
| `Reicast` | `42f41c89207bc1228e4bb4022691b343bc33cc26` | https://github.com/OpenEmu/Reicast-Core.git |
| `SNES9x` | `f00c0a2ae1b607fb9a2fdceee4a575da9a40f53e` | https://github.com/OpenEmu/SNES9x-Core.git |
| `Stella` | `e85b3fbc709930395371e39742a4cd7aaf452b62` | https://github.com/OpenEmu/Stella-Core.git |
| `VecXGL` | `bdeb8b132245c5f1210187fc212d702cca0033da` | https://github.com/OpenEmu/VecXGL-Core.git |
| `Vendor/UniversalDetector` | `4eb832d999628edcd3d134e46bd35357c8c99a85` | https://github.com/MacPaw/universal-detector |
| `Vendor/XADMaster` | `2e41cd0e1f656393faf00c644ec5e296d2c432fd` | https://github.com/MacPaw/XADMaster |
| `VirtualJaguar` | `3789eb77ad314aa84a2e7b9d04f0906872bf406c` | https://github.com/OpenEmu/VirtualJaguar-Core.git |

## Nested vendored source trees

These trees were nested submodules in the pinned source trees above and are
vendored at the same relative paths.

| Folder | Imported commit | Source repository |
| --- | --- | --- |
| `BSNES/bsnes` | `8e80d2f8a43e34a82931e25143b279e5fbcfaedc` | git@github.com:bsnes-emu/bsnes.git |
| `Mupen64Plus/GLideN64` | `716d5a3f29dcc6e9c317cdf77c73b1e4e2b44b3d` | https://github.com/gonetz/GLideN64.git |
| `OpenEmu-Shaders/3rdparty/SPIRV` | `64dfd9ac563f34c0a13b423916c66f8e838bdf44` | https://github.com/stuartcarnie/SwiftSPIRV-Cross.git |
| `OpenEmu-Shaders/3rdparty/SPIRV/3rdparty/glslang` | `d1517d64cfca91f573af1bf7341dc3a5113349c0` | https://github.com/KhronosGroup/glslang.git |
| `OpenEmu-Shaders/3rdparty/SPIRV/3rdparty/SPIRV-Cross` | `4faeb81f3fb489248a6b633ed2662271777756e3` | https://github.com/KhronosGroup/SPIRV-Cross.git |
| `OpenEmu-Shaders/3rdparty/SPIRV/3rdparty/SPIRV-Tools` | `44d72a9b36702f093dd20815561a56778b2d181e` | https://github.com/KhronosGroup/SPIRV-Tools.git |
| `picodrive/cpu/cyclone` | `3ac7cf1bdeecb60e2414980e8dc72ff092f69769` | https://github.com/irixxxx/cyclone68000.git |
| `picodrive/pico/cd/libchdr` | `e62ac5995b1c7ef65ece35293914843b8ee57d49` | https://github.com/irixxxx/libchdr.git |
| `picodrive/pico/sound/emu2413` | `a2dfc20ff507e4fd075cd325620bcea655e2c1f7` | https://github.com/digital-sound-antiques/emu2413.git |
| `picodrive/platform/common/dr_libs` | `dd762b861ecadf5ddd5fb03e9ca1db6707b54fbb` | https://github.com/mackron/dr_libs.git |
| `picodrive/platform/common/dr_libs/tests/external/miniaudio` | `d1a166c83ab445b1c14bc83d37c84e18d172e5f5` | https://github.com/dr-soft/miniaudio.git |
| `picodrive/platform/libpicofe` | `cd5829962036453e2c1e1b8eeea3edcbe5130c70` | https://github.com/irixxxx/libpicofe.git |
| `Reicast/reicast-emulator` | `a6b773a23e4167f953108e90711d5eeceed37f11` | https://github.com/reicast/reicast-emulator.git |

## Vendored Swift packages

The Swift packages were copied verbatim from the exact resolved SwiftPM
checkouts used by the project, excluding `.git` metadata. License files are
retained inside each package folder. The Sparkle manifest was changed only to
point its binary target at the locally vendored artifact.

| Package | Version | Imported commit | Source repository | Local path | License |
| --- | --- | --- | --- | --- | --- |
| Finite | 4.0.0 | `f5376dd4fe161d7d9f006247754db64982a5b87b` | https://github.com/vknabel/Finite.git | `Vendor/Packages/Finite` | `LICENSE` |
| swift-argument-parser | 1.8.2 | `6a52f3251125d74daf04fcbd5e6f08a75d074382` | https://github.com/apple/swift-argument-parser.git | `Vendor/Packages/swift-argument-parser` | `LICENSE.txt` |
| swift-atomics | 1.3.1 | `0442cb5a3f98ab802acb777929fdb446bda11a34` | https://github.com/apple/swift-atomics.git | `Vendor/Packages/swift-atomics` | `LICENSE.txt` |
| swift-collections | 1.7.8 | `c423e344e9d88520855da70b8e51c38624895e8b` | https://github.com/apple/swift-collections.git | `Vendor/Packages/swift-collections` | `LICENSE.txt` |
| ZIPFoundation | 0.9.21 | `e7048f0569f0ba37df26f8357f560b9d25e9a284` | https://github.com/weichsel/ZIPFoundation | `Vendor/Packages/ZIPFoundation` | `LICENSE` |
| Sparkle | 2.5.2 | `47d3d90aee3c52b6f61d04ceae426e607df62347` | https://github.com/sparkle-project/Sparkle | `Vendor/Packages/Sparkle` | `LICENSE` |

### Sparkle binary artifact

Sparkle 2.5.2 is distributed through a binary target rather than building from
source. The exact Swift Package Manager artifact is vendored inside the local
Sparkle package so no download is needed:

- Upstream artifact: `https://github.com/sparkle-project/Sparkle/releases/download/2.5.2/Sparkle-for-Swift-Package-Manager.zip`
- SHA-256: `48ffac5d4477bf8be814c369b5c1b5a6b35e05f5e4fa473bd5b5c41d90846a99`
- Local framework: `Vendor/Packages/Sparkle/Artifacts/Sparkle.xcframework`
- Local release tools: `Vendor/Packages/Sparkle/Artifacts/bin` (including `generate_appcast`)
