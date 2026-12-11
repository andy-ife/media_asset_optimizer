import 'package:media_asset_optimizer/src/app/asset_changelog_manager.dart';
import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:media_asset_optimizer/src/io/file/compression_client.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/models/compression_result.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:media_asset_optimizer/src/utils/extension.dart';
import 'package:media_asset_optimizer/src/utils/asset_utils.dart';
import 'package:path/path.dart' as p;

class AssetCompressor {
  AssetCompressor({
    required this.allAssets,
    required this.fs,
    required this.client,
    required this.changelogManager,
    bool? force,
    Console? console,
  }) : force = force ?? false,
       console = console ?? Console(),
       assert(
         console != null && console.initialized,
         'Console() must be initialized asynchronously using Console.init()',
       ),
       assert(
         client.initialized,
         'CompressionClient() must be initialized asynchronously using CompressionClient.init()',
       );

  final Set<String> allAssets;
  final FileSystemClient fs;
  final CompressionClient client;
  final AssetChangelogManager changelogManager;
  final Console console;
  final bool force;

  CompressionResult? _result;
  CompressionResult? get result => _result;

  CompressionResult analyze(CliMode mode) {
    final List<String> assetsForCompression = [];
    double spaceofMediaAssetsBeforeCompress = 0;

    final mediaAssets = allAssets.where(AssetUtils.isMedia).toSet();
    final assetsToCompress =
        force
            ? mediaAssets
            : changelogManager.getUntrackedAssetsForCompression(mediaAssets);
    final skippedAssets = mediaAssets.difference(assetsToCompress).toList();

    if (skippedAssets.isNotEmpty) {
      console.printInfo(
        'Skipping ${skippedAssets.length} previously compressed assets (Check media_log.json for details). You can override this behaviour and force the tool to compress all assets using --force',
      );
    }

    for (final assetPath in assetsToCompress) {
      final path = p.join(fs.projectRoot, assetPath);
      bool isNonEmpty = false;
      try {
        if (fs.fileExists(path)) {
          final size = fs.lengthSync(path);
          isNonEmpty = size > 0;
          spaceofMediaAssetsBeforeCompress += size;
          changelogManager.updateFileSizesBefore(MapEntry(assetPath, size));
        }
      } catch (e) {
        console.printWarning('Could not check size of "$assetPath": $e');
      }

      if (isNonEmpty) {
        assetsForCompression.add(assetPath);
      }
    }

    final compressTree = console.buildTree(assetsForCompression.toList());
    final quality = client.quality ?? defaultQuality;

    _result = CompressionResult(
      allMediaAssets: mediaAssets,
      assetsForCompression: assetsForCompression,
      skippedAssets: skippedAssets,
      assetsToIgnore: null,
      assetsForCompressionTree: compressTree,
      spaceOfMediaAssetsBeforeCompress: spaceofMediaAssetsBeforeCompress,
      spaceOfMediaAssetsAfterCompress: null,
      quality: client.quality ?? defaultQuality,
      outputPath: client.outputPath,
      potentiallySavedSpace:
          (spaceofMediaAssetsBeforeCompress * (1 - quality / 100)) / 2,
      hasAnalyzed: true,
      hasCompressed: false,
      force: force,
      cliMode: mode,
    );
    return _result!;
  }

  /// Compress one asset instead of the whole project.
  ///
  /// [assetPath] may be absolute or relative to the project root.
  Future<CompressionResult?> compressFile(String assetPath) async {
    final relativePath = _normalizeAssetPath(assetPath);
    final absolutePath = p.join(fs.projectRoot, relativePath);

    if (!fs.fileExists(absolutePath)) {
      console.printError('File not found: "$assetPath"');
      return null;
    }

    if (!AssetUtils.isMedia(relativePath)) {
      console.printError('Unsupported media file: "$assetPath"');
      return null;
    }

    final size = fs.lengthSync(absolutePath);
    if (size <= 0) {
      console.printWarning('File is empty, skipping compression: "$assetPath"');
      return null;
    }
    changelogManager.updateFileSizesBefore(MapEntry(relativePath, size));

    final quality = client.quality ?? defaultQuality;

    final result = CompressionResult(
      allMediaAssets: {relativePath},
      assetsForCompression: [relativePath],
      assetsToIgnore: null,
      skippedAssets: null,
      assetsForCompressionTree: console.buildTree([relativePath]),
      spaceOfMediaAssetsBeforeCompress: size.toDouble(),
      potentiallySavedSpace: (size.toDouble() * (1 - quality / 100)) / 2,
      spaceOfMediaAssetsAfterCompress: null,
      quality: client.quality ?? defaultQuality,
      outputPath: client.outputPath,
      hasAnalyzed: true,
      hasCompressed: false,
      force: force,
      cliMode: CliMode.compressFile,
    );
    _result = result;

    console.printInfo('\nCompressing single asset: $relativePath');
    final freedSpace = _compress([relativePath]);

    _result =
        result
          ..spaceOfMediaAssetsAfterCompress =
              (size - freedSpace).clamp(0, double.infinity).toDouble()
          ..hasCompressed = freedSpace > 0;

    if (freedSpace > 0) {
      console.printSuccess(
        '\n✨ You have freed up ${freedSpace.toStorageString()} of space.',
      );
    } else {
      console.printError('Unable to compress this asset');
    }

    return _result;
  }

