import 'dart:typed_data';

import 'package:image/image.dart';
import 'package:media_asset_optimizer/src/exception/transcoder_exception.dart';

class ImageTranscoder {
  /// jpg, png, bmp, and ico all use jpg encoding but maintain the original file's extension
  /// gif uses gif encoding
  /// tiff uses tiff encoding
  /// webp uses webp encoding
  ///
  /// When [disableJpegSpoofing] is true, we use the correct encoder for bmp, png, and ico files instead of
  /// forcing the jpeg encoder. This results in much larger file sizes but maintains format
  /// accuracy and transparency (png)
  ///
  /// It is `false` by default
  Uint8List transcode({
    required String ext,
    required Uint8List inputBytes,
    required int quality,
    required bool disableJpegSpoofing,
  }) {
    return switch (ext) {
      '.jpeg' || '.jpg' => _transcodeJpeg(inputBytes, quality),
      '.png' => _transcodePng(inputBytes, quality, disableJpegSpoofing),
      '.gif' => _transcodeGif(inputBytes, quality),
      '.webp' => _transcodeWebP(inputBytes, quality),
      '.tiff' || '.tif' => _transcodeTiff(inputBytes, quality),
      '.bmp' => _transcodeBmp(inputBytes, quality, disableJpegSpoofing),
      '.ico' => _transcodeIco(inputBytes, quality, disableJpegSpoofing),
      _ => throw UnsupportedImageFormatException(null),
    };
  }

  Uint8List _transcodeJpeg(Uint8List bytes, int quality) {
    final image = _decodeImage(JpegDecoder(), bytes);
    return encodeJpg(image, quality: quality);
  }

  Uint8List _transcodePng(
    Uint8List bytes,
    int quality,
    bool disableJpegSpoofing,
  ) {
    final image = _decodeImage(PngDecoder(), bytes);
    return disableJpegSpoofing
        ? encodePng(image, level: (9 - ((9 * quality) / 100)).floor())
        : encodeJpg(image, quality: quality);
  }

  Uint8List _transcodeGif(Uint8List bytes, int quality) {
    final image = _decodeImage(GifDecoder(), bytes);
    // samplingFactor: 1 (best quality) - 10 (worst quality)
    final x = 10 - (quality / 10);
    return encodeGif(image, samplingFactor: x.floor());
  }

  Uint8List _transcodeWebP(Uint8List bytes, int quality) {
    final image = _decodeImage(WebPDecoder(), bytes);
    return encodeWebP(image, quality: quality, lossless: false);
  }

  Uint8List _transcodeTiff(Uint8List bytes, int quality) {
    final image = _decodeImage(TiffDecoder(), bytes);
    return encodeTiff(image);
  }

  Uint8List _transcodeBmp(
    Uint8List bytes,
    int quality,
    bool disableJpegSpoofing,
  ) {
    final image = _decodeImage(BmpDecoder(), bytes);
    return disableJpegSpoofing ? encodeBmp(image) : encodeJpg(image);
  }

  Uint8List _transcodeIco(
    Uint8List bytes,
    int quality,
    bool disableJpegSpoofing,
  ) {
    final image = _decodeImage(IcoDecoder(), bytes);
    return disableJpegSpoofing ? encodeIco(image) : encodeJpg(image);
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
