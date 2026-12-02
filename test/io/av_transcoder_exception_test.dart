import 'package:media_asset_optimizer/src/exception/transcoder_exception.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

import '../mocks/mock_io.dart';

void main() {
  group('getTranscoderException (macOS audio)', () {
    late MockFileSystemClient fs;

    setUp(() {
      fs = MockFileSystemClient();
      when(() => fs.isWindows).thenReturn(false);
      when(() => fs.isMacOS).thenReturn(true);
    });

    test('maps the new audio status codes to dedicated exceptions', () {
      final expected = <int, Matcher>{
        10: isA<UnsupportedAudioFormatException>(),
        11: isA<AudioDecodingException>(),
        12: isA<AudioEncodingException>(),
        13: isA<AudioIoException>(),
      };

      expected.forEach((code, matcher) {
        final exception = getTranscoderException(code, 42, fs);
        expect(exception, matcher, reason: 'status $code');
        expect(exception.osCode, 42, reason: 'status $code detail');
      });
    });

    test('keeps the existing macOS video mappings', () {
      expect(getTranscoderException(1, 1, fs), isA<InvalidArgumentException>());
      expect(getTranscoderException(3, 1, fs), isA<AssetLoadingException>());
      expect(
        getTranscoderException(8, 1, fs),
        isA<UnsupportedAudioOnlyException>(),
      );
      expect(
        getTranscoderException(9, 1, fs),
        isA<UnsupportedContainerException>(),
      );
    });
  });
}
