import 'dart:convert';

import 'package:media_asset_optimizer/src/app/asset_changelog_manager.dart';
import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:media_asset_optimizer/src/models/asset_path.dart';
import 'package:media_asset_optimizer/src/models/changed_asset.dart';
import 'package:media_asset_optimizer/src/models/changed_size.dart';
import 'package:media_asset_optimizer/src/models/compression_result.dart';
import 'package:media_asset_optimizer/src/models/session.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../mocks/mock_io.dart';
import '../mocks/sample_data.dart';

AssetPath assetPath(String relative) =>
    AssetPath(projectRoot: sampleProjectRoot, relative: relative);

String absPath(String relative) => assetPath(relative).absolute;

void main() {
  group('Asset changelog manager', () {
    late MockFileSystemClient fs;
    late MockConsole console;
    late Session session;

    final logPath = p.join(sampleProjectRoot, logFile);
    final modifiedAt = DateTime.parse('2024-01-01T00:00:00.000');

    ChangedAsset makeAsset({
      String name = 'logo.png',
      String path = 'assets/logo.png',
      String? outputPath,
      String hashBefore = 'before-hash',
      String? hashAfter = 'after-hash',
      int sizeBefore = 100,
      int? sizeAfter = 80,
      DateTime? modified,
      int? quality = 80,
    }) {
      return ChangedAsset(
        name: name,
        relativePath: path,
        outputPath: outputPath,
        fileHashChanged: ChangedHash(before: hashBefore, after: hashAfter),
        fileSizeChanged: ChangedSize(before: sizeBefore, after: sizeAfter),
        modifiedAt: modified ?? modifiedAt,
        compressionQuality: quality,
      );
    }

    Session makeSession({
      List<String> outputPaths = const [],
      bool force = false,
      CliMode mode = CliMode.compressAll,
      int totalFilesCompressed = 0,
    }) {
      final s = Session(
        command: 'dart run media_asset_optimizer',
        args: const [],
        bundleSize: null,
        startedAt: DateTime.parse('2024-01-01T00:00:00.000'),
        endedAt: null,
        outputPaths: List<String>.from(outputPaths),
        totalFilesCompressed: totalFilesCompressed,
        force: force,
        mode: mode,
      );
      s.projectVersion = '1.0.0';
      s.mediaAssetOptimizerVersion = '1.0.0';
      return s;
    }

    String logJson({
      required List<ChangedAsset> files,
      required Session session,
    }) {
      return jsonEncode({
        'created_by': 'media_asset_optimizer',
        'description': 'test log',
        'session': session.toJson(),
        'files': files.map((e) => e.toJson()).toList(),
      });
    }

    CompressionResult makeResult({
      required List<ChangedAsset> compressed,
      bool hasCompressed = true,
      String? outputPath,
    }) {
      return CompressionResult(
        allMediaAssets: const {},
        assetsForCompression: const [],
        assetsCompressedSuccessfully: compressed,
        skippedAssets: null,
        assetsToIgnore: null,
        assetsForCompressionTree: const {},
        spaceOfMediaAssetsBeforeCompress: 0,
        potentiallySavedSpace: 0,
        spaceOfMediaAssetsAfterCompress: 0,
        quality: 80,
        outputPath: outputPath == null ? null : assetPath(outputPath),
        hasAnalyzed: true,
        hasCompressed: hasCompressed,
      );
    }

    void stubNoExistingLog() {
      when(() => fs.fileExists(logPath)).thenReturn(false);
    }

    void stubExistingLog({
      required List<ChangedAsset> files,
      Session? logSession,
    }) {
      final s = logSession ?? makeSession(outputPaths: const ['previous_out']);
      when(() => fs.fileExists(logPath)).thenReturn(true);
      when(
        () => fs.readAsString(logPath),
      ).thenReturn(logJson(files: files, session: s));
    }

    setUp(() {
      fs = MockFileSystemClient();
      console = MockConsole();
      session = makeSession();
      when(() => fs.writeAsString(any(), any())).thenAnswer((_) {});
    });

    test('skips assets in previous output directories', () {
      stubExistingLog(
        files: [makeAsset(path: 'assets/other.png', name: 'other.png')],
        logSession: makeSession(outputPaths: const ['compressed']),
      );
      final manager = AssetChangelogManager(
        fs: fs,
        console: console,
        session: session,
      );

      // New/untracked assets: one inside a previous output dir, one not.
      when(() => fs.hash(any())).thenReturn('new-hash');
      final result = manager.getUntrackedAssetsForCompression({
        assetPath('assets/fresh.png'),
        assetPath('compressed/assets/fresh.png'),
        assetPath('compressed/deep/nested.png'),
      });

      expect(result, {assetPath('assets/fresh.png')});
    });

    test('reads valid media_log.json content', () {
      final logged = makeAsset(
        name: 'logo.png',
        path: 'assets/logo.png',
        hashBefore: 'h1',
        hashAfter: 'h2',
        sizeBefore: 100,
        sizeAfter: 80,
        modified: modifiedAt,
      );
      stubExistingLog(
        files: [logged],
        logSession: makeSession(outputPaths: const ['out', 'out2']),
      );

      final manager = AssetChangelogManager(
        fs: fs,
        console: console,
        session: session,
      );

      // Session output paths are loaded from the log.
      expect(session.outputPaths, ['out', 'out2']);

      // Changelog assets were loaded: a matching asset is recognized as tracked.
      when(() => fs.lengthSync(absPath('assets/logo.png'))).thenReturn(100);
      when(
        () => fs.lastModified(absPath('assets/logo.png')),
      ).thenReturn(modifiedAt);
      final result = manager.getUntrackedAssetsForCompression({
        assetPath('assets/logo.png'),
      });

      expect(result, isEmpty);
    });

    test(
      'shows warning and defaults to --force if media_log.json contents are invalid json',
      () {
        when(() => fs.fileExists(logPath)).thenReturn(true);
        when(() => fs.readAsString(logPath)).thenReturn('{not valid json');

        final manager = AssetChangelogManager(
          fs: fs,
          console: console,
          session: session,
        );

        verify(
          () => console.printWarning(any(that: contains('--force'))),
        ).called(1);
        expect(manager.session.force, isTrue);
        expect(
          manager.getUntrackedAssetsForCompression({
            assetPath('assets/logo.png'),
          }),
          {assetPath('assets/logo.png')},
        );
      },
    );

    test('returns nothing if all media_log assets were unchanged', () {
      final logged = makeAsset(
        name: 'logo.png',
        path: 'assets/logo.png',
        sizeBefore: 100,
        sizeAfter: 80,
        modified: modifiedAt,
      );
      stubExistingLog(files: [logged]);

      final manager = AssetChangelogManager(
        fs: fs,
        console: console,
        session: session,
      );

      when(() => fs.lengthSync(absPath('assets/logo.png'))).thenReturn(100);
      when(
        () => fs.lastModified(absPath('assets/logo.png')),
      ).thenReturn(modifiedAt);

      final result = manager.getUntrackedAssetsForCompression({
        assetPath('assets/logo.png'),
      });

      expect(result, isEmpty);
    });

    test('returns project assets that are missing from media_log.json', () {
      final logged = makeAsset(
        name: 'logo.png',
        path: 'assets/logo.png',
        hashBefore: 'logged-before',
        hashAfter: 'logged-after',
        sizeBefore: 100,
        sizeAfter: 80,
        modified: modifiedAt,
      );
      stubExistingLog(files: [logged]);

      final manager = AssetChangelogManager(
        fs: fs,
        console: console,
        session: session,
      );

      // The tracked asset is unchanged, while the untracked one is new.
      when(() => fs.lengthSync(absPath('assets/logo.png'))).thenReturn(100);
      when(
        () => fs.lastModified(absPath('assets/logo.png')),
      ).thenReturn(modifiedAt);
      when(() => fs.hash(absPath('assets/new.png'))).thenReturn('new-hash');

      final result = manager.getUntrackedAssetsForCompression({
        assetPath('assets/logo.png'),
        assetPath('assets/new.png'),
      });

      expect(result, {assetPath('assets/new.png')});
    });

    test(
      'returns previously compressed assets whose output or input hash changed but other details are the same',
      () {
        final logged = makeAsset(
          name: 'logo.png',
          path: 'assets/logo.png',
          hashBefore: 'old-before',
          hashAfter: 'old-after',
          sizeBefore: 100,
          sizeAfter: 80,
          modified: modifiedAt,
        );
        stubExistingLog(files: [logged]);

        final manager = AssetChangelogManager(
          fs: fs,
          console: console,
          session: session,
        );

        // Size matches (same "other detail"), but mtime differs so the manager
        // falls through to the hash check; hash differs => asset is returned.
        when(() => fs.lengthSync(absPath('assets/logo.png'))).thenReturn(100);
        when(
          () => fs.lastModified(absPath('assets/logo.png')),
        ).thenReturn(DateTime.parse('2025-01-01T00:00:00.000'));
        when(
          () => fs.hash(absPath('assets/logo.png')),
        ).thenReturn('brand-new-hash');

        final result = manager.getUntrackedAssetsForCompression({
          assetPath('assets/logo.png'),
        });

        expect(result, {assetPath('assets/logo.png')});
      },
    );

    test(
      'skips assets whose name or path changed, but output or input hash is the same',
      () {
        // Logged under the original path, but the file now lives at a new path.
        final logged = makeAsset(
          name: 'logo.png',
          path: 'assets/old/logo.png',
          hashBefore: 'same-hash',
          hashAfter: 'compressed-hash',
        );
        stubExistingLog(files: [logged]);

        final manager = AssetChangelogManager(
          fs: fs,
          console: console,
          session: session,
        );

        // Path/name don't match the log entry, but the hash matches the
        // original (before) hash, so it should be treated as already handled.
        when(
          () => fs.hash(absPath('assets/new/logo.png')),
        ).thenReturn('same-hash');

        final result = manager.getUntrackedAssetsForCompression({
          assetPath('assets/new/logo.png'),
        });

        expect(result, isEmpty);
      },
    );

    test(
      'skips assets whose size or modified at changed, but output or input hash is the same',
      () {
        final logged = makeAsset(
          name: 'logo.png',
          path: 'assets/logo.png',
          hashBefore: 'original-hash',
          hashAfter: 'compressed-hash',
          sizeBefore: 100,
          sizeAfter: 80,
          modified: modifiedAt,
        );
        stubExistingLog(files: [logged]);

        final manager = AssetChangelogManager(
          fs: fs,
          console: console,
          session: session,
        );

        // Size/mtime changed, but the current hash still matches a known hash.
        when(() => fs.lengthSync(absPath('assets/logo.png'))).thenReturn(999);
        when(
          () => fs.lastModified(absPath('assets/logo.png')),
        ).thenReturn(DateTime.parse('2025-06-01T00:00:00.000'));
        when(
          () => fs.hash(absPath('assets/logo.png')),
        ).thenReturn('compressed-hash');

        final result = manager.getUntrackedAssetsForCompression({
          assetPath('assets/logo.png'),
        });

        expect(result, isEmpty);
      },
    );

    test(
      'updates changelog file with successfully compressed assets after a session',
      () {
        stubNoExistingLog();
        final manager = AssetChangelogManager(
          fs: fs,
          console: console,
          session: session,
        );

        final compressed = [
          makeAsset(
            name: 'logo.png',
            path: 'assets/logo.png',
            outputPath: 'assets/logo.png',
            hashBefore: 'hb',
            hashAfter: 'ha',
            sizeBefore: 100,
            sizeAfter: 60,
          ),
        ];

        manager.updateChangelog(
          makeResult(compressed: compressed, outputPath: null),
        );

        final captured =
            verify(
                  () => fs.writeAsString(logPath, captureAny()),
                ).captured.single
                as String;
        final decoded = jsonDecode(captured) as Map<String, dynamic>;
        final files = (decoded['files'] as List).cast<Map<String, dynamic>>();

        expect(files, hasLength(1));
        expect(files.single['path'], 'assets/logo.png');
        expect(files.single['file_hash']['before'], 'hb');
        expect(files.single['file_hash']['after'], 'ha');
        expect(files.single['file_size']['before'], 100);
        expect(files.single['file_size']['after'], 60);
      },
    );

    test('respects --force flag + compressAll mode and returns all assets', () {
      final existing = makeAsset(
        name: 'old.png',
        path: 'assets/old.png',
        hashBefore: 'old-b',
        hashAfter: 'old-a',
      );
      stubExistingLog(files: [existing], logSession: makeSession());

      final forceSession = makeSession(force: true, mode: CliMode.compressAll);
      final manager = AssetChangelogManager(
        fs: fs,
        console: console,
        session: forceSession,
      );

      final compressed = [
        makeAsset(
          name: 'a.png',
          path: 'assets/a.png',
          hashBefore: 'a-b',
          hashAfter: 'a-a',
        ),
        makeAsset(
          name: 'b.png',
          path: 'assets/b.png',
          hashBefore: 'b-b',
          hashAfter: 'b-a',
        ),
      ];

      manager.updateChangelog(makeResult(compressed: compressed));

      final captured =
          verify(() => fs.writeAsString(logPath, captureAny())).captured.single
              as String;
      final decoded = jsonDecode(captured) as Map<String, dynamic>;
      final files = (decoded['files'] as List).cast<Map<String, dynamic>>();

      // Force+compressAll replaces the changelog entirely with the new result.
      expect(files.map((e) => e['path']), ['assets/a.png', 'assets/b.png']);
    });

    test('appends new assets to the changelog file', () {
      final existing = makeAsset(
        name: 'old.png',
        path: 'assets/old.png',
        hashBefore: 'old-b',
        hashAfter: 'old-a',
      );
      stubExistingLog(files: [existing], logSession: makeSession());

      final manager = AssetChangelogManager(
        fs: fs,
        console: console,
        session: session,
      );

      final newAsset = makeAsset(
        name: 'new.png',
        path: 'assets/new.png',
        hashBefore: 'new-b',
        hashAfter: 'new-a',
      );

      manager.updateChangelog(makeResult(compressed: [newAsset]));

      final captured =
          verify(() => fs.writeAsString(logPath, captureAny())).captured.single
              as String;
      final decoded = jsonDecode(captured) as Map<String, dynamic>;
      final files = (decoded['files'] as List).cast<Map<String, dynamic>>();

      expect(files.map((e) => e['path']), ['assets/old.png', 'assets/new.png']);
    });

    test('updates existing assets in the changelog file if recompressed', () {
      final existing = makeAsset(
        name: 'logo.png',
        path: 'assets/logo.png',
        hashBefore: 'old-before',
        hashAfter: 'old-after',
        sizeBefore: 100,
        sizeAfter: 80,
      );
      stubExistingLog(files: [existing], logSession: makeSession());

      final manager = AssetChangelogManager(
        fs: fs,
        console: console,
        session: session,
      );

      final recompressed = makeAsset(
        name: 'logo.png',
        path: 'assets/logo.png',
        hashBefore: 'new-before',
        hashAfter: 'new-after',
        sizeBefore: 120,
        sizeAfter: 70,
      );

      final result = makeResult(compressed: [recompressed]);
      manager.updateChangelog(result);

      final captured =
          verify(() => fs.writeAsString(logPath, captureAny())).captured.single
              as String;
      final decoded = jsonDecode(captured) as Map<String, dynamic>;
      final files = (decoded['files'] as List).cast<Map<String, dynamic>>();

      expect(files, hasLength(1));
      expect(files.single['path'], 'assets/logo.png');
      expect(files.single['file_hash']['before'], 'new-before');
      expect(files.single['file_hash']['after'], 'new-after');
      expect(files.single['file_size']['before'], 120);
      expect(files.single['file_size']['after'], 70);
      expect(result.assetsCompressedSuccessfully, [recompressed]);
      expect(manager.session.totalFilesCompressed, 1);
    });

    test('updates session.outputPaths after a complete session', () {
      stubNoExistingLog();
      session = makeSession(outputPaths: const ['existing/out']);
      final manager = AssetChangelogManager(
        fs: fs,
        console: console,
        session: session,
      );

      manager.updateChangelog(
        makeResult(
          compressed: [makeAsset(path: 'assets/logo.png')],
          outputPath: 'new/out',
        ),
      );

      expect(manager.session.outputPaths, ['existing/out', 'new/out']);
      expect(manager.session.endedAt, isNotNull);
      expect(manager.session.totalFilesCompressed, 1);
    });
  });
}
