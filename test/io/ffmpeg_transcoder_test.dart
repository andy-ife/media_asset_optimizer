import 'package:media_asset_optimizer/src/io/bindings/ffmpeg_transcoder.dart';
import 'package:media_asset_optimizer/src/io/file_system_client.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

import '../mocks/mock_io.dart';

void main() {
  group('FfmpegTranscoder', () {
    late MockFileSystemClient fs;
    late List<String> args;

    setUp(() {
      fs = MockFileSystemClient();
      when(() => fs.runProcess(any(), any())).thenAnswer((invocation) {
        args = invocation.positionalArguments[1] as List<String>;
        return FsProcessResult(0);
      });
    });

    List<String> transcode(String outputPath) {
      final result = const FfmpegTranscoder().transcode(
        fs: fs,
        inputPath: 'videos/clip',
        outputPath: outputPath,
      );
      expect(result.status, 0);
      return args;
    }

    test('keeps the existing H.264 + MP3 settings for non-webm outputs', () {
      expect(transcode('videos/clip.mp4'), [
        '-y',
        '-i',
        'videos/clip',
        '-c:v',
        'libx264',
        '-preset',
        'slow',
        '-crf',
        '21',
        '-c:a',
        'libmp3lame',
        '-ar',
        '44100',
        '-sample_fmt',
        's16p',
        '-b:a',
        '128k',
        'videos/clip.mp4',
      ]);
    });

    test('uses AV1 + Opus settings for .webm outputs', () {
      expect(transcode('videos/clip.webm'), [
        '-y',
        '-i',
        'videos/clip',
        '-c:v',
        'libaom-av1',
        '-cpu-used',
        '2',
        '-crf',
        '21',
        '-c:a',
        'libopus',
        '-ar',
        '48000',
        '-sample_fmt',
        's16',
        '-b:a',
        '128k',
        'videos/clip.webm',
      ]);
    });

    test('recognizes .webm outputs regardless of case', () {
      expect(transcode('videos/clip.WEBM'), contains('libaom-av1'));
      expect(transcode('videos/clip.WEBM'), contains('libopus'));
    });
  });
}
