# Build instructions

```
cmake .
```

```
cmake --build . --config Release
```

## Shared WebM core

WebM transcoding uses the portable core in `..\shared`. From an x64 Native Tools
Command Prompt:

```
cmake -S ..\shared -B ..\shared\build -G "Visual Studio 17 2022" -A x64
cmake --build ..\shared\build --config Release --parallel
```

This writes `media_core.dll` into this folder automatically. See
`..\shared\README.md` for details and prerequisites.