import 'dart:isolate';

import 'package:media_asset_optimizer/src/exception/file_exception.dart';
import 'package:media_asset_optimizer/src/io/file/bindings/av_transcoder.dart';
import 'package:media_asset_optimizer/src/io/file/bindings/ffmpeg_transcoder.dart';
import 'package:media_asset_optimizer/src/io/file/bindings/image_transcoder.dart';
import 'package:media_asset_optimizer/src/io/file/bindings/mf_transcoder.dart';
import 'package:media_asset_optimizer/src/io/file/bindings/media_core_transcoder.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/exception/transcoder_exception.dart';
import 'package:media_asset_optimizer/src/models/asset_path.dart';
import 'package:media_asset_optimizer/src/utils/asset_utils.dart';
import 'package:path/path.dart' as p;

const defaultQuality = 80;

/// Handles compression operations.
///
/// Chosses the appropriate native transcoders for video/audio or the `image` package for images
class CompressionClient {
  /// Creates a compression client with a [FileSystemClient] and optional `quality`, `outputPath`,
  /// and `ffmpegPath` properties.
  ///
  /// Always use [CompressionClient.init] to initialize the native libraries before using it.
  CompressionClient({
    required this.fs,
    this.quality,
    this.outputPath,
    this.ffmpegPath,
  }) : img = ImageTranscoder();

  /// Initializes the native libraries
  Future<CompressionClient> init() async {
    final packageUri = Uri.parse(
      'package:media_asset_optimizer/media_asset_optimizer.dart',
    );
    final resolvedUri = await Isolate.resolvePackageUri(packageUri);
    if (resolvedUri == null) {
      // this shouldn't happen
      throw UnexpectedFileException(
        message: 'Could not resolve package path for media_asset_optimizer',
      );
    }
    String resolvedPath = p.normalize(p.dirname(p.dirname(resolvedUri.path)));

    if (fs.isWindows && resolvedPath.startsWith('\\')) {
      resolvedPath = resolvedPath.replaceFirst('\\', '');
    }

    final nativeLibsPath = p.join(resolvedPath, 'native_libs');

    if (fs.isWindows) {
      mft = MfTranscoder(
        dllPath: p.join(
          nativeLibsPath,
          'windows',
          'transcode',
          'mf_transcoder.dll',
        ),
      );
      mct = MediaCoreTranscoder(
        libPath: p.join(
          nativeLibsPath,
          'windows',
          'transcode',
          'media_core.dll',
        ),
      );
    } else if (fs.isMacOS) {
      avt = AvTranscoder(
        libraryPath: p.join(
          nativeLibsPath,
          'macOS',
          'transcode',
          'av_transcoder.dylib',
        ),
      );
      mct = MediaCoreTranscoder(
        libPath: p.join(
          nativeLibsPath,
          'macOS',
          'transcode',
          'media_core.dylib',
        ),
      );
    } else if (fs.isLinux) {
      fft = FfmpegTranscoder(ffmpegPath: ffmpegPath?.absolute);
    } else {
      throw UnsupportedPlatformException(null);
    }
    initialized = true;
    return this;
  }

  final FileSystemClient fs;

  /// File quality from 1 (smallest file) to 100 (best quality).
  ///
  /// Each media type keeps its own default when this is null.
  final int? quality;
  final AssetPath? outputPath;
  final AssetPath? ffmpegPath;

  late final ImageTranscoder img;
  AvTranscoder? avt;
  MfTranscoder? mft;
  MediaCoreTranscoder? mct;
  FfmpegTranscoder? fft;

  /// [CompressionClient] objects should always be created asynchronously via [CompressionClient.init]
  ///
  /// This is to ensure that the required native libraries are loaded properly
  bool initialized = false;

  int get _imageQuality => (quality ?? defaultQuality).clamp(1, 100).toInt();

  int get _videoQuality => (quality ?? defaultQuality).clamp(1, 100).toInt();

  /// Resolves the output path for [path], rejecting outputs that escape the
  /// output directory or point back at the input file.
  String _outputPathFor(String path) {
    final assetPath = AssetPath(projectRoot: fs.projectRoot, relative: path);
    final resolved = AssetUtils.getResolvedOutputPath2(
      fs.projectRoot,
      outputPath,
      assetPath,
    );
    if (outputPath == null) return resolved.absolute;

    final outputRoot = outputPath!.absolute;
    final normalizedOutput = resolved.absolute;
    final normalizedInput = assetPath.absolute;

    if (!p.isWithin(outputRoot, normalizedOutput)) {
      throw UnexpectedFileException(
        message:
            'Resolved output path "${resolved.relative}" is outside the output directory "${outputPath!.relative}"',
      );
    }
    if (normalizedOutput == normalizedInput) {
      throw UnexpectedFileException(
        message: 'Output path must be different from the input path: "$path"',
      );
    }
    return normalizedOutput;
  }

