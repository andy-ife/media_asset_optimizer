# Build instructions

Run the following from the native_libs/windows/transcode:

```
cmake -S . -B build
```

```
cmake --build build --config Release
```

`mf_transcoder.dll` uses Media Foundation for video and audio. Video outputs
(`.mp4`/`.m4v`/`.mov`/`.3gp`/`.3g2`) are H.264 High profile with MP3 audio. The
sink writer's input types must include `MF_MT_AVG_BITRATE`,
`MF_MT_MPEG2_PROFILE`, `MF_MT_PIXEL_ASPECT_RATIO`, and `MF_MT_INTERLACE_MODE`;
omitting any of them makes `SetInputMediaType` fail with `MF_E_INVALIDTYPE`.

Audio outputs keep their input container:

- `.mp3` / `.m4a`: MP3, 128 kbps, 44100 Hz, 16-bit
- `.aac`: raw ADTS AAC, 44100 or 48000 Hz, 16-bit (96/128/160/192 kbps based on quality)
- `.wav`: 16-bit PCM WAV; the sample rate is capped by quality (90+: source
  rate up to 48 kHz, 85–89: 32 kHz, 70–84: 22.05 kHz, 50–69: 16 kHz,
  30–49: 11.025 kHz, below 30: 8 kHz). Channels are preserved (1–2).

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
