# Shared WebM media core

`media_core.cpp` is the single, portable WebM transcoding implementation used on
both macOS and Windows. It is linked into a platform-specific dynamic library
that Dart loads once via FFI:

| Platform | Source | Output |
| --- | --- | --- |
| macOS | `media_core.cpp` | `native_libs/macOS/media_core.dylib` (universal `arm64;x86_64`) |
| Windows | `media_core.cpp` | `native_libs/windows/media_core.dll` (x64) |

The core statically links three permissively licensed third-party libraries:

- **libvpx** `v1.16.0` — VP9 decode/encode
- **libwebm** `libwebm-1.0.0.32` — WebM demux/mux
- **libopus** `1.6.1` — Opus decode/encode

Pinned URLs and SHA256 checksums live in `third_party/third_party.lock`.
Downloaded sources and build outputs live under `third_party/{src,build,install}`
and are gitignored.

## Supported streams

- video codec: `V_VP9`
- audio codec: `A_OPUS` (48 kHz, 1–2 channels)

VP8/Vorbis WebM files are rejected with `MEDIA_CORE_ERR_UNSUPPORTED_CODEC`.
No audio-only or video-only restrictions: either stream may be absent.

## Expected third-party layout

```
third_party/install/
  macos/universal/
    lib/libvpx.a
    lib/libwebm.a
    lib/libopus.a
    include/vpx/
    include/webm/
    include/opus/
  windows/x64/
    lib/vpxmd.lib          # or vpxmt.lib
    lib/webm.lib
    lib/opus.lib
    include/vpx/
    include/webm/
    include/opus/
```

## Build — macOS

From the repository root:

```bash
cmake -S native_libs/shared -B native_libs/shared/build \
  -DCMAKE_BUILD_TYPE=Release
cmake --build native_libs/shared/build --parallel
```

The universal dylib is written directly to `native_libs/macOS/media_core.dylib`.
Verify with:

```bash
lipo -info native_libs/macOS/media_core.dylib
nm -gU native_libs/macOS/media_core.dylib | grep media_core_transcode_webm
```

## Build — Windows (x64 Native Tools Command Prompt)

The CMake file detects `vpxmd.lib` and selects the matching `/MD` runtime. If
only `vpxmt.lib` is present it selects `/MT`; all three static libs **must** use
the same runtime.

```bat
set REPO=C:\path\to\media_asset_optimizer
cmake -S "%REPO%\native_libs\shared" -B "%REPO%\native_libs\shared\build" ^
  -G "Visual Studio 17 2022" -A x64 ^
  -DCMAKE_BUILD_TYPE=Release
cmake --build "%REPO%\native_libs\shared\build" --config Release --parallel
```

The DLL is written to `native_libs\windows\media_core.dll`. Confirm exports:

```powershell
dumpbin /exports native_libs\windows\media_core.dll | findstr media_core_transcode_webm
```

## C API

```c
int32_t media_core_transcode_webm(
    const char *input_path_utf8,
    const char *output_path_utf8,
    uint32_t quality,          // 1..100, 0 => 85
    int32_t *out_code);         // library detail code, 0 on success
```

Returns `MEDIA_CORE_OK` (`0`) on success. Status codes are declared in
`media_core.h` and mapped to Dart exceptions by
`getMediaCoreTranscoderException`.

## Notes

- Output is always a `.webm` file; the caller supplies a temp path with the
  original basename/extension and overwrites the source only if smaller.
- Encoded frames are buffered and sorted by timestamp before muxing, so
  video/audio interleaving is preserved without a second pass over the input.
- On macOS, rebuild third-party libs with `MACOSX_DEPLOYMENT_TARGET=11.0` if
  distributing to older systems; libvpx defaults to the host SDK version.
