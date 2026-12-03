# POSIX console raw mode library (macOS + Linux)

Builds `native_console.dylib` on macOS and `native_console.so` on Linux from
the same `native_console.cpp`. The library exposes only
`native_console_enable_raw_mode` and `native_console_disable_raw_mode`.

Both platforms use the same POSIX `termios` implementation. The library makes
no macOS-specific API calls.

## Requirements

- macOS: the Xcode Command Line Tools (`xcode-select --install`)
- Linux: a C++17 compiler (`g++` or `clang++`) and the system libc development
  headers
- CMake 3.20 or newer

## Build on macOS (universal arm64 + x86_64)

From the repository root:

```bash
cd native_libs/macOS/console
cmake -B build -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_ARCHITECTURES="arm64;x86_64" \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=11.0
cmake --build build --parallel
```

The build writes `native_console.dylib` directly into this folder
(`native_libs/macOS/console/`).

To build for only the host architecture, omit `-DCMAKE_OSX_ARCHITECTURES`:

```bash
cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel
```

Verify the macOS build:

```bash
lipo -info native_console.dylib
nm -gU native_console.dylib | grep native_console_
```

Expected exported symbols:

```text
_native_console_enable_raw_mode
_native_console_disable_raw_mode
```

## Build on Linux

The same source and CMake target build a Linux shared object:

```bash
cd native_libs/macOS/console
cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel
```

The build writes `native_console.so` directly into this folder
(`native_libs/macOS/console/`). The Dart binding loads this path on Linux.

Verify the Linux build:

```bash
file native_console.so
nm -D --defined-only native_console.so | grep native_console_
```

Expected exported symbols:

```text
native_console_enable_raw_mode
native_console_disable_raw_mode
```

## Rebuild from scratch

```bash
rm -rf build native_console.dylib native_console.so
```
