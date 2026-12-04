import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

typedef MediaCoreTranscoderNative =
    Int32 Function(
      Pointer<Utf8> inputPathUtf8,
      Pointer<Utf8> outputPathUtf8,
      Uint32 quality,
      Pointer<Int32> outCode,
    );

typedef MediaCoreTranscoderDart =
    int Function(
      Pointer<Utf8> inputPathUtf8,
      Pointer<Utf8> outputPathUtf8,
      int quality,
      Pointer<Int32> outCode,
    );

class MediaCoreTranscoder {
  /// Shared media core (libvpx + libwebm + libopus, plus Ogg/Vorbis).
  ///
  /// Loaded on both macOS (`media_core.dylib`) and Windows (`media_core.dll`).
  MediaCoreTranscoder({this.libPath});

  final String? libPath;

  /// Write the output to a temp file.
  /// Do not pass the same path as inputPath and outputPath.
  ({int status, int hresult}) transcode({
    required String inputPath,
    required String outputPath,
    int quality = 80,
  }) => _run('media_core_transcode_webm', inputPath, outputPath, quality);

  /// Write the output to a temp file.
  /// Do not pass the same path as inputPath and outputPath.
  ({int status, int hresult}) transcodeOgg({
    required String inputPath,
    required String outputPath,
    int quality = 85,
  }) => _run('media_core_transcode_ogg', inputPath, outputPath, quality);

  ({int status, int hresult}) _run(
    String symbol,
    String inputPath,
    String outputPath,
    int quality,
  ) {
    assert(
      inputPath != outputPath,
      'Do not pass the same path as inputPath and outputPath',
    );

    final path =
        libPath ??
        (Platform.isWindows
            ? 'native_libs/windows/transcode/media_core.dll'
            : 'native_libs/macOS/transcode/media_core.dylib');
    final lib = DynamicLibrary.open(path);
    final transcoder = lib
        .lookupFunction<MediaCoreTranscoderNative, MediaCoreTranscoderDart>(
          symbol,
        );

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
