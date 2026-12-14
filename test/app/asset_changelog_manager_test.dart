import 'package:test/test.dart';

void main() {
  group('Asset changelog manager', () {
    test('skips assets in previous output directories', () {});
    test('reads valid media_log.json content', () {});

    test(
      'shows warning and defaults to --force if media_log.json contents are invalid json',
      () {},
    );

    test('returns nothing if all media_log assets were unchanged', () {});

    test('returns project assets that are missing from media_log.json', () {});

    test(
      'returns previously compressed assets whose output or input hash changed but other details are the same',
      () {},
    );

    test(
      'skips assets whose name or path changed, but output or input hash is the same',
      () {},
    );

    test(
      'skips assets whose size or modified at changed, but output or input hash is the same',
      () {},
    );

    test(
      'updates changelog file with successfully compressed assets after a session',
      () {},
    );

    test(
      'respects --force flag + compressAll mode and returns all assets',
      () {},
    );

    test('appends new assets to the changelog file', () {});

    test(
      'updates existing assets in the changelog file if recompressed',
      () {},
    );

    test('updates session.outputPaths after a complete session', () {});
  });
}
