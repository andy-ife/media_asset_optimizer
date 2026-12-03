# Windows console raw mode library

Builds `native_console.dll` from `native_console.cpp`. The library exposes only
`native_console_enable_raw_mode` and `native_console_disable_raw_mode`.

## Requirements

- Visual Studio 2022 with the "Desktop development with C++" workload
- CMake 3.20 or newer

Use an **x64 Native Tools Command Prompt for VS 2022** so `cmake`, `cl`, and
`dumpbin` are on `PATH`.

## Build (x64)

From the repository root:

```bat
cd native_libs\windows\console
cmake -B build -G "Visual Studio 17 2022" -A x64
cmake --build build --config Release --parallel
```

The build writes `native_console.dll` directly into this folder
(`native_libs\windows\console\`). The import library is written under
`build\lib\`. No external libraries are required beyond the Windows SDK
(`kernel32`).

## Verify the build

```bat
dumpbin /exports native_console.dll | findstr native_console_
```

Expected exported symbols:

```text
native_console_enable_raw_mode
native_console_disable_raw_mode
```

To rebuild from scratch:

```bat
rmdir /s /q build
del native_console.dll
```
