import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/exception/file_exception.dart';
import 'package:media_asset_optimizer/src/utils/asset_utils.dart';

sealed class TranscoderException implements Exception {
  final int? osCode;
  const TranscoderException(this.osCode);

  @override
  String toString() => 'An error occured while transcoding: $osCode';
}

class InvalidArgumentException extends TranscoderException {
  const InvalidArgumentException(super.osCode);
  @override
  String toString() => 'Invalid arguments passed to the transcoder: $osCode';
}

class Utf8ConversionException extends TranscoderException {
  const Utf8ConversionException(super.osCode);
  @override
  String toString() => 'An error occurred during utf-8 conversion: $osCode';
}

class CommunicationInitException extends TranscoderException {
  const CommunicationInitException(super.osCode);
  @override
  String toString() => 'Error initializing communication: $osCode';
}

class MfStartupException extends TranscoderException {
  const MfStartupException(super.osCode);
  @override
  String toString() =>
      'An error occurred while trying to initialize the Windows MediaFoundation APIs: $osCode';
}

class SourceReaderException extends TranscoderException {
  const SourceReaderException(super.osCode);
  @override
  String toString() => 'An error occurred while parsing the input: $osCode';
}

class SinkWriterException extends TranscoderException {
  const SinkWriterException(super.osCode);
  @override
  String toString() => 'An error occurred while processing the output: $osCode';
}

class MediaTypeException extends TranscoderException {
  const MediaTypeException(super.osCode);
  @override
  String toString() => 'Invalid media type: $osCode';
}

class StreamSetupException extends TranscoderException {
  const StreamSetupException(super.osCode);
  @override
  String toString() => 'An error occured while setting up the stream: $osCode';
}

class PipelineException extends TranscoderException {
  const PipelineException(super.osCode);
  @override
  String toString() =>
      'An error occured while transcoding a video/audio stream: $osCode';
}

class UnsupportedVideoFormatException extends TranscoderException {
  const UnsupportedVideoFormatException(super.osCode);
  @override
  String toString() =>
      'Unsupported output container. Use .mp4, .m4v, .mov, .3gp or .3g2 for video, or a supported audio container for your platform: $osCode';
}

class UnsupportedImageFormatException extends TranscoderException {
  const UnsupportedImageFormatException(super.osCode);

  @override
  String toString() =>
      'Unsupported output container. Use one of ${AssetUtils.imageExtensions.join(',')}';
}

class InvalidImageFormatException extends TranscoderException {
  const InvalidImageFormatException(super.osCode);
  @override
  String toString() =>
      'The file contents are invalid or do not match its claimed extension';
}

class UnsupportedAudioOnlyException extends TranscoderException {
  const UnsupportedAudioOnlyException(super.osCode);
  @override
  String toString() =>
      'The macOS video transcoder requires a video stream: $osCode';
}

class UnsupportedAudioFormatException extends TranscoderException {
  const UnsupportedAudioFormatException(super.osCode);
  @override
  String toString() =>
      'Unsupported audio format. Only 1-2 channels are supported: $osCode';
}

class AudioDecodingException extends TranscoderException {
  const AudioDecodingException(super.osCode);
  @override
  String toString() =>
      'An error occurred while decoding the audio input: $osCode';
}

class AudioEncodingException extends TranscoderException {
  const AudioEncodingException(super.osCode);
  @override
  String toString() =>
      'An error occurred while encoding the audio output: $osCode';
}

class AudioIoException extends TranscoderException {
  const AudioIoException(super.osCode);
  @override
  String toString() => 'Audio file I/O failed: $osCode';
}

class AssetLoadingException extends TranscoderException {
  const AssetLoadingException(super.osCode);
  @override
  String toString() => 'An error occurred while loading an asset: $osCode';
}

class ReaderInitializationException extends TranscoderException {
  const ReaderInitializationException(super.osCode);
  @override
  String toString() => 'An error occurred while parsing the input: $osCode';
}

class WriterInitializationException extends TranscoderException {
  const WriterInitializationException(super.osCode);
  @override
  String toString() => 'An error occurred while processing the output: $osCode';
}

