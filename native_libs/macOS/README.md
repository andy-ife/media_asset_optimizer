# Build instructions

```
cmake -B build -DCMAKE_BUILD_TYPE=Release
```

```
cmake --build build
```

Move the compiled .dylib from /build to /macOS

## Shared WebM core

WebM transcoding uses the portable core in `../shared`. Build it with:

```
cmake -S ../shared -B ../shared/build -DCMAKE_BUILD_TYPE=Release
cmake --build ../shared/build --parallel
```

This writes `media_core.dylib` into this folder automatically. See
`../shared/README.md` for details and prerequisites.