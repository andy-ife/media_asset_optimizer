import 'dart:typed_data';

import 'package:image/image.dart';
import 'package:media_asset_optimizer/src/exception/transcoder_exception.dart';

class ImgTranscoder {
  Uint8List transcode({
    required String ext,
    required Uint8List inputBytes,
    required int quality,
  }) {
    return switch (ext) {
      '.jpeg' || '.jpg' => _transcodeJpeg(inputBytes, quality),
      '.png' => _transcodePng(inputBytes, quality),
      '.gif' => _transcodeGif(inputBytes, quality),
      '.webp' => _transcodeWebP(inputBytes, quality),
      '.tiff' || '.tif' => _transcodeTiff(inputBytes, quality),
      '.bmp' => _transcodeBmp(inputBytes, quality),
      '.ico' => _transcodeIco(inputBytes, quality),
      _ => throw UnsupportedImageFormatException(null),
    };
  }

  Uint8List _transcodeJpeg(Uint8List bytes, int quality) {
    final image = _decodeImage(JpegDecoder(), bytes);
    return encodeJpg(image, quality: quality);
  }

  Uint8List _transcodePng(Uint8List bytes, int quality) {
    final image = _decodeImage(PngDecoder(), bytes);
    // level: 0 (best quality) - 9 (worst quality)
    final x = 9 - ((9 * quality) / 100);
    return encodePng(image, level: x.floor());
  }

  Uint8List _transcodeGif(Uint8List bytes, int quality) {
    final image = _decodeImage(GifDecoder(), bytes);
    // samplingFactor: 1 (best quality) - 10 (worst quality)
    final x = 10 - (quality / 10);
    return encodeGif(image, samplingFactor: x.floor());
  }

  Uint8List _transcodeWebP(Uint8List bytes, int quality) {
    final image = _decodeImage(WebPDecoder(), bytes);
    // quality: 1 - 100
    return encodeWebP(image, quality: quality, lossless: false);
  }

  Uint8List _transcodeTiff(Uint8List bytes, int quality) {
    final image = _decodeImage(TiffDecoder(), bytes);
    return encodeTiff(image);
  }

  Uint8List _transcodeBmp(Uint8List bytes, int quality) {
    final image = _decodeImage(BmpDecoder(), bytes);
    return encodeBmp(image);
  }

  Uint8List _transcodeIco(Uint8List bytes, int quality) {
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
