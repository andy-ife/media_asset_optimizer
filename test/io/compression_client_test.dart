import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:media_asset_optimizer/src/io/file/compression_client.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../mocks/mock_io.dart';

void main() {
  group('CompressionClient', () {
    late MockFileSystemClient defaultFs;
    late MockFfmpegTranscoder transcoder;
    late Uint8List imageBytes;
    late String smallerFile;
    final transcodedTo = <String>[];

    setUpAll(() {
      registerFallbackValue(Uint8List(0));
    });

    setUp(() {
      defaultFs = MockFileSystemClient();
      transcoder = MockFfmpegTranscoder();
      transcodedTo.clear();
      smallerFile = '';
      imageBytes = File(
        p.join(Directory.current.path, 'example/web/icons/Icon-192.png'),
      ).readAsBytesSync();

      when(() => defaultFs.readAsBytes(any())).thenReturn(imageBytes);
      when(() => defaultFs.lengthSync(any())).thenAnswer((invocation) {
        final path = invocation.positionalArguments.first as String;
        return path == smallerFile ? 40 : 100;
      });
      when(
        () => transcoder.transcode(
          fs: defaultFs,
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
      bool? disableJpegSpoofing,
    }) {
      final client = CompressionClient(
        fs: fs ?? defaultFs,
        outputPath: outputPath,
        quality: quality,
        ffmpegPath: ffmpegPath,
        disableJpegSpoofing: disableJpegSpoofing,
      );
      client.fft = transcoder;
      return client;
    }

    test('overwrites the original image when no output path is set', () {
      getClient().compressImage('assets/logo.png');

      verify(
        () => defaultFs.writeAsBytes(
          'assets/logo.png',
          any(that: isA<Uint8List>()),
        ),
      ).called(1);
    });

    test('saves compressed image into output path', () {
      getClient(
        outputPath: p.normalize('out/compressed'),
      ).compressImage('assets/logo.png');

      verify(
        () => defaultFs.writeAsBytes(
          p.normalize('out/compressed/logo.png'),
          any(that: isA<Uint8List>()),
        ),
      ).called(1);
    });

    test('compressImage honors disableJpegSpoofing', () {
      final source = img.Image(width: 64, height: 64);
      for (var y = 0; y < source.height; y++) {
        for (var x = 0; x < source.width; x++) {
          source.setPixelRgb(x, y, x * 4, y * 4, (x + y) * 2);
        }
      }
      final inputBytes = img.encodePng(source, level: 0);
      when(() => defaultFs.readAsBytes(any())).thenReturn(inputBytes);

      final written = <Uint8List>[];
      when(() => defaultFs.writeAsBytes(any(), any())).thenAnswer((invocation) {
        written.add(invocation.positionalArguments[1] as Uint8List);
      });

      getClient(quality: 1).compressImage('assets/logo.png');
      getClient(
        quality: 1,
        disableJpegSpoofing: true,
      ).compressImage('assets/logo.png');

      expect(written, hasLength(2));
      expect(written[0].take(3).toList(), [0xFF, 0xD8, 0xFF]);
      expect(written[1].take(4).toList(), [0x89, 0x50, 0x4E, 0x47]);
    });

    test('transcodes into the output folder without touching the original', () {
      final outputDir = p.join('out', 'compressed');
      final target = p.join(outputDir, 'intro.mp4');
      smallerFile = target;

      final saved = getClient(
        outputPath: outputDir,
      ).compressVideoOrAudio('videos/intro.mp4');

      expect(saved, 60);
      expect(transcodedTo, [target]);
      verifyNever(() => defaultFs.writeAsBytes('videos/intro.mp4', any()));
      verifyNever(() => defaultFs.deleteSync(any()));
    });

    test('leaves the original alone when transcoding saves no space', () {
      final saved = getClient(
        outputPath: p.join('out', 'compressed'),
      ).compressVideoOrAudio('videos/intro.mp4');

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

      final outputDir = p.join('out', 'compressed');
      final target = p.join(outputDir, 'intro.webm');
      smallerFile = target;

      final client = getClient(outputPath: outputDir)..mct = mct;
      final saved = client.compressVideoOrAudio('videos/intro.webm');

      expect(saved, 60);
      expect(transcodedTo, [target]);
      verify(
        () => mct.transcode(
          inputPath: 'videos/intro.webm',
          outputPath: target,
          quality: 80,
        ),
      ).called(1);
      verifyNever(() => defaultFs.writeAsBytes('videos/intro.webm', any()));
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

      final outputDir = p.join('out', 'compressed');
      final target = p.join(outputDir, 'track.ogg');
      smallerFile = target;

      final client = getClient(outputPath: outputDir)..mct = mct;
      final saved = client.compressVideoOrAudio('audio/track.ogg');

      expect(saved, 60);
      expect(transcodedTo, [target]);
      verify(
        () => mct.transcodeOgg(
          inputPath: 'audio/track.ogg',
          outputPath: target,
          quality: 80,
        ),
      ).called(1);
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

      final outputDir = p.join('out', 'compressed');
      final client = getClient(outputPath: outputDir)..avt = avt;

      for (final name in ['track.mp3', 'track.aac', 'track.wav']) {
        final target = p.join(outputDir, name);
        smallerFile = target;

        final saved = client.compressVideoOrAudio('audio/$name');

        expect(saved, 60);
        verify(
          () => avt.transcodeAudio(
            inputPath: 'audio/$name',
            outputPath: target,
            quality: 80,
          ),
        ).called(1);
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

        final outputDir = p.join('out', 'compressed');
        final client = getClient(outputPath: outputDir)
          ..mft = mft
          ..mct = mct;

        for (final name in ['track.mp3', 'track.aac', 'track.wav']) {
          final target = p.join(outputDir, name);
          smallerFile = target;

          final saved = client.compressVideoOrAudio('audio/$name');

          expect(saved, 60);
          verify(
            () => mft.transcode(
              inputPath: 'audio/$name',
              outputPath: target,
              quality: 80,
            ),
          ).called(1);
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
      client.compressVideoOrAudio('assets/logo.png');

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
      final client = await CompressionClient(
        fs: defaultFs,
        ffmpegPath: '/usr/bin/ffmpeg',
      ).init();
      client.compressVideoOrAudio('assets/logo.png');

      expect(client.fft, isNotNull);
      expect(client.fft!.ffmpegPath, '/usr/bin/ffmpeg');
      verify(() => defaultFs.runProcess('/usr/bin/ffmpeg', any())).called(1);
    });
  });
}