  String _normalizeAssetPath(String assetPath) {
    final absolutePath =
        p.isAbsolute(assetPath) ? assetPath : p.join(fs.projectRoot, assetPath);
    return p.relative(absolutePath, from: fs.projectRoot);
  }

  Future<CompressionResult?> compressMultiple({
    bool selectAssetsToIgnore = false,
  }) async {
    if (_result == null || _result?.hasAnalyzed == false) {
      console.printError('Run analysis before compression');
      return null;
    }

    var curResult = _result!;

    if (curResult.skippedAssets != null &&
        curResult.skippedAssets!.isNotEmpty) {
      console.printInfo(
        'Skipping ${curResult.skippedAssets!.length} previously compressed assets (Check media_log.json for details). You can override this behaviour and force the tool to compress all assets using --force',
      );
    }

    if (selectAssetsToIgnore) {
      List<String> totalAssets = [];
      console.printInfo(
        '\nSelect assets to skip (Remove from compression list)',
      );
      final indexes = console.printMultiSelect(
        message: 'space: Select  |  enter: Confirm selection',
        options: curResult.assetsForCompression.toList(),
      );
      final toRemove = curResult.assetsForCompression.indexed
          .where((e) => indexes.contains(e.$1))
          .map((e) => e.$2);
      totalAssets =
          curResult.assetsForCompression
              .where((e) => !toRemove.contains(e))
              .toList();
      curResult.assetsForCompression = totalAssets;
      curResult.assetsToIgnore = toRemove.toList();

      if (curResult.assetsForCompression.isNotEmpty) {
        console.printWarning(
          '\nMarking ${curResult.assetsForCompression.length}/${curResult.allMediaAssets.length} assets for compression...',
        );
      } else {
        console.printSuccess('\n✨ Nothing to compress. Keeping all assets');
        return curResult;
      }
    }

    if (curResult.assetsForCompression.isEmpty) {
      console.printSuccess('Nothing to compress. Keeping all assets...');
      return curResult;
    }

    String? finalConfirm;
    double freedSpace = 0;
    console.printInfo(
      '\nFINAL CONFIRMATION: You are about to compress ${curResult.assetsForCompression.length} asset(s).',
    );
    do {
      console.printInputPrompt(
        'Proceed with compression? It may take a while (Y/N): ',
      );
      finalConfirm = console.read();
      if (finalConfirm.isYes) {
        freedSpace += await console.printLoading<double>(
          message:
              'Compressing ${curResult.assetsForCompression.length} asset(s)',
          work: () {
            final freed = _compress(curResult.assetsForCompression);
            if (freed > 0) {
              console.printSuccess(
                '\n✨ You have freed up ${freed.toStorageString()} of space.',
              );
            } else {
              console.printError('Unable to compress some assets');
            }
            return freed.clamp(0, double.infinity); // no negative nums
          },
        );
      } else if (finalConfirm.isNo) {
        console.printError('Compression cancelled by user.');
        _result =
            curResult
              ..hasCompressed = false
              ..spaceOfMediaAssetsAfterCompress = null;
        return _result;
      } else {
        console.printError('Invalid option. Please enter "y" or "n"');
      }
    } while (!finalConfirm.isYesOrNo);

    _result =
        curResult
          ..spaceOfMediaAssetsAfterCompress =
              curResult.spaceOfMediaAssetsBeforeCompress - freedSpace
          ..hasCompressed = freedSpace > 0;

    return _result;
  }

  double _compress(List<String> assets) {
    double result = 0;
    for (var assetRelativePath in assets) {
      final path = p.join(fs.projectRoot, assetRelativePath);
      if (!fs.fileExists(path)) {
        console.printWarning(
          'File not found, skipping compression: "$assetRelativePath"',
        );
        continue;
      }
      if (client.isCurrentlyUnsupported(assetRelativePath)) {
        console.printWarning(
          '$assetRelativePath: ${p.extension(assetRelativePath)} files are currently unsupported. We are working hard to add support for all kinds of media. Expect updates soon!',
        );
        continue;
      }
      try {
        final res = client.compressMedia(path);
        if (res != null && res > 0) {
          result += res;
          changelogManager.updateFilesCompressed(assetRelativePath);
          console.printSuccess(
            '\nCompressed: $assetRelativePath: -${res.toStorageString()}',
          );
        } else {
          console.printWarning(
            '\nCould not compress further: $assetRelativePath. ${!['.png', '.gif', '.tif', '.tiff'
                    '.ico', '.bmp'].contains(p.extension(assetRelativePath)) ? 'Consider lowering the quality setting' : ''}',
          );
        }
      } catch (e) {
        console.printError('Error compressing $path: $e');
      }
    }
    return result;
  }
}
