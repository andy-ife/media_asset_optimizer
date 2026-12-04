import 'dart:ffi';

import 'package:ffi/ffi.dart';

typedef AvTranscoderNative =
    Int32 Function(
      Pointer<Utf8> inputPathUtf8,
      Pointer<Utf8> outputPathUtf8,
      Uint32 quality,
      Pointer<Int32> outOSStatus,
    );

typedef AvTranscoderDart =
    int Function(
      Pointer<Utf8> inputPathUtf8,
      Pointer<Utf8> outputPathUtf8,
      int quality,
      Pointer<Int32> outOSStatus,
    );

class AvTranscoder {
  /// AVFoundation
  ///
  /// Native OS-level transcoding for macOS
  AvTranscoder({this.libraryPath});

  final String? libraryPath;

  /// Write the output to a temp file
  /// Do not pass the same path as inputPath and outputPath
  ({int status, int hresult}) transcode({
    required String inputPath,
    required String outputPath,
    int quality = 80,
  }) {
    return _run('av_transcode_to_h264_mp3', inputPath, outputPath, quality);
  }

  /// Write the output to a temp file.
  /// Do not pass the same path as inputPath and outputPath.
  ({int status, int hresult}) transcodeAudio({
    required String inputPath,
    required String outputPath,
    int quality = 85,
  }) {
    return _run('av_transcode_audio', inputPath, outputPath, quality);
  }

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

    final lib = DynamicLibrary.open(
      libraryPath ?? 'native_libs/macOS/transcode/av_transcoder.dylib',
    );
    final transcoder = lib.lookupFunction<AvTranscoderNative, AvTranscoderDart>(
      symbol,
    );

    final inputPtr = inputPath.toNativeUtf8();
    final outputPtr = outputPath.toNativeUtf8();
    final hrPtr = calloc<Int32>();

    try {
      final status = transcoder(inputPtr, outputPtr, quality, hrPtr);
      return (status: status, hresult: hrPtr.value);
    } finally {
      malloc.free(inputPtr);
      malloc.free(outputPtr);
      calloc.free(hrPtr);
    }
  }
}
