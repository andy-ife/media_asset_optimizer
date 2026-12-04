# Build instructions

```
cmake -B build -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_ARCHITECTURES='arm64;x86_64' \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=11.0
```

```
cmake --build build
```

Move the compiled `.dylib` from `build/` to this folder.

## Audio support

`av_transcode_audio` handles standalone audio on macOS. The output container is
always the same as the input:

| Extension | Encoder | Notes |
| --- | --- | --- |
| `.mp3` | LAME (`libmp3lame.dylib`) | VBR; quality 80 maps to LAME VBR q2 |
| `.aac` | AudioToolbox | Raw ADTS AAC, 32–256 kbps |
| `.wav` | AudioToolbox | 16-bit PCM; sample rate capped by quality (90+: source rate up to 48 kHz, 85–89: 32 kHz, 70–84: 22.05 kHz, 50–69: 16 kHz, 30–49: 11.025 kHz, below 30: 8 kHz) |

Input decoding uses `ExtAudioFile`, so MP3, AAC/ADTS, M4A and WAV inputs are
accepted. Ogg Vorbis is handled by the shared core in `../shared`.

## LAME (LGPL)

`av_transcoder.dylib` links `libmp3lame.dylib` dynamically. The install name is
`@loader_path/libmp3lame.dylib`, so both libraries must stay in this folder.

The committed library is a universal (`arm64;x86_64`) build of LAME 3.100:

- source: `https://downloads.sourceforge.net/project/lame/lame/3.100/lame-3.100.tar.gz`
- sha256: `ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e`
- headers/license: `lame/`

The LAME source tree is used **unmodified**. LAME 3.100's
`include/lame.h` sets `DEPRECATED_OR_OBSOLETE_CODE_REMOVED`, which makes
`lame_init_old` private, but its `include/libmp3lame.sym` still lists that
symbol. Instead of editing the source, pass a separate filtered export list
at link time. A copy is kept at `lame/libmp3lame.sym`.

Rebuild with:

```bash
# Path to the kept export list, outside the LAME source tree.
export LAME_SYM=/absolute/path/to/native_libs/macOS/transcode/lame/libmp3lame.sym
./configure --prefix=/tmp/lame --enable-shared --disable-static \
  --disable-frontend --disable-dependency-tracking
make -j"$(sysctl -n hw.ncpu)" \
  libmp3lame_la_LDFLAGS="-version-info 0:0 -export-symbols $LAME_SYM -no-undefined"
make install
```

To regenerate the export list from an upstream tarball without touching its
sources:

```bash
grep -v '^lame_init_old$' include/libmp3lame.sym > "$LAME_SYM"
```

Build once per architecture (`CFLAGS="-arch arm64 ..."` and
`CFLAGS="-arch x86_64 ..."`), using a separate prefix for each
(`/tmp/lame-arm64`, `/tmp/lame-x86_64`). For x86_64, configure with
`--host=x86_64-apple-darwin --build=aarch64-apple-darwin` so the SSE vector
library is enabled. Then combine:

```bash
lipo -create \
  /tmp/lame-arm64/lib/libmp3lame.0.dylib \
  /tmp/lame-x86_64/lib/libmp3lame.0.dylib \
  -output libmp3lame.dylib
install_name_tool -id "@loader_path/libmp3lame.dylib" libmp3lame.dylib
```

LAME is LGPL-2.0-or-later. See `lame/COPYING` and `lame/LICENSE`. Keep it as
a separate dynamic library; do not
statically link it into `av_transcoder.dylib`.

## Shared media core

WebM and Ogg transcoding use the portable core in `../shared`. Build it with:

```
cmake -S ../shared -B ../shared/build -DCMAKE_BUILD_TYPE=Release
cmake --build ../shared/build --parallel
```

This writes `media_core.dylib` into this folder automatically. See
`../shared/README.md` for details and prerequisites.