  double compressImage(String path) {
    final resolvedOutputPath = _outputPathFor(path);
    final inputBytes = fs.readAsBytes(path);
    final inputLength = inputBytes.lengthInBytes;

    final outputBytes = img.transcode(
      ext: p.extension(path),
      inputBytes: inputBytes,
      quality: _imageQuality,
    );
    final outputLength = outputBytes.lengthInBytes;

    if (outputLength < inputLength) {
      if (outputPath == null) {
        fs.writeAsBytes(path, outputBytes);
      } else {
        if (!fs.fileExists(outputPath!.absolute)) {
          fs.createFile(resolvedOutputPath);
        }
        fs.writeAsBytes(resolvedOutputPath, outputBytes);
      }
      return (inputLength - outputLength).toDouble();
    } else {
      return 0;
    }
  }

  double compressVideoOrAudio(String path) {
    final tempPath =
        outputPath == null
            ? p.join(fs.projectRoot, '.dart_tool', '.temp', p.basename(path))
            : _outputPathFor(path);

    try {
      if (!fs.fileExists(tempPath)) fs.createFile(tempPath);
      final inputLength = fs.lengthSync(path);

      final extension = p.extension(path).toLowerCase();
      final useWebmCore = extension == '.webm' && mct != null;
      final useOggCore = extension == '.ogg' && mct != null;
      final useMediaCore = useWebmCore || useOggCore;
      final useMacAudio =
          fs.isMacOS &&
          avt != null &&
          (extension == '.mp3' || extension == '.aac' || extension == '.wav');

      final ({int status, int hresult}) result =
          useWebmCore
              ? mct!.transcode(
                inputPath: path,
                outputPath: tempPath,
                quality: _videoQuality,
              )
              : useOggCore
              ? mct!.transcodeOgg(
                inputPath: path,
                outputPath: tempPath,
                quality: _videoQuality,
              )
              : useMacAudio
              ? avt!.transcodeAudio(
                inputPath: path,
                outputPath: tempPath,
                quality: _videoQuality,
              )
              : fs.isWindows
              ? mft!.transcode(
                inputPath: path,
                outputPath: tempPath,
                quality: _videoQuality,
              )
              : fs.isMacOS
              ? avt!.transcode(
                inputPath: path,
                outputPath: tempPath,
                quality: _videoQuality,
              )
              : fs.isLinux
              ? fft!.transcode(
                fs: fs,
                inputPath: path,
                outputPath: tempPath,
                quality: _videoQuality,
              )
              : throw UnsupportedPlatformException(null);

      if (result.status != 0) {
        throw useMediaCore
            ? getMediaCoreTranscoderException(result.status, result.hresult)
            : getTranscoderException(result.status, result.hresult, fs);
      }
      if (!fs.fileExists(tempPath) || fs.lengthSync(tempPath) == 0) {
        throw UnexpectedTranscoderException(result.hresult);
      }

      final outputLength = fs.lengthSync(tempPath);
      if (outputLength < inputLength) {
        final outputBytes = fs.readAsBytes(tempPath);

        // overwrite original if there is no outputPath
        if (outputPath == null) fs.writeAsBytes(path, outputBytes);

        return (inputLength - outputLength).toDouble();
      } else {
        // untouched
        return 0;
      }
    } on TranscoderException {
      rethrow;
    } on Exception catch (e) {
      throw getTranscoderException(e, null, fs);
    } finally {
      // delete tempFile if there is no outputPath
      if (fs.fileExists(tempPath) && outputPath == null) {
        fs.deleteSync(tempPath);
      }
    }
  }

  double? compressMedia(String path) {
    switch (AssetUtils.getAssetType(path)) {
      case AssetType.image:
        return compressImage(path);
      case AssetType.video:
        return compressVideoOrAudio(path);
      case AssetType.audio:
        return compressVideoOrAudio(path);
      case AssetType.unkown:
        return null;
    }
  }

  double? compressAllMedia(Iterable<String> paths) {
    double result = 0;
    for (var p in paths) {
      final size = compressMedia(p) ?? 0;
      result += size;
    }
    return result;
  }

  bool isCurrentlyUnsupported(String path) {
    final extension = p.extension(path).toLowerCase();
    if (!AssetUtils.allExtensions.contains(extension)) return true;
    return false;
  }
}
