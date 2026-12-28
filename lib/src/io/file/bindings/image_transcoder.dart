import 'dart:typed_data';

import 'package:image/image.dart';
import 'package:media_asset_optimizer/src/exception/transcoder_exception.dart';

class ImageTranscoder {
  /// Takes an input [Uint8List], transcodes it, and returns the resulting bytes.
  ///
  /// [ext] is the input file extension
  /// [quality] is a value from 1 - 100
  Uint8List transcode({
    required String ext,
    required Uint8List inputBytes,
    required int quality,
  }) {
    return switch (ext) {
      '.jpeg' || '.jpg' => _transcodeJpeg(inputBytes, quality),
      '.png' => _transcodePng(inputBytes),
      '.gif' => _transcodeGif(inputBytes),
      '.webp' => _transcodeWebP(inputBytes, quality),
      '.tiff' || '.tif' => _transcodeTiff(inputBytes),
      '.bmp' => _transcodeBmp(inputBytes),
      '.ico' => _transcodeIco(inputBytes),
      _ => throw UnsupportedImageFormatException(null),
    };
  }

  Uint8List _transcodeJpeg(Uint8List bytes, int quality) {
    final image = _decodeImage(JpegDecoder(), bytes);
    return encodeJpg(image, quality: quality);
  }

  Uint8List _transcodePng(Uint8List bytes) {
    final image = _decodeImage(PngDecoder(), bytes);
    Uint8List? best;

    // try a few filters
    for (var filter in const [
      PngFilter.none,
      PngFilter.paeth,
      PngFilter.average,
    ]) {
      // png is lossless so we can use the max level (9) always
      final candidate = encodePng(image, level: 9, filter: filter);
      if (best == null || candidate.lengthInBytes < best.lengthInBytes) {
        best = candidate;
      }
    }

    return best!;
  }

  Uint8List _transcodeGif(Uint8List bytes) {
    final image = _decodeImage(GifDecoder(), bytes);
    Uint8List? best;

    // Try color-count + dither combinations
    for (final numColors in const [256, 128, 64, 32, 16]) {
      for (final dither in DitherKernel.values) {
        final candidate = GifEncoder(
          numColors: numColors,
          samplingFactor: 30,
          dither: dither,
        ).encode(image);
        if (best == null || candidate.lengthInBytes < best.lengthInBytes) {
          best = candidate;
        }
      }
    }

    return best!;
  }

  Uint8List _transcodeWebP(Uint8List bytes, int quality) {
    final image = _decodeImage(WebPDecoder(), bytes);
    return encodeWebP(image, quality: quality, lossless: false);
  }

  Uint8List _transcodeTiff(Uint8List bytes) {
    final image = _decodeImage(TiffDecoder(), bytes);
    return encodeTiff(image);
  }

  Uint8List _transcodeBmp(Uint8List bytes) {
    final image = _decodeImage(BmpDecoder(), bytes);
    // use jpg encoding for bmp
    return encodeJpg(image);
  }

  Uint8List _transcodeIco(Uint8List bytes) {
    final image = _decodeImage(IcoDecoder(), bytes);
    return encodeIco(image);
  }

  Image _decodeImage(Decoder decoder, Uint8List bytes) {
    var image = decoder.decode(bytes);
    if (image == null) {
      // try jpg decoding
      image = JpegDecoder().decode(bytes);
      if (image == null) {
        // try png decoding
        image = PngDecoder().decode(bytes);
        if (image == null) {
          throw InvalidImageFormatException(null);
        }
      }
    }
    return image;
  }
}
