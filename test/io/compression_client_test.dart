import 'dart:io';
import 'dart:typed_data';

import 'package:media_asset_optimizer/src/io/bindings/ffmpeg_transcoder.dart';
import 'package:media_asset_optimizer/src/io/compression_client.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../mocks/mock_io.dart';

void main() {
  group('CompressionClient', () {
    late MockFileSystemClient fs;
    late MockFfmpegTranscoder transcoder;
    late Uint8List imageBytes;
    late String smallerFile;
    final transcodedTo = <String>[];

    setUpAll(() {
      registerFallbackValue(Uint8List(0));
    });

    setUp(() {
      fs = MockFileSystemClient();
      transcoder = MockFfmpegTranscoder();
      transcodedTo.clear();
      smallerFile = '';
      imageBytes = File(p.join(
        Directory.current.path,
        'example/web/icons/Icon-192.png',
      )).readAsBytesSync();

      when(() => fs.isWindows).thenReturn(false);
      when(() => fs.isMacOS).thenReturn(false);
      when(() => fs.isLinux).thenReturn(true);
      when(() => fs.fileExists(any())).thenReturn(true);
      when(() => fs.readAsBytes(any())).thenReturn(imageBytes);
      when(() => fs.writeAsBytes(any(), any())).thenAnswer((_) {});
      when(() => fs.createFile(any())).thenAnswer((_) {});
      when(() => fs.deleteSync(any())).thenAnswer((_) {});
      when(() => fs.lengthSync(any())).thenAnswer((invocation) {
        final path = invocation.positionalArguments.first as String;
        return path == smallerFile ? 40 : 100;
      });
      when(() => transcoder.transcode(
            fs: fs,
            inputPath: any(named: 'inputPath'),
            outputPath: any(named: 'outputPath'),
            quality: any(named: 'quality'),
          )).thenAnswer((invocation) {
        transcodedTo.add(invocation.namedArguments[#outputPath] as String);
        return (status: 0, hresult: 0);
      });
    });

    CompressionClient getClient(
        {String? outputPath, MockFileSystemClient? curFs, int? quality}) {
      final client = CompressionClient(
        fs: curFs ?? fs,
        outputPath: outputPath,
        quality: quality,
      );
      client.fft = transcoder;
      return client;
    }

    test('overwrites the original image when no output path is set', () {
      getClient().compressImage('assets/logo.png');

      verify(() =>
              fs.writeAsBytes('assets/logo.png', any(that: isA<Uint8List>())))
          .called(1);
    });

    test('saves compressed image into output path', () {
      getClient(outputPath: 'out/compressed').compressImage('assets/logo.png');

      verify(() => fs.writeAsBytes(
          'out/compressed/logo.png', any(that: isA<Uint8List>()))).called(1);
    });

    test('transcodes into the output folder without touching the original', () {
      final outputDir = p.join('out', 'compressed');
      final target = p.join(outputDir, 'intro.mp4');
      smallerFile = target;

      final saved = getClient(outputPath: outputDir)
          .compressVideoOrAudio('videos/intro.mp4');

      expect(saved, 60);
      expect(transcodedTo, [target]);
      verifyNever(() => fs.writeAsBytes('videos/intro.mp4', any()));
      verifyNever(() => fs.deleteSync(any()));
    });

    test('leaves the original alone when transcoding saves no space', () {
      final saved = getClient(outputPath: p.join('out', 'compressed'))
          .compressVideoOrAudio('videos/intro.mp4');

      expect(saved, 0);
      verifyNever(() => fs.writeAsBytes(any(), any()));
    });

    test('correct transcoder is used for Windows and Linux', () {
      when(() => fs.isWindows).thenReturn(true);
      final winClient = CompressionClient(fs: fs);

      expect(winClient.mft, isNotNull);
      expect(winClient.avt, isNull);
      expect(winClient.fft, isNull);

      when(() => fs.isMacOS).thenReturn(true);
      when(() => fs.isWindows).thenReturn(false);
      final macClient = CompressionClient(fs: fs);

      expect(macClient.mft, isNull);
      expect(macClient.avt, isNotNull);
      expect(macClient.fft, isNull);
    });

    test('transcodes video/audio with the correct quality', () {
      final client = getClient(curFs: fs, quality: 49);
      client.compressVideoOrAudio('assets/logo.png');

      expect(client.fft, isNotNull);
      verify(() => client.fft!.transcode(
          fs: fs,
          inputPath: 'assets/logo.png',
          outputPath: '${fs.projectRoot}/.dart_tool/.temp/logo.png',
          quality: 49)).called(1);
    });
  });
}

class MockFfmpegTranscoder extends Mock implements FfmpegTranscoder {}
