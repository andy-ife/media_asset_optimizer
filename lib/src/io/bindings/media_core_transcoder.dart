import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

typedef MediaCoreTranscoderNative = Int32 Function(
  Pointer<Utf8> inputPathUtf8,
  Pointer<Utf8> outputPathUtf8,
  Uint32 quality,
  Pointer<Int32> outCode,
);

typedef MediaCoreTranscoderDart = int Function(
  Pointer<Utf8> inputPathUtf8,
  Pointer<Utf8> outputPathUtf8,
  int quality,
  Pointer<Int32> outCode,
);

class MediaCoreTranscoder {
  /// Shared WebM core (libvpx + libwebm + libopus).
  ///
  /// Loaded on both macOS (`media_core.dylib`) and Windows (`media_core.dll`).
  MediaCoreTranscoder({this.dllPath});

  final String? dllPath;

  /// Write the output to a temp file.
  /// Do not pass the same path as inputPath and outputPath.
  ({int status, int hresult}) transcode({
    required String inputPath,
    required String outputPath,
    int quality = 85,
  }) {
    assert(inputPath != outputPath,
        'Do not pass the same path as inputPath and outputPath');

    final path = dllPath ??
        (Platform.isWindows
            ? 'native_libs/windows/media_core.dll'
            : 'native_libs/macOS/media_core.dylib');
    final lib = DynamicLibrary.open(path);
    final transcoder =
        lib.lookupFunction<MediaCoreTranscoderNative, MediaCoreTranscoderDart>(
            'media_core_transcode_webm');

    final inputPtr = inputPath.toNativeUtf8();
    final outputPtr = outputPath.toNativeUtf8();
    final codePtr = calloc<Int32>();

    try {
      final status = transcoder(inputPtr, outputPtr, quality, codePtr);
      return (status: status, hresult: codePtr.value);
    } finally {
      malloc.free(inputPtr);
      malloc.free(outputPtr);
      calloc.free(codePtr);
    }
  }
}
