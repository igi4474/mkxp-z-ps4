# Third-party notices

This repository is licensed under the GNU General Public License, version 2 or (at your option) any
later version (`GPL-2.0-or-later`, see `LICENSE`), the same licence as mkxp-z, which it patches.

The PS4 package (`.pkg`) built from this repository statically links the components below. Each
keeps its own licence; their full licence texts are in their upstream source distributions, which
the build scripts fetch at the pinned versions (`scripts/build-deps.sh`, `scripts/build-ruby.sh`,
and the toolchain scripts of [easyrpg-ps4](https://github.com/igi4474/easyrpg-ps4)).

| Component | Licence |
|---|---|
| [mkxp-z](https://github.com/mkxp-z/mkxp-z) | GPL-2.0-or-later |
| Ruby 3.1.3 | Ruby licence or BSD-2-Clause |
| SDL2 (PacBrew PS4 fork), SDL2_image, SDL2_ttf, SDL_sound | zlib |
| PhysFS | zlib |
| OpenAL Soft | LGPL-2.0-or-later |
| FluidSynth | LGPL-2.1-or-later |
| libogg, libvorbis, libtheora | BSD-3-Clause |
| theoraplay | zlib |
| FreeType | FreeType Licence (FTL) or GPL-2.0-or-later |
| libpng | libpng licence |
| zlib | zlib |
| bzip2 | bzip2 licence (BSD-style) |
| pixman | MIT |
| libffi | MIT |
| libyaml | MIT |
| uchardet | MPL-1.1, GPL-2.0-or-later or LGPL-2.1-or-later |
| gcem | Apache-2.0 |
| musl libc (PS4 port) | MIT |
| LLVM libc++, libc++abi, libunwind, compiler-rt builtins | Apache-2.0 WITH LLVM-exception |
| WenQuanYi Micro Hei font (bundled from mkxp-z, used by the game picker) | Apache-2.0, or GPL-3.0 with font embedding exception |

The package also contains `sce_sys/about/right.sprx` from the OpenOrbis toolchain samples, as most
PS4 homebrew packages do, and it calls the PS4's own system libraries at run time. The PS4 system
libraries are not part of this project and are not distributed with it.

**Not included:** no Sony SDK files, no firmware files, no shader compiler modules and no game data.
Users supply the required shader compiler modules and their games themselves.
