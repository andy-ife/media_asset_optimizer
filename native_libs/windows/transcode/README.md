# Build instructions

Run the following from the native_libs/windows/transcode:

```
cmake -S . -B build
```

```
cmake --build build --config Release
```

`mf_transcoder.dll` uses Media Foundation for video and audio. Audio outputs keep
their input container:

- `.mp3` / `.m4a`: MP3, 128 kbps, 44100 Hz, 16-bit
- `.aac`: raw ADTS AAC, 44100 or 48000 Hz, 16-bit (96/128/160/192 kbps based on quality)
- `.wav`: 16-bit PCM WAV at the input sample rate

## Shared media core (WebM + Ogg)

WebM and Ogg Vorbis transcoding use the portable core in `..\shared`. From an
x64 Native Tools Command Prompt:

```
cmake -S ..\shared -B ..\shared\build -G "Visual Studio 17 2022" -A x64
cmake --build ..\shared\build --config Release --parallel
```

This writes `media_core.dll` into this folder automatically. The build needs
static libogg and libvorbis libraries in
`..\shared\third_party\install\windows\x64`; see `..\shared\README.md` for the
exact layout and build commands.

`.ogg` files are routed to `media_core.dll` on Windows. Raw `.aac` and `.wav`
files are handled by `mf_transcoder.dll`; the shared core is only used for WebM
and Ogg.