class UnexpectedTranscoderException extends TranscoderException {
  const UnexpectedTranscoderException(super.osCode);
  @override
  String toString() => 'An unexpected error occurred while transcoding';
}

class UnsupportedPlatformException extends TranscoderException {
  const UnsupportedPlatformException(super.osCode);
  @override
  String toString() => 'Unsupported platform';
}

class FfmpegNotFoundException extends TranscoderException {
  const FfmpegNotFoundException(super.osCode);
  @override
  String toString() =>
      'Ffmpeg not found. Please download ffmpeg and add it to the PATH environment variable or specify `ffmpeg-path` as an argument\nhttps://ffmpeg.org/download.html';
}

class InvalidFfmpegPathException extends TranscoderException {
  const InvalidFfmpegPathException(super.osCode);
  @override
  String toString() => 'Ffmpeg not found at the specified path';
}

class FfmpegTranscodingFailedException extends TranscoderException {
  const FfmpegTranscodingFailedException(super.osCode);
  @override
  String toString() =>
      'Ffmpeg transcoding failed. The file format or codec may be unsupported: $osCode';
}

class InsufficientFfmpegPermissionsException extends TranscoderException {
  const InsufficientFfmpegPermissionsException(super.osCode);
  @override
  String toString() =>
      'Insufficient permissions to execute `ffmpeg`. Please ensure `ffmpeg is executable and you have sufficient permissions to run it: $osCode`';
}

class OutOfMemoryException extends TranscoderException {
  const OutOfMemoryException(super.osCode);
  @override
  String toString() => 'Out of memory while running ffmpeg: $osCode';
}

class IsADirectoryException extends TranscoderException {
  const IsADirectoryException(super.osCode);
  @override
  String toString() =>
      'Sorry. We tried reading/writing from a directory instead of a file. Please ensure all file paths are valid';
}

class MediaCoreInvalidArgumentException extends TranscoderException {
  const MediaCoreInvalidArgumentException(super.osCode);
  @override
  String toString() =>
      'Invalid arguments passed to the media core transcoder: $osCode';
}

class MediaCoreUtf8ConversionException extends TranscoderException {
  const MediaCoreUtf8ConversionException(super.osCode);
  @override
  String toString() =>
      'UTF-8 path conversion failed in the media core transcoder: $osCode';
}

class MediaCoreUnsupportedContainerException extends TranscoderException {
  const MediaCoreUnsupportedContainerException(super.osCode);
  @override
  String toString() =>
      'Unsupported output container for the media core: $osCode';
}

class MediaCoreUnsupportedCodecException extends TranscoderException {
  const MediaCoreUnsupportedCodecException(super.osCode);
  @override
  String toString() =>
      'Unsupported codec. WebM supports VP9 video and Opus audio; Ogg supports Vorbis audio: $osCode';
}

class MediaCoreDemuxException extends TranscoderException {
  const MediaCoreDemuxException(super.osCode);
  @override
  String toString() => 'Could not read the input media file: $osCode';
}

class MediaCoreVideoException extends TranscoderException {
  const MediaCoreVideoException(super.osCode);
  @override
  String toString() => 'VP9 video transcoding failed: $osCode';
}

class MediaCoreAudioException extends TranscoderException {
  const MediaCoreAudioException(super.osCode);
  @override
  String toString() => 'Audio transcoding failed: $osCode';
}

class MediaCoreMuxerException extends TranscoderException {
  const MediaCoreMuxerException(super.osCode);
  @override
  String toString() => 'Could not write the output media file: $osCode';
}

class MediaCorePipelineException extends TranscoderException {
  const MediaCorePipelineException(super.osCode);
  @override
  String toString() => 'Media transcoding pipeline failed: $osCode';
}

class MediaCoreOutOfMemoryException extends TranscoderException {
  const MediaCoreOutOfMemoryException(super.osCode);
  @override
  String toString() => 'Out of memory while transcoding media: $osCode';
}

class MediaCoreIoException extends TranscoderException {
  const MediaCoreIoException(super.osCode);
  @override
  String toString() => 'Media file I/O failed: $osCode';
}

