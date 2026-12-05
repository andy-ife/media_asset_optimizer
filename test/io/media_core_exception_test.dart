import 'package:media_asset_optimizer/src/exception/transcoder_exception.dart';
import 'package:test/test.dart';

void main() {
  group('getMediaCoreTranscoderException', () {
    test('maps every MediaCoreStatus code to a dedicated exception', () {
      final expected = <int, Matcher>{
        1: isA<MediaCoreInvalidArgumentException>(),
        2: isA<MediaCoreUtf8ConversionException>(),
        3: isA<MediaCoreUnsupportedContainerException>(),
        4: isA<MediaCoreUnsupportedCodecException>(),
        5: isA<MediaCoreDemuxException>(),
        6: isA<MediaCoreVideoException>(),
        7: isA<MediaCoreAudioException>(),
        8: isA<MediaCoreMuxerException>(),
        9: isA<MediaCorePipelineException>(),
        10: isA<MediaCoreOutOfMemoryException>(),
        11: isA<MediaCoreIoException>(),
      };

      expected.forEach((code, matcher) {
        final exception = getMediaCoreTranscoderException(code, 42);
        expect(exception, matcher, reason: 'status $code');
        expect(exception.osCode, 42, reason: 'status $code detail');
      });
    });

    test('falls back to UnexpectedException for unknown status codes', () {
      expect(
        getMediaCoreTranscoderException(99, 7),
        isA<UnexpectedTranscoderException>().having(
          (e) => e.osCode,
          'osCode',
          7,
        ),
      );
    });
  });
}
