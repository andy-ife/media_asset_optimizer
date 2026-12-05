import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:media_asset_optimizer/src/exception/transcoder_exception.dart';
import 'package:media_asset_optimizer/src/io/file/bindings/image_transcoder.dart';
import 'package:test/test.dart';

void main() {
  group('ImgTranscoder', () {
    final transcoder = ImageTranscoder();
    final image = img.Image(width: 8, height: 8)
      ..clear(img.ColorRgb8(0, 128, 255));

    Uint8List transcode(
      String ext,
      Uint8List input, {
      bool disableJpegSpoofing = false,
    }) => transcoder.transcode(
      ext: ext,
      inputBytes: input,
      quality: 80,
      disableJpegSpoofing: disableJpegSpoofing,
    );

    test('spoofs png, bmp, and ico as jpeg unless disabled', () {
      final inputs = {
        '.png': img.encodePng(image),
        '.bmp': img.encodeBmp(image),
        '.ico': img.encodeIco(image),
      };
      final realSignatures = {
        '.png': [0x89, 0x50, 0x4E, 0x47],
        '.bmp': [0x42, 0x4D],
        '.ico': [0x00, 0x00, 0x01, 0x00],
      };

      for (final entry in inputs.entries) {
        final spoofed = transcode(entry.key, entry.value);
        expect(
          spoofed.take(3).toList(),
          [0xFF, 0xD8, 0xFF],
          reason: '${entry.key} should be encoded as jpeg by default',
        );

        final real = transcode(
          entry.key,
          entry.value,
          disableJpegSpoofing: true,
        );
        final signature = realSignatures[entry.key]!;
        expect(
          real.take(signature.length).toList(),
          signature,
          reason: '${entry.key} should keep its format when spoofing is off',
        );
      }
    });

    test('keeps other image formats and rejects unsupported extensions', () {
      final formats = {
        '.jpg': (img.encodeJpg(image), [0xFF, 0xD8, 0xFF]),
        '.gif': (img.encodeGif(image), [0x47, 0x49, 0x46]),
        '.webp': (img.encodeWebP(image), [0x52, 0x49, 0x46, 0x46]),
        '.tiff': (img.encodeTiff(image), [0x4D, 0x4D, 0x00, 0x2A]),
      };

      for (final entry in formats.entries) {
        final input = entry.value.$1;
        final signature = entry.value.$2;
        final output = transcode(entry.key, input, disableJpegSpoofing: true);
        expect(
          output.take(signature.length).toList(),
          signature,
          reason: '${entry.key} should keep its format',
        );
      }

      expect(
        () => transcode('.txt', img.encodePng(image)),
        throwsA(isA<UnsupportedImageFormatException>()),
      );
    });
  });
}
