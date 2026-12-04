import 'package:media_asset_optimizer/src/io/file/bindings/ffmpeg_transcoder.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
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
        '23',
        '-c:a',
        'libmp3lame',
        '-ar',
        '44100',
        '-sample_fmt',
        's16p',
        '-b:a',
        '120k',
        'videos/clip.mp4',
      ]);
    });

    test('uses VP9 + Opus settings for .webm outputs', () {
      expect(transcode('videos/clip.webm'), [
        '-y',
        '-i',
        'videos/clip',
        '-c:v',
        'libvpx-vp9',
        '-cpu-used',
        '2',
        '-crf',
        '23',
        '-c:a',
        'libopus',
        '-ar',
        '48000',
        '-sample_fmt',
        's16',
        '-b:a',
        '120k',
        'videos/clip.webm',
      ]);
    });

    test('uses AAC settings for .aac outputs', () {
      expect(transcode('audio/clip.aac'), [
        '-y',
        '-i',
        'videos/clip',
        '-c:v',
        'libx264',
        '-preset',
        'slow',
        '-crf',
        '23',
        '-c:a',
        'aac',
        '-ar',
        '44100',
        '-sample_fmt',
        'fltp',
        '-b:a',
        '120k',
        'audio/clip.aac',
      ]);
    });

    test('uses Vorbis settings for .ogg outputs', () {
      expect(transcode('audio/clip.ogg'), [
        '-y',
        '-i',
        'videos/clip',
        '-c:v',
        'libx264',
        '-preset',
        'slow',
        '-crf',
        '23',
        '-c:a',
        'libvorbis',
        '-ar',
        '44100',
        '-sample_fmt',
        'fltp',
        '-b:a',
        '120k',
        'audio/clip.ogg',
      ]);
    });

    test('recognizes special extensions regardless of case', () {
      expect(transcode('videos/clip.WEBM'), contains('libvpx-vp9'));
      expect(transcode('videos/clip.WEBM'), contains('libopus'));
      expect(transcode('audio/clip.AAC'), contains('aac'));
      expect(transcode('audio/clip.AAC'), contains('fltp'));
      expect(transcode('audio/clip.OGG'), contains('libvorbis'));
      expect(transcode('audio/clip.OGG'), contains('fltp'));
    });
  });
}
