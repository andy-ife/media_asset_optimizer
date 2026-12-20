import 'dart:io';
import 'dart:typed_data';
import 'package:media_asset_optimizer/src/exception/file_exception.dart';
import 'package:media_asset_optimizer/src/io/file/compression_client.dart';
import 'package:media_asset_optimizer/src/models/asset_path.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../mocks/mock_io.dart';
import '../mocks/sample_data.dart';

void main() {
  AssetPath sampleAsset(String relative) =>
      AssetPath(projectRoot: sampleProjectRoot, relative: relative);
  group('CompressionClient', () {
    late MockFileSystemClient defaultFs;
    late MockFfmpegTranscoder transcoder;
    late Uint8List imageBytes;
    late String smallerFile;
    final transcodedTo = <String>[];

    setUpAll(() {
      registerFallbackValue(Uint8List(0));
      registerFallbackValue(MockFileSystemClient());
    });

    setUp(() {
      defaultFs = MockFileSystemClient();
      transcoder = MockFfmpegTranscoder();
      transcodedTo.clear();
      smallerFile = '';
      imageBytes =
          File(
            p.join(Directory.current.path, 'test/fixtures/flutter-logo.png'),
          ).readAsBytesSync();

      when(() => defaultFs.readAsBytes(any())).thenReturn(imageBytes);
      when(() => defaultFs.lengthSync(any())).thenAnswer((invocation) {
        final path = invocation.positionalArguments.first as String;
        return path == smallerFile ? 40 : 100;
      });
      when(
        () => transcoder.transcode(
          fs: any(named: 'fs'),
          inputPath: any(named: 'inputPath'),
          outputPath: any(named: 'outputPath'),
          quality: any(named: 'quality'),
        ),
      ).thenAnswer((invocation) {
        transcodedTo.add(invocation.namedArguments[#outputPath] as String);
        return (status: 0, hresult: 0);
      });
    });

    CompressionClient getClient({
      String? outputPath,
      MockFileSystemClient? fs,
      int? quality,
      String? ffmpegPath,
    }) {
      final fileSystem = fs ?? defaultFs;
      final client = CompressionClient(
        fs: fileSystem,
        outputPath:
            outputPath == null
                ? null
                : AssetPath(
                  projectRoot: fileSystem.projectRoot,
                  relative: outputPath,
                ),
        quality: quality,
        ffmpegPath:
            ffmpegPath == null
                ? null
                : AssetPath(
                  projectRoot: fileSystem.projectRoot,
                  relative: ffmpegPath,
                  skipRelativeCheck: true,
                ),
      );
      client.fft = transcoder;
      return client;
    }

    test('overwrites the original image when no output path is set', () {
      getClient().compressImage(sampleAsset('assets/logo.png'));

      verify(
        () => defaultFs.writeAsBytes(
          p.join(sampleProjectRoot, 'assets/logo.png'),
          any(that: isA<Uint8List>()),
        ),
      ).called(1);
    });

    test('saves compressed image into output path', () {
      final outputDir = p.join(defaultFs.projectRoot, 'out', 'compressed');
      getClient(
        outputPath: outputDir,
      ).compressImage(sampleAsset('assets/logo.png'));

      verify(
        () => defaultFs.writeAsBytes(
          p.join(outputDir, 'assets/logo.png'),
          any(that: isA<Uint8List>()),
        ),
      ).called(1);
    });

    test('rejects output paths that escape the output directory', () {
      final client = getClient(
        outputPath: p.join(defaultFs.projectRoot, 'out', 'compressed'),
      );
      expect(
        () =>
            client.compressVideoOrAudio(sampleAsset('../../outside/track.mp3')),
        throwsA(isA<NotRelativeToProjectRootException>()),
      );
    });

    test('rejects an output path that is the input path', () {
      final client = getClient(outputPath: '.');
      smallerFile = p.join(
        sampleProjectRoot,
        '.dart_tool',
        '.temp',
        'track.mp3',
      );
      expect(
        () => client.compressVideoOrAudio(sampleAsset('assets/track.mp3')),
        throwsA(isA<UnexpectedFileException>()),
      );
    });

    test('transcodes into the output folder without touching the original', () {
      final outputDir = p.join(defaultFs.projectRoot, 'out', 'compressed');
      final target = p.join(outputDir, 'videos', 'intro.mp4');
      final tempPath = p.join(
        defaultFs.projectRoot,
        '.dart_tool',
        '.temp',
        'intro.mp4',
      );
      smallerFile = tempPath;

      final saved = getClient(
        outputPath: outputDir,
      ).compressVideoOrAudio(sampleAsset('videos/intro.mp4'));

      expect(saved, 60);
      expect(transcodedTo, [tempPath]);
      verify(
        () => defaultFs.writeAsBytes(target, any(that: isA<Uint8List>())),
      ).called(1);
      verify(() => defaultFs.deleteSync(tempPath)).called(1);
      verifyNever(
        () => defaultFs.writeAsBytes(
          p.join(sampleProjectRoot, 'videos/intro.mp4'),
          any(),
        ),
      );
    });

    test('leaves the original alone when transcoding saves no space', () {
      final saved = getClient(
        outputPath: p.join(defaultFs.projectRoot, 'out', 'compressed'),
      ).compressVideoOrAudio(sampleAsset('videos/intro.mp4'));

      expect(saved, 0);
      verifyNever(() => defaultFs.writeAsBytes(any(), any()));
    });

    test('correct transcoder is used for Windows and Linux', () async {
      when(() => defaultFs.isWindows).thenReturn(true);
      final winClient = await CompressionClient(fs: defaultFs).init();

      expect(winClient.mft, isNotNull);
      expect(winClient.avt, isNull);
      expect(winClient.mct, isNotNull);
      expect(winClient.fft, isNull);

      when(() => defaultFs.isMacOS).thenReturn(true);
      when(() => defaultFs.isWindows).thenReturn(false);
      final macClient = await CompressionClient(fs: defaultFs).init();

      expect(macClient.mft, isNull);
      expect(macClient.avt, isNotNull);
      expect(macClient.mct, isNotNull);
      expect(macClient.fft, isNull);
    });

    test('uses the WebM media core for .webm files', () {
      final mct = MockMediaCoreTranscoder();
      when(
        () => mct.transcode(
          inputPath: any(named: 'inputPath'),
          outputPath: any(named: 'outputPath'),
          quality: any(named: 'quality'),
        ),
      ).thenAnswer((invocation) {
        transcodedTo.add(invocation.namedArguments[#outputPath] as String);
        return (status: 0, hresult: 0);
      });

      final outputDir = p.join(defaultFs.projectRoot, 'out', 'compressed');
      final target = p.join(outputDir, 'videos', 'intro.webm');
      final tempPath = p.join(
        defaultFs.projectRoot,
        '.dart_tool',
        '.temp',
        'intro.webm',
      );
      smallerFile = tempPath;

      final client = getClient(outputPath: outputDir)..mct = mct;
      final saved = client.compressVideoOrAudio(
        sampleAsset('videos/intro.webm'),
      );

      expect(saved, 60);
      expect(transcodedTo, [tempPath]);
      verify(
        () => mct.transcode(
          inputPath: p.join(sampleProjectRoot, 'videos/intro.webm'),
          outputPath: tempPath,
          quality: 80,
        ),
      ).called(1);
      verify(
        () => defaultFs.writeAsBytes(target, any(that: isA<Uint8List>())),
      ).called(1);
      verify(() => defaultFs.deleteSync(tempPath)).called(1);
      verifyNever(
        () => defaultFs.writeAsBytes(
          p.join(sampleProjectRoot, 'videos/intro.webm'),
          any(),
        ),
      );
    });

    test('uses the Ogg media core for .ogg files', () {
      final mct = MockMediaCoreTranscoder();
      when(
        () => mct.transcodeOgg(
          inputPath: any(named: 'inputPath'),
          outputPath: any(named: 'outputPath'),
          quality: any(named: 'quality'),
        ),
      ).thenAnswer((invocation) {
        transcodedTo.add(invocation.namedArguments[#outputPath] as String);
        return (status: 0, hresult: 0);
      });

      final outputDir = p.join(defaultFs.projectRoot, 'out', 'compressed');
      final target = p.join(outputDir, 'audio', 'track.ogg');
      final tempPath = p.join(
        defaultFs.projectRoot,
        '.dart_tool',
        '.temp',
        'track.ogg',
      );
      smallerFile = tempPath;

      final client = getClient(outputPath: outputDir)..mct = mct;
      final saved = client.compressVideoOrAudio(sampleAsset('audio/track.ogg'));

      expect(saved, 60);
      expect(transcodedTo, [tempPath]);
      verify(
        () => mct.transcodeOgg(
          inputPath: p.join(sampleProjectRoot, 'audio/track.ogg'),
          outputPath: tempPath,
          quality: 80,
        ),
      ).called(1);
      verify(
        () => defaultFs.writeAsBytes(target, any(that: isA<Uint8List>())),
      ).called(1);
      verify(() => defaultFs.deleteSync(tempPath)).called(1);
      verifyNever(
        () => mct.transcode(
          inputPath: any(named: 'inputPath'),
          outputPath: any(named: 'outputPath'),
          quality: any(named: 'quality'),
        ),
      );
    });

    test('uses the macOS audio transcoder for MP3, AAC and WAV', () {
      when(() => defaultFs.isMacOS).thenReturn(true);
      when(() => defaultFs.isLinux).thenReturn(false);

      final avt = MockAvTranscoder();
      when(
        () => avt.transcodeAudio(
          inputPath: any(named: 'inputPath'),
          outputPath: any(named: 'outputPath'),
          quality: any(named: 'quality'),
        ),
      ).thenAnswer((_) => (status: 0, hresult: 0));

      final outputDir = p.join(defaultFs.projectRoot, 'out', 'compressed');
      final client = getClient(outputPath: outputDir)..avt = avt;

      for (final name in ['track.mp3', 'track.aac', 'track.wav']) {
        final target = p.join(outputDir, 'audio', name);
        final tempPath = p.join(
          defaultFs.projectRoot,
          '.dart_tool',
          '.temp',
          name,
        );
        smallerFile = tempPath;

        final saved = client.compressVideoOrAudio(sampleAsset('audio/$name'));

        expect(saved, 60);
        verify(
          () => avt.transcodeAudio(
            inputPath: p.join(sampleProjectRoot, 'audio/$name'),
            outputPath: tempPath,
            quality: 80,
          ),
        ).called(1);
        verify(
          () => defaultFs.writeAsBytes(target, any(that: isA<Uint8List>())),
        ).called(1);
        verify(() => defaultFs.deleteSync(tempPath)).called(1);
      }

      verifyNever(
        () => avt.transcode(
          inputPath: any(named: 'inputPath'),
          outputPath: any(named: 'outputPath'),
          quality: any(named: 'quality'),
        ),
      );
    });

    test(
      'uses the Windows Media Foundation transcoder for MP3, AAC and WAV',
      () {
        when(() => defaultFs.isWindows).thenReturn(true);
        when(() => defaultFs.isMacOS).thenReturn(false);
        when(() => defaultFs.isLinux).thenReturn(false);

        final mft = MockMfTranscoder();
        final mct = MockMediaCoreTranscoder();
        when(
          () => mft.transcode(
            inputPath: any(named: 'inputPath'),
            outputPath: any(named: 'outputPath'),
            quality: any(named: 'quality'),
          ),
        ).thenAnswer((_) => (status: 0, hresult: 0));

        final outputDir = p.join(defaultFs.projectRoot, 'out', 'compressed');
        final client =
            getClient(outputPath: outputDir)
              ..mft = mft
              ..mct = mct;

        for (final name in ['track.mp3', 'track.aac', 'track.wav']) {
          final target = p.join(outputDir, 'audio', name);
          final tempPath = p.join(
            defaultFs.projectRoot,
            '.dart_tool',
            '.temp',
            name,
          );
          smallerFile = tempPath;

          final saved = client.compressVideoOrAudio(sampleAsset('audio/$name'));

          expect(saved, 60);
          verify(
            () => mft.transcode(
              inputPath: p.join(sampleProjectRoot, 'audio/$name'),
              outputPath: tempPath,
              quality: 80,
            ),
          ).called(1);
          verify(
            () => defaultFs.writeAsBytes(target, any(that: isA<Uint8List>())),
          ).called(1);
          verify(() => defaultFs.deleteSync(tempPath)).called(1);
        }

        verifyNever(
          () => mct.transcodeOgg(
            inputPath: any(named: 'inputPath'),
            outputPath: any(named: 'outputPath'),
            quality: any(named: 'quality'),
          ),
        );
      },
    );

    test('transcodes video/audio with the correct quality', () {
      final client = getClient(fs: defaultFs, quality: 49);
      client.compressVideoOrAudio(sampleAsset('assets/logo.png'));

      expect(client.fft, isNotNull);
      verify(
        () => client.fft!.transcode(
          fs: defaultFs,
          inputPath: 'assets/logo.png',
          outputPath: '${defaultFs.projectRoot}/.dart_tool/.temp/logo.png',
          quality: 49,
        ),
      ).called(1);
    });

    test('fft uses the ffmpegPath if passed', () async {
      // don't use getClient() here
      final client =
          await CompressionClient(
            fs: defaultFs,
            ffmpegPath: AssetPath(
              projectRoot: defaultFs.projectRoot,
              relative: '/usr/bin/ffmpeg',
              skipRelativeCheck: true,
            ),
          ).init();
      client.compressVideoOrAudio(sampleAsset('assets/logo.png'));

      expect(client.fft, isNotNull);
      expect(client.fft!.ffmpegPath, '/usr/bin/ffmpeg');
      verify(() => defaultFs.runProcess('/usr/bin/ffmpeg', any())).called(1);
    });

    test('output path is created if not exists', () async {
      final fs = MockFileSystemClient();
      final client = getClient(outputPath: 'out/compressed', fs: fs);
      when(
        () => fs.fileExists(
          p.join(sampleProjectRoot, 'out/compressed/assets/logo.png'),
        ),
      ).thenAnswer((_) => false);
      when(() => fs.readAsBytes(any())).thenReturn(imageBytes);
      when(() => fs.lengthSync(any())).thenAnswer((invocation) {
        final path = invocation.positionalArguments.first as String;
        return path == smallerFile ? 40 : 100;
      });

      client.compressImage(sampleAsset('assets/logo.png'));
      verify(
        () => fs.createFile(
          p.join(sampleProjectRoot, 'out/compressed/assets/logo.png'),
        ),
      ).called(1);

      final musicFile = p.join(
        sampleProjectRoot,
        'out/compressed/assets/music.mp3',
      );
      smallerFile = p.join(
        sampleProjectRoot,
        '.dart_tool',
        '.temp',
        'music.mp3',
      );
      when(() => fs.fileExists(musicFile)).thenAnswer((_) => false);

      client.compressVideoOrAudio(sampleAsset('assets/music.mp3'));
      verify(() => fs.createFile(musicFile)).called(1);
      verify(
        () => fs.writeAsBytes(musicFile, any(that: isA<Uint8List>())),
      ).called(1);
    });
  });
}
