# Build instructions

```
cmake .
```

```
cmake --build . --config Release
```

`mf_transcoder.dll` uses Media Foundation for video and for audio containers it
supports natively (for example `.mp3` and `.m4a`).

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
inputs are not currently routed through Media Foundation or the shared core on
Windows.