TranscoderException getMediaCoreTranscoderException(int code, int? osCode) {
  switch (code) {
    case 1:
      return MediaCoreInvalidArgumentException(osCode);
    case 2:
      return MediaCoreUtf8ConversionException(osCode);
    case 3:
      return MediaCoreUnsupportedContainerException(osCode);
    case 4:
      return MediaCoreUnsupportedCodecException(osCode);
    case 5:
      return MediaCoreDemuxException(osCode);
    case 6:
      return MediaCoreVideoException(osCode);
    case 7:
      return MediaCoreAudioException(osCode);
    case 8:
      return MediaCoreMuxerException(osCode);
    case 9:
      return MediaCorePipelineException(osCode);
    case 10:
      return MediaCoreOutOfMemoryException(osCode);
    case 11:
      return MediaCoreIoException(osCode);
    default:
      return UnexpectedTranscoderException(osCode);
  }
}

TranscoderException getTranscoderException(
  dynamic code,
  int? osCode,
  FileSystemClient fs,
) {
  if (code is Exception) {
    throw UnexpectedFileException(message: code.toString());
  } else if (code is int) {
    if (fs.isWindows) {
      late final TranscoderException error;
      switch (code) {
        case 1:
          error = InvalidArgumentException(osCode);
          break;
        case 2:
          error = Utf8ConversionException(osCode);
          break;
        case 3:
          error = CommunicationInitException(osCode);
          break;
        case 4:
          error = MfStartupException(osCode);
          break;
        case 5:
          error = ReaderInitializationException(osCode);
          break;
        case 6:
          error = WriterInitializationException(osCode);
          break;
        case 7:
          error = MediaTypeException(osCode);
          break;
        case 8:
          error = StreamSetupException(osCode);
          break;
        case 9:
          error = PipelineException(osCode);
          break;
        case 10:
          error = UnsupportedVideoFormatException(osCode);
          break;
        case 11:
          error = UnsupportedAudioFormatException(osCode);
          break;
        case 12:
          error = AudioDecodingException(osCode);
          break;
        case 13:
          error = AudioEncodingException(osCode);
          break;
        case 14:
          error = AudioIoException(osCode);
          break;
        default:
          error = UnexpectedTranscoderException(osCode);
          break;
      }
      return error;
    } else if (fs.isMacOS) {
      late final TranscoderException error;
      switch (code) {
        case 1:
          error = InvalidArgumentException(osCode);
          break;
        case 2:
          error = Utf8ConversionException(osCode);
          break;
        case 3:
          error = AssetLoadingException(osCode);
          break;
        case 4:
          error = ReaderInitializationException(osCode);
          break;
        case 5:
          error = WriterInitializationException(osCode);
          break;
        case 6:
          error = StreamSetupException(osCode);
          break;
        case 7:
          error = PipelineException(osCode);
          break;
        case 8:
          error = UnsupportedAudioOnlyException(osCode);
          break;
        case 9:
          error = UnsupportedVideoFormatException(osCode);
          break;
        case 10:
          error = UnsupportedAudioFormatException(osCode);
          break;
        case 11:
          error = AudioDecodingException(osCode);
          break;
        case 12:
          error = AudioEncodingException(osCode);
          break;
        case 13:
          error = AudioIoException(osCode);
          break;
        default:
          error = UnexpectedTranscoderException(osCode);
          break;
      }
      return error;
    } else if (fs.isLinux) {
      late final TranscoderException error;
      switch (code) {
        case 126:
          error = InsufficientFfmpegPermissionsException(osCode);
          break;
        case 127:
          error = FfmpegNotFoundException(null);
          break;
        case 137:
          error = OutOfMemoryException(osCode);
          break;
        case 234:
          error = FfmpegTranscodingFailedException(osCode);
          break;
        case 235:
          error = IsADirectoryException(osCode);
          break;
        default:
          error = UnexpectedTranscoderException(osCode);
      }
      return error;
    } else {
      throw UnsupportedPlatformException(null);
    }
  } else {
    throw UnexpectedTranscoderException(null);
  }
}
