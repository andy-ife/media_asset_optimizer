import 'dart:io';

import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:media_asset_optimizer/src/models/session.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('Session', () {
    test('gets the correct project and package versions', () async {
      // In this package's test environment the current project is the package
      // itself, so both versions come from the same pubspec.yaml
      final pubspec =
          File(
            p.join(Directory.current.path, 'pubspec.yaml'),
          ).readAsStringSync();
      final expectedVersion =
          RegExp(
            r'^\s*version:\s*([^\s#]+)',
            multiLine: true,
          ).firstMatch(pubspec)?.group(1) ??
          'unknown';

      final session = Session(
        command: 'dart run media_asset_optimizer',
        args: const [],
        bundleSize: null,
        startedAt: DateTime.now(),
        endedAt: null,
        outputPaths: const [],
        totalFilesCompressed: 0,
        force: false,
        mode: CliMode.none,
      );

      expect(await session.init(), same(session));
      expect(session.projectVersion, expectedVersion);
      expect(session.mediaAssetOptimizerVersion, expectedVersion);
    });
  });
}
