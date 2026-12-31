import 'dart:collection';

import 'package:media_asset_optimizer/src/app/asset_changelog_manager.dart';
import 'package:media_asset_optimizer/src/app/asset_compressor.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:media_asset_optimizer/src/models/asset_path.dart';
import 'package:media_asset_optimizer/src/models/changed_asset.dart';
import 'package:mocktail/mocktail.dart';
import 'package:test/test.dart';

import '../mocks/mock_io.dart';
import '../mocks/sample_data.dart';

/// The result returned by [Console.printLoading] while compressing assets
typedef CompressionWorkResult =
    ({double freedSpace, List<ChangedAsset> changedAssets});

void main() {
  group('Asset compressor', () {
    final mockFs = MockFileSystemClient();
    final mockConsole = MockConsole();
    final mockClient = MockCompressionClient();

    setUp(() {
      registerFallbackValue(ChangedAsset.empty());
    });

    test('analysis result is empty when assets are empty', () {
      final compressor = AssetCompressor(
        allAssets: {},
        assetsToCompress: [],
        skippedAssets: [],
        fs: mockFs,
        console: mockConsole,
        client: mockClient,
        updateChangelogSingleFile: (_, _) {},
      );
      final result = compressor.analyze();

      expect(result.assetsForCompression.length, 0);
    });

    test('analysis builds the asset tree', () {
      final assets = samplePubspecAssets; // has 3 asset folders under root

      final console = MockConsole();
      when(
        () => console.buildTree(assets.toList()),
      ).thenAnswer((_) => Console().buildTree(assets.toList()));

      final compressor = AssetCompressor(
        allAssets: assets,
        assetsToCompress: assets.toList(),
        skippedAssets: [],
        fs: mockFs,
        console: console,
        client: mockClient,
        updateChangelogSingleFile: (_, _) {},
      );
      final result = compressor.analyze();

      expect(result.assetsForCompressionTree, isA<SplayTreeMap>());
      expect(result.assetsForCompressionTree.length, 3); // 3 dirs
      expect(result.assetsForCompressionTree.keys.first, 'android');
    });

    test('analysis gets initial size of files', () {
      final assets = samplePubspecAssets;

      final fs = MockFileSystemClient();
      when(() => fs.lengthSync(any())).thenAnswer((_) => 10);

      final compressor = AssetCompressor(
        allAssets: assets,
        assetsToCompress: assets.toList(),
        skippedAssets: [],
        fs: fs,
        console: mockConsole,
        client: mockClient,
        updateChangelogSingleFile: (_, _) {},
      );

      final result = compressor.analyze();

      expect(result.spaceOfMediaAssetsBeforeCompress, 10 * assets.length);
    });

    group('analyzeFile', () {
      final assetPath = sampleAsset('assets/logo.png');

      test('analyzes one file without compressing it', () {
        final client = MockCompressionClient();
        final compressor = AssetCompressor(
          allAssets: {},
          assetsToCompress: [],
          skippedAssets: [],
          fs: MockFileSystemClient(),
          console: mockConsole,
          client: mockClient,
          updateChangelogSingleFile: (_, _) {},
        );

        final result = compressor.analyzeFile(assetPath);

        expect(result, isNotNull);
        expect(result!.assetsForCompression, [assetPath]);
        expect(result.spaceOfMediaAssetsBeforeCompress, 20);
        expect(result.hasCompressed, isFalse);
        verifyNever(() => client.compressMedia(any()));
        verifyNever(() => client.compressImage(any()));
        verifyNever(() => client.compressVideoOrAudio(any()));
      });
    });

    group('compressFile', () {
      final assetPath = sampleAsset('assets/logo.png');

      test('compresses a media file and reports the freed space', () async {
        final fs = MockFileSystemClient();
        final console = MockConsole();
        final client = MockCompressionClient();
        when(() => fs.lengthSync(any())).thenReturn(100);
        when(() => client.compressMedia(any())).thenReturn(30);

        final compressor = AssetCompressor(
          allAssets: {},
          assetsToCompress: [],
          skippedAssets: [],
          fs: fs,
          console: console,
          client: client,
          updateChangelogSingleFile: (_, _) {},
        );

        final result = await compressor.compressFile(assetPath);

        expect(result, isNotNull);
        expect(result!.hasAnalyzed, isTrue);
        expect(result.hasCompressed, isTrue);
        expect(result.allMediaAssets, {assetPath});
        expect(result.assetsForCompression, [assetPath]);
        expect(result.spaceOfMediaAssetsBeforeCompress, 100);
        expect(result.potentiallySavedSpace.ceil(), 10);
        expect(result.spaceOfMediaAssetsAfterCompress, 70);
        expect(compressor.result, same(result));
        verify(() => client.compressMedia(assetPath)).called(1);
        verify(
          () => console.printSuccess(any(that: contains('You have freed up'))),
        ).called(1);
      });

      test('reports failure when compression frees no space', () async {
        final fs = MockFileSystemClient();
        final console = MockConsole();
        final client = MockCompressionClient();
        when(() => fs.lengthSync(any())).thenReturn(100);
        when(() => client.compressMedia(any())).thenReturn(0);

        final compressor = AssetCompressor(
          allAssets: {},
          assetsToCompress: [],
          skippedAssets: [],
          fs: fs,
          console: console,
          client: client,
          updateChangelogSingleFile: (_, _) {},
        );

        final result = await compressor.compressFile(assetPath);

        expect(result!.hasCompressed, isFalse);
        expect(result.spaceOfMediaAssetsAfterCompress, 100);
        verify(
          () => console.printError(
            any(that: contains('Unable to compress this asset')),
          ),
        ).called(1);
      });
    });

    group('compressMultiple', () {
      final assets = {
        sampleAsset('assets/logo.png'),
        sampleAsset('assets/theme.mp3'),
        sampleAsset('videos/intro.mp4'),
      };

      setUp(() {
        registerFallbackValue(
          () => (freedSpace: 0.0, changedAssets: <ChangedAsset>[]),
        );
      });

      test('does nothing when analysis found no assets', () async {
        final console = MockConsole();
        final client = MockCompressionClient();
        final compressor = AssetCompressor(
          allAssets: {},
          assetsToCompress: [],
          skippedAssets: [],
          fs: MockFileSystemClient(),
          console: console,
          client: client,
          updateChangelogSingleFile: (_, _) {},
        );
        final analyzed = compressor.analyze();

        final result = await compressor.compressMultiple();

        expect(result, same(analyzed));
        expect(result!.hasCompressed, isFalse);
        expect(result.assetsForCompression, isEmpty);
        verify(
          () =>
              console.printSuccess(any(that: contains('Nothing to compress'))),
        ).called(1);
        verifyNever(() => client.compressMedia(any()));
      });

      test('compresses analyzed assets after confirmation', () async {
        final fs = MockFileSystemClient();
        final console = MockConsole();
        final client = MockCompressionClient();
        when(() => fs.lengthSync(any())).thenReturn(100);
        when(() => client.compressMedia(any())).thenReturn(10);
        when(() => console.read()).thenReturn('y');
        stubPrintLoading<CompressionWorkResult>(console);

        final compressor = AssetCompressor(
          allAssets: assets,
          assetsToCompress: assets.toList(),
          skippedAssets: [],
          fs: fs,
          console: console,
          client: client,
          updateChangelogSingleFile: (_, _) {},
        );
        final analyzed = compressor.analyze();

        final result = await compressor.compressMultiple();

        expect(result, same(analyzed));
        expect(analyzed.spaceOfMediaAssetsBeforeCompress, 100 * assets.length);
        expect(analyzed.hasCompressed, isTrue);
        expect(analyzed.spaceOfMediaAssetsAfterCompress, 90 * assets.length);
        for (final asset in assets) {
          verify(() => client.compressMedia(asset)).called(1);
        }
      });

      test('leaves assets untouched when the user declines', () async {
        final console = MockConsole();
        final client = MockCompressionClient();
        when(() => console.read()).thenReturn('n');

        final compressor = AssetCompressor(
          allAssets: assets,
          assetsToCompress: assets.toList(),
          skippedAssets: [],
          fs: MockFileSystemClient(),
          console: console,
          client: client,
          updateChangelogSingleFile: (_, _) {},
        );
        final analyzed = compressor.analyze();

        final result = await compressor.compressMultiple();

        expect(result, same(analyzed));
        expect(result!.hasCompressed, isFalse);
        expect(result.spaceOfMediaAssetsAfterCompress, isNull);
        verify(
          () =>
              console.printError(any(that: contains('Compression cancelled'))),
        ).called(1);
        verifyNever(() => client.compressMedia(any()));
      });

      test('skips assets selected to ignore', () async {
        final console = MockConsole();
        final client = MockCompressionClient();
        final orderedAssets = assets.toList();
        when(
          () => console.printMultiSelect(
            message: any(named: 'message'),
            options: any(named: 'options'),
          ),
        ).thenReturn([0, 2]);
        when(() => console.read()).thenReturn('y');
        stubPrintLoading<CompressionWorkResult>(console);

        final compressor = AssetCompressor(
          allAssets: assets,
          assetsToCompress: assets.toList(),
          skippedAssets: [],
          fs: MockFileSystemClient(),
          console: console,
          client: client,
          updateChangelogSingleFile: (_, _) {},
        );
        compressor.analyze();

        final result = await compressor.compressMultiple(
          selectAssetsToIgnore: true,
        );

        expect(result!.assetsForCompression, [orderedAssets[1]]);
        expect(result.hasCompressed, isTrue);
        verify(() => client.compressMedia(orderedAssets[1])).called(1);
        verifyNever(() => client.compressMedia(orderedAssets[0]));
        verifyNever(() => client.compressMedia(orderedAssets[2]));
      });

      test(
        'does not compress when every asset is selected to ignore',
        () async {
          final console = MockConsole();
          final client = MockCompressionClient();
          when(
            () => console.printMultiSelect(
              message: any(named: 'message'),
              options: any(named: 'options'),
            ),
          ).thenReturn([0, 1, 2]);

          final compressor = AssetCompressor(
            allAssets: assets,
            assetsToCompress: assets.toList(),
            skippedAssets: [],
            fs: MockFileSystemClient(),
            console: console,
            client: client,
            updateChangelogSingleFile: (_, _) {},
          );
          compressor.analyze();

          final result = await compressor.compressMultiple(
            selectAssetsToIgnore: true,
          );

          expect(result!.assetsForCompression, isEmpty);
          expect(result.hasCompressed, isFalse);
          verify(
            () => console.printSuccess(
              any(that: contains('Nothing to compress')),
            ),
          ).called(1);
          verifyNever(() => console.printInputPrompt(any()));
          verifyNever(() => client.compressMedia(any()));
        },
      );

      test('keeps compressing other assets when one fails', () async {
        final fs = MockFileSystemClient();
        final console = MockConsole();
        final client = MockCompressionClient();
        final orderedAssets = assets.toList();
        when(() => fs.lengthSync(any())).thenReturn(100);
        when(() => client.compressMedia(any())).thenReturn(10);
        when(
          () => client.compressMedia(
            any(
              that: isA<AssetPath>().having(
                (e) => e.relative,
                'relative',
                contains('theme.mp3'),
              ),
            ),
          ),
        ).thenThrow(Exception('transcoder failed'));
        when(() => console.read()).thenReturn('y');
        stubPrintLoading<CompressionWorkResult>(console);

        final compressor = AssetCompressor(
          allAssets: assets,
          assetsToCompress: assets.toList(),
          skippedAssets: [],
          fs: fs,
          console: console,
          client: client,
          updateChangelogSingleFile: (_, _) {},
        );
        compressor.analyze();

        final result = await compressor.compressMultiple();

        expect(result!.hasCompressed, isTrue);
        expect(result.spaceOfMediaAssetsAfterCompress, 280);
        verify(
          () => console.printError(any(that: contains('Error compressing'))),
        ).called(1);
        for (final asset in orderedAssets) {
          verify(() => client.compressMedia(asset)).called(1);
        }
      });

      test('does not touch skipped assets', () async {
        final fs = MockFileSystemClient();
        final console = MockConsole();
        final client = MockCompressionClient();
        final skippedAsset = sampleAsset('assets/theme.mp3');
        final assetsToCompress =
            assets.where((e) => e != skippedAsset).toList();
        when(() => fs.lengthSync(any())).thenReturn(100);
        when(() => client.compressMedia(any())).thenReturn(10);
        when(() => console.read()).thenReturn('y');
        stubPrintLoading<CompressionWorkResult>(console);

        final compressor = AssetCompressor(
          allAssets: assets,
          assetsToCompress: assetsToCompress,
          skippedAssets: [skippedAsset],
          fs: fs,
          console: console,
          client: client,
          updateChangelogSingleFile: (_, _) {},
        );
        final analyzed = compressor.analyze();

        final result = await compressor.compressMultiple();

        expect(analyzed.skippedAssets, [skippedAsset]);
        expect(analyzed.assetsForCompression, assetsToCompress);
        expect(
          result!.assetsCompressedSuccessfully.map((e) => e.relativePath),
          assetsToCompress.map((e) => e.relative),
        );
        verifyNever(() => client.compressMedia(skippedAsset));
        for (final asset in assetsToCompress) {
          verify(() => client.compressMedia(asset)).called(1);
        }
      });

      test('only compresses assetsToCompress', () async {
        final fs = MockFileSystemClient();
        final console = MockConsole();
        final client = MockCompressionClient();
        final ignoredAsset = sampleAsset('ignored/unused.mp4');
        final allAssets = {...assets, ignoredAsset};
        final assetsToCompress = assets.toList();
        when(() => fs.lengthSync(any())).thenReturn(100);
        when(() => client.compressMedia(any())).thenReturn(10);
        when(() => console.read()).thenReturn('y');
        stubPrintLoading<CompressionWorkResult>(console);

        final compressor = AssetCompressor(
          allAssets: allAssets,
          assetsToCompress: assetsToCompress,
          skippedAssets: [],
          fs: fs,
          console: console,
          client: client,
          updateChangelogSingleFile: (_, _) {},
        );
        final analyzed = compressor.analyze();

        final result = await compressor.compressMultiple();

        expect(analyzed.allMediaAssets, allAssets);
        expect(result!.assetsForCompression, assetsToCompress);
        expect(
          result.assetsCompressedSuccessfully.map((e) => e.relativePath),
          assetsToCompress.map((e) => e.relative),
        );
        verifyNever(() => client.compressMedia(ignoredAsset));
        for (final asset in assetsToCompress) {
          verify(() => client.compressMedia(asset)).called(1);
        }
      });

      test(
        'updates media_log.json incrementally after every successful compression',
        () async {
          final fs = MockFileSystemClient();
          final console = MockConsole();
          final client = MockCompressionClient();
          final outputDir = AssetPath(
            relative: 'out',
            projectRoot: sampleProjectRoot,
          );
          // stub first length check
          when(
            () => fs.lengthSync(any(that: isIn(assets.map((e) => e.absolute)))),
          ).thenReturn(100);
          // stub final output length check
          when(
            () => fs.lengthSync(any(that: startsWith(outputDir.absolute))),
          ).thenReturn(10);

          when(() => client.compressMedia(any())).thenReturn(10);
          when(() => client.outputPath).thenReturn(outputDir);
          when(() => console.read()).thenReturn('y');
          stubPrintLoading<CompressionWorkResult>(console);

          final mockChangelog = MockChangelogSingleFileUpdater();

          final compressor = AssetCompressor(
            allAssets: assets,
            assetsToCompress: assets.toList(),
            skippedAssets: [],
            fs: fs,
            console: console,
            client: client,
            updateChangelogSingleFile: mockChangelog.updateChangelogSingleFile,
          );

          compressor.analyze();
          await compressor.compressMultiple();

          verify(
            () => mockChangelog.updateChangelogSingleFile(
              any(
                that: isA<ChangedAsset>().having(
                  (u) => u.relativePath,
                  'relativePath',
                  assets.elementAt(0).relative,
                ),
              ),
              1,
            ),
          ).called(1);
          verify(
            () => mockChangelog.updateChangelogSingleFile(
              any(
                that: isA<ChangedAsset>().having(
                  (u) => u.relativePath,
                  'relativePath',
                  assets.elementAt(1).relative,
                ),
              ),
              2,
            ),
          ).called(1);
          verify(
            () => mockChangelog.updateChangelogSingleFile(
              any(
                that: isA<ChangedAsset>().having(
                  (u) => u.relativePath,
                  'relativePath',
                  assets.elementAt(2).relative,
                ),
              ),
              3,
            ),
          ).called(1);
          verifyNever(() => mockChangelog.updateChangelogSingleFile(any(), 4));
        },
      );
    });
  });
}

/// Used to mock the `updateChangelogSingleFile` callback
class MockChangelogSingleFileUpdater extends Mock
    implements AssetChangelogManager {
  MockChangelogSingleFileUpdater() {
    registerFallbackValue(ChangedAsset.empty());
    when(
      () => this.updateChangelogSingleFile(any(), any()),
    ).thenAnswer((_) => (_, _) {});
  }
}
