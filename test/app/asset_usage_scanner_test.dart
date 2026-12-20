import 'package:media_asset_optimizer/src/app/asset_usage_scanner.dart';
import 'package:media_asset_optimizer/src/exception/file_exception.dart';
import 'package:media_asset_optimizer/src/models/asset_path.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';
import 'package:path/path.dart' as p;

import '../mocks/mock_io.dart';
import '../mocks/sample_data.dart';

void main() {
  group('Asset Usage Scanner', () {
    final mockConsole = MockConsole();

    test('reads valid pubspec assets', () {
      final fs = MockFileSystemClient();
      when(() => fs.readPubspec()).thenAnswer((_) => validPubspec);
      when(() => fs.isDirectory(any())).thenAnswer((_) => false);

      final scanner = AssetUsageScanner(fs: fs, console: mockConsole);
      final assets = scanner.getPubspecAssets();

      expect(assets, samplePubspecAssets);
    });

    test('throws on invalid pubspec file', () {
      final fs = MockFileSystemClient();
      when(() => fs.readPubspec()).thenAnswer((_) => invalidPubspec);
      when(() => fs.isDirectory(any())).thenAnswer((_) => false);

      final scanner = AssetUsageScanner(fs: fs, console: mockConsole);
      expect(
        () => scanner.getPubspecAssets(),
        throwsA(isA<InvalidPubspecFileException>()),
      );
    });

    test('finds Flutter, Android, iOS, and pubspec assets', () async {
      final fs = MockFileSystemClient();
      when(() => fs.isDirectory(any())).thenAnswer((_) => false);
      when(() => fs.directoryExists(any())).thenAnswer((_) => true);
      when(() => fs.isFile(any())).thenAnswer((_) => true);

      stubPrintLoading<Set<AssetPath>>(mockConsole);

      final flutterAssets = sampleFlutterAssets;
      when(
        () =>
            fs.getFilesRecursivelyRelative(p.join(sampleProjectRoot, 'assets')),
      ).thenAnswer((_) => _relativePaths(flutterAssets));

      final androidAssets = sampleAndroidAssets;
      when(
        () => fs.getFilesRecursivelyRelative(
          p.join(sampleProjectRoot, 'android/app/src/main/res'),
        ),
      ).thenAnswer((_) => _relativePaths(androidAssets));

      final iosAssets = sampleIosAssets;
      when(
        () => fs.getFilesRecursivelyRelative(
          p.join(sampleProjectRoot, 'ios/Runner/Assets/Assets.xcassets'),
        ),
      ).thenAnswer((_) => _relativePaths(iosAssets));

      when(() => fs.readPubspec()).thenAnswer((_) => validPubspec);

      final scanner = AssetUsageScanner(fs: fs, console: mockConsole);

      final allAssets = await scanner.getAllAssets();

      expect(allAssets, {
        ...flutterAssets,
        ...androidAssets,
        ...iosAssets,
        ...samplePubspecAssets,
      });
    });

    test('returns empty set when a common assets dir does not exist', () async {
      final fs = MockFileSystemClient();
      when(() => fs.isDirectory(any())).thenAnswer((_) => false);
      when(
        () => fs.directoryExists(p.join(sampleProjectRoot, 'assets')),
      ).thenAnswer((_) => false);

      final scanner = AssetUsageScanner(fs: fs, console: mockConsole);

      final assets = scanner.getFlutterAssets();

      expect(assets, isEmpty);
    });

    test('skips ignored dirs', () async {
      final fs = MockFileSystemClient();
      when(() => fs.isDirectory(any())).thenAnswer((_) => false);
      when(() => fs.directoryExists(any())).thenAnswer((_) => true);
      when(() => fs.isFile(any())).thenAnswer((_) => true);

      stubPrintLoading<Set<AssetPath>>(mockConsole);

      // add ignoredDirs to all
      final flutterAssets = {
        ...sampleFlutterAssets,
        ...sampleIgnoredDirs.map(
          (dir) => AssetPath(projectRoot: sampleProjectRoot, relative: dir),
        ),
      };
      when(
        () =>
            fs.getFilesRecursivelyRelative(p.join(sampleProjectRoot, 'assets')),
      ).thenAnswer((_) => _relativePaths(flutterAssets));

      final androidAssets = {
        ...sampleAndroidAssets,
        ...sampleIgnoredDirs.map(
          (dir) => AssetPath(projectRoot: sampleProjectRoot, relative: dir),
        ),
      };
      when(
        () => fs.getFilesRecursivelyRelative(
          p.join(sampleProjectRoot, 'android/app/src/main/res'),
        ),
      ).thenAnswer((_) => _relativePaths(androidAssets));

      final iosAssets = {
        ...sampleIosAssets,
        ...sampleIgnoredDirs.map(
          (dir) => AssetPath(projectRoot: sampleProjectRoot, relative: dir),
        ),
      };
      when(
        () => fs.getFilesRecursivelyRelative(
          p.join(sampleProjectRoot, 'ios/Runner/Assets/Assets.xcassets'),
        ),
      ).thenAnswer((_) => _relativePaths(iosAssets));

      when(() => fs.readPubspec()).thenAnswer((_) => validPubspec);

      final scanner = AssetUsageScanner(fs: fs, console: mockConsole);

      final allAssets = await scanner.getAllAssets();

      expect(allAssets, isNot(contains(allOf(sampleIgnoredDirs))));
    });
  });
}

Set<String> _relativePaths(Set<AssetPath> assets) =>
    assets.map((asset) => asset.relative).toSet();
