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
| `.mp3` | LAME (`libmp3lame.dylib`) | VBR; quality 85 maps to LAME VBR q1 |
| `.aac` | AudioToolbox | Raw ADTS AAC, 32–256 kbps |
| `.wav` | AudioToolbox | 16-bit PCM at the input sample rate |

Input decoding uses `ExtAudioFile`, so MP3, AAC/ADTS, M4A and WAV inputs are
accepted. Ogg Vorbis is handled by the shared core in `../shared`.

## LAME (LGPL)

`av_transcoder.dylib` links `libmp3lame.dylib` dynamically. The install name is
`@loader_path/libmp3lame.dylib`, so both libraries must stay in this folder.

The committed library is a universal (`arm64;x86_64`) build of LAME 3.100:

- source: `https://downloads.sourceforge.net/project/lame/lame/3.100/lame-3.100.tar.gz`
- sha256: `ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e`
- headers/license: `third_party/lame/`

Rebuild with:

```bash
./configure --prefix=/tmp/lame --enable-shared --disable-static \
  --disable-frontend --disable-dependency-tracking
# LAME 3.100 still lists the removed lame_init_old symbol.
sed -i '' '/lame_init_old/d' include/libmp3lame.sym
make -j"$(sysctl -n hw.ncpu)"
make install
```

Build once per architecture (`CFLAGS="-arch arm64 ..."` and
`CFLAGS="-arch x86_64 ..."`), then combine:

```bash
lipo -create \
  /tmp/lame-arm64/lib/libmp3lame.0.dylib \
  /tmp/lame-x86_64/lib/libmp3lame.0.dylib \
  -output libmp3lame.dylib
install_name_tool -id "@loader_path/libmp3lame.dylib" libmp3lame.dylib
```

LAME is LGPL-2.0. See `third_party/lame/COPYING` and
`third_party/lame/LICENSE`. Keep it as a separate dynamic library; do not
statically link it into `av_transcoder.dylib`.

## Shared media core

WebM and Ogg transcoding use the portable core in `../shared`. Build it with:

```
cmake -S ../shared -B ../shared/build -DCMAKE_BUILD_TYPE=Release
cmake --build ../shared/build --parallel
```

This writes `media_core.dylib` into this folder automatically. See
`../shared/README.md` for details and prerequisites.
