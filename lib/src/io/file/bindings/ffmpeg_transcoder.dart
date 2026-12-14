import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/exception/file_exception.dart';
import 'package:path/path.dart' as p;

class FfmpegTranscoder {
  /// Uses pre-installed ffmpeg binary on the user's system
  ///
  /// If ffmpeg is missing, transcoding fails
  const FfmpegTranscoder({this.ffmpegPath});
  final String? ffmpegPath;

  /// Write the output to a temp file.
  /// Do not pass the same path as inputPath and outputPath
  ({int status, int hresult}) transcode({
    required FileSystemClient fs,
    required String inputPath,
    required String outputPath,
    int quality = 80,
  }) {
    assert(
      inputPath != outputPath,
      'Do not pass the same path as inputPath and outputPath',
    );

    final normalizedQuality = quality <= 0 ? 85 : quality.clamp(1, 100).toInt();
    // Map quality (higher is better) to H.264 CRF (higher is smaller).
    // Quality 85 keeps the previous default of CRF 21.
    final crf = (21 + (85 - normalizedQuality) * (30 / 84)).round().clamp(
      0,
      51,
    );
    final audioBitrate = (normalizedQuality * 1.5).round().clamp(32, 320);

    final extension = p.extension(outputPath).toLowerCase();
    final isWebm = extension == '.webm';
    final isAac = extension == '.aac';
    final isOgg = extension == '.ogg';

    final audioCodec =
        isWebm
            ? 'libopus'
            : isAac
            ? 'aac'
            : isOgg
            ? 'libvorbis'
            : 'libmp3lame';
    final sampleFormat =
        isWebm
            ? 's16'
            : (isAac || isOgg)
            ? 'fltp'
            : 's16p';

    final command = ffmpegPath ?? 'ffmpeg';
    final args = [
      '-y',
      '-i',
      inputPath,
      '-c:v',
      isWebm ? 'libvpx-vp9' : 'libx264',
      ...(isWebm ? ['-cpu-used', '2'] : ['-preset', 'slow']),
      '-crf',
      '$crf',
      '-c:a',
      audioCodec,
      '-ar',
      isWebm ? '48000' : '44100',
      '-sample_fmt',
      sampleFormat,
      '-b:a',
      '${audioBitrate}k',
      outputPath,
    ];

    late final FsProcessResult result;
    try {
      result = fs.runProcess(command, args);
    } catch (e) {
      throw FFmpegProcessException(reason: e.toString());
    }

    return (status: result.exitCode, hresult: result.exitCode);
  }
}
