import 'package:media_asset_optimizer/media_asset_optimizer.dart';
import 'package:media_asset_optimizer/src/io/file/compression_client.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/models/compression_result.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:media_asset_optimizer/src/utils/extension.dart';
import 'package:path/path.dart' as p;

/// Handles the core compression logic for different Cli modes, with their successes and failures.
///
/// The results of its operations are wrapped in a [CompressionResult] which can be sent and consumed by other application components.
class AssetCompressor {
  /// Creates an [AssetCompressor]
  ///
  /// - [allAssets] is a set of all assets including non-media
  /// - [assetsToCompress] is a list of assets marked for compression (media + non-skipped + non-ignored)
  /// - [skippedAssets] is a list of previously compressed assets from the changelog file that should be skipped
  /// - [CompressionClient] is the core compression engine that supports images, video, and audio across formats and platforms
  /// - See [App] in `app.dart` for information on [FileSystemClient] and [Console]
  AssetCompressor({
    required this.allAssets,
    required this.assetsToCompress,
    required this.skippedAssets,
    required this.fs,
    required this.client,
    required this.updateChangelogSingleFile,
    bool force = false,
    Console? console,
  }) : console = console ?? Console(),
       assert(
         console != null && console.initialized,
         'Console() must be initialized asynchronously using Console.init()',
       ),
       assert(
         client.initialized,
         'CompressionClient() must be initialized asynchronously using CompressionClient.init()',
       ),
       _force = force;

  /// Set of all assets including non-media.
  final Set<AssetPath> allAssets;

  /// List of assets marked for compression (media + non-skipped + non-ignored).
  final List<AssetPath> assetsToCompress;

  /// List of previously compressed assets from the changelog file and output dirs that should be skipped.
  final List<AssetPath> skippedAssets;

  /// Core compression engine that supports images, video, and audio across formats and platforms.
  final CompressionClient client;

  /// Callback to update the changelog file after a single successful compression.
  ///
  /// This method should be idempotent and shouldn't modify external objects.
  /// This is because compression runs in an isolate, so any modifications to external data are lost once it completes.
  /// 
  /// The [ChangedAsset] arg is the asset that was just compressed.
  /// 
  /// The [int] arg is the number of assets successsfully compressed in the session at that point.
  final void Function(ChangedAsset, int) updateChangelogSingleFile;

  final FileSystemClient fs;
  final Console console;

  /// Whether the app was run in [force] mode.
  late final bool _force;

  CompressionResult? _result;

  /// The [CompressionResult] for the current session.
  ///
  /// Its properties are updated incrementally as more app operations are completed.
  CompressionResult? get result => _result;

  /// The list of successfully compressed assets during the session. Updated incrementally.
  ///
  /// It is assigned to the [CompressionResult] after a complete session.
  final List<ChangedAsset> assetsCompressedSuccessfully = [];

  /// Performs initial analysis of discovered assets before compression.
  /// This includes file content verification, calculation of size before compression, and file tree building.
  CompressionResult analyze() {
    final List<AssetPath> verifiedAssetsToCompress = [];
    double spaceofMediaAssetsBeforeCompress = 0;

    if (skippedAssets.isNotEmpty) {
      console.printInfo(
        '\nSkipping ${skippedAssets.length} previously compressed assets (Check media_log.json for details).\nYou can override this behaviour and compress everything using --force',
      );
    }

    for (final asset in assetsToCompress) {
      bool isNonEmpty = false;
      try {
        if (fs.fileExists(asset.absolute)) {
          final size = fs.lengthSync(asset.absolute);
          isNonEmpty = size > 0;
          spaceofMediaAssetsBeforeCompress += size;
          // update the list with the info we know for now. other info added later
          // assets can be removed when/if they fail compression
          assetsCompressedSuccessfully.add(
            ChangedAsset(
              name: p.basename(asset.relative),
              relativePath: asset.relative,
              outputPath:
                  asset.getResolvedOutputPath(client.outputPath).relative,
              // hashing takes time so save it till we're sure of success
              fileHashChanged: ChangedValue(before: '', after: null),
              fileSizeChanged: ChangedValue(before: size, after: null),
              modifiedAt: DateTime.fromMicrosecondsSinceEpoch(0),
              compressionQuality: client.quality,
            ),
          );
        }
      } catch (e) {
        console.printWarning('Could not check size of "${asset.relative}": $e');
      }

      if (isNonEmpty) {
        verifiedAssetsToCompress.add(asset);
      }
    }

    final compressTree = console.buildTree(verifiedAssetsToCompress);
    final quality = client.quality ?? defaultQuality;

    _result = CompressionResult(
      allMediaAssets: allAssets.where((e) => e.isMedia()).toSet(),
      assetsForCompression: verifiedAssetsToCompress,
      assetsCompressedSuccessfully: [],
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
      force: _force,
    );
    return _result!;
  }

  /// Analyzes one asset without modifying it, for dry-run mode.
  ///
  /// [assetPath] may be absolute or relative to the project root.
  CompressionResult? analyzeFile(AssetPath assetPath) {
    return _prepareFile(assetPath, trackSuccess: false)?.result;
  }

  /// Compress one asset instead of the whole project.
  ///
  /// [assetPath] may be absolute or relative to the project root.
  Future<CompressionResult?> compressFile(AssetPath asset) async {
    final prepared = _prepareFile(asset, trackSuccess: true);
    if (prepared == null) return null;

    final relativePath = prepared.asset.relative;
    final size = prepared.size;
    final result = prepared.result;

    console.printInfo('\nCompressing single asset: $relativePath');
    final freedSpace = _compress([asset]);

    _result =
        result
          ..spaceOfMediaAssetsAfterCompress =
              (size - freedSpace).clamp(0, double.infinity).toDouble()
          ..assetsCompressedSuccessfully = assetsCompressedSuccessfully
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

  /// Validates a single asset and builds the result used by both
  /// [compressFile] and [analyzeFile].
  ({AssetPath asset, int size, CompressionResult result})? _prepareFile(
    AssetPath asset, {
    required bool trackSuccess,
  }) {
    if (!fs.fileExists(asset.absolute)) {
      console.printError('File not found: "${asset.relative}"');
      return null;
    }

    if (!asset.isMedia()) {
      console.printError('Unsupported media file: "${asset.relative}"');
      return null;
    }

    final size = fs.lengthSync(asset.absolute);
    if (size <= 0) {
      console.printWarning(
        'File is empty, skipping compression: "${asset.relative}"',
      );
      return null;
    }

    if (trackSuccess) {
      // update changedAssets with the info we know for now. other info added later
      assetsCompressedSuccessfully.add(
        ChangedAsset(
          name: p.basename(asset.relative), // relative
          relativePath: asset.relative,
          outputPath: asset.getResolvedOutputPath(client.outputPath).relative,
          // hashing takes time so save it till we're sure of success
          fileHashChanged: ChangedValue(before: '', after: null),
          fileSizeChanged: ChangedValue(before: size, after: null),
          modifiedAt: DateTime.fromMicrosecondsSinceEpoch(0),
          compressionQuality: client.quality,
        ),
      );
    }

    final quality = client.quality ?? defaultQuality;

    final result = CompressionResult(
      allMediaAssets: {asset},
      assetsForCompression: [asset],
      assetsCompressedSuccessfully: [],
      assetsToIgnore: null,
      skippedAssets: null,
      assetsForCompressionTree: console.buildTree([asset]),
      spaceOfMediaAssetsBeforeCompress: size.toDouble(),
      potentiallySavedSpace: (size.toDouble() * (1 - quality / 100)) / 2,
      spaceOfMediaAssetsAfterCompress: null,
      quality: quality,
      outputPath: client.outputPath,
      hasAnalyzed: true,
      hasCompressed: false,
      force: _force,
    );
    _result = result;
    return (asset: asset, size: size, result: result);
  }

  /// Compress multiple assets. Used in the [compressAll] and [compressSome] Cli Modes.
  ///
  /// It is an interactive process that requires user input before proceeding with compression.
  /// During [compressSome] mode, it prompts the user to select which assets to skip
  Future<CompressionResult?> compressMultiple({
    bool selectAssetsToIgnore = false,
  }) async {
    if (_result == null || _result?.hasAnalyzed == false) {
      console.printError('Run analysis before compression');
      return null;
    }

    var curResult = _result!;

    if (selectAssetsToIgnore) {
      List<AssetPath> totalAssets = [];
      console.printInfo(
        '\nSelect assets to skip (Remove from compression list)',
      );
      final indexes = console.printMultiSelect(
        message: 'space: Select  |  enter: Confirm selection',
        options: curResult.assetsForCompression.map((e) => e.relative).toList(),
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
        // compress in a separate isolate
        final compression = await console.printLoading<
          ({double freedSpace, List<ChangedAsset> changedAssets})
        >(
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
            return (
              freedSpace: freed.clamp(0, double.infinity), // no negative nums
              changedAssets: List.of(assetsCompressedSuccessfully),
            );
          },
        );
        freedSpace += compression.freedSpace;
        assetsCompressedSuccessfully
          ..clear()
          ..addAll(compression.changedAssets);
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
          ..assetsCompressedSuccessfully = assetsCompressedSuccessfully
          ..hasCompressed = freedSpace > 0;

    return _result;
  }

  double _compress(List<AssetPath> assets) {
    double result = 0;
    for (var asset in assets) {
      if (!fs.fileExists(asset.absolute)) {
        console.printWarning(
          'File not found, skipping compression: "${asset.relative}"',
        );
        _removeFailedAsset(asset);
        continue;
      }
      if (client.isCurrentlyUnsupported(asset.relative)) {
        console.printWarning(
          '${asset.relative}: ${p.extension(asset.relative)} files are currently unsupported. We are working hard to add support for all kinds of media. Expect updates soon!',
        );
        _removeFailedAsset(asset);
        continue;
      }
      try {
        // The original file is overwritten when there is no output directory,
        // so its hash has to be captured before compression
        final beforeHash = fs.hash(asset.absolute);
        final res = client.compressMedia(asset);
        if (res != null && res > 0) {
          result += res;
          _updateSuccessfulAsset(asset, beforeHash);
          console.printSuccess(
            '\nCompressed: ${asset.relative}: -${res.toStorageString()}',
          );
        } else {
          console.printWarning(
            '\nCould not compress further: ${asset.relative}. ${!['.png', '.gif', '.tif', '.tiff', '.ico', '.bmp'].contains(p.extension(asset.relative)) ? 'Consider lowering the quality setting' : ''}',
          );
          _removeFailedAsset(asset);
        }
      } catch (e) {
        console.printError('Error compressing ${asset.relative}: $e');
        _removeFailedAsset(asset);
      }
    }
    return result;
  }

  void _removeFailedAsset(AssetPath asset) {
    assetsCompressedSuccessfully.removeWhere(
      (e) => e.relativePath == asset.relative,
    );
  }

  /// Store the [beforeHash] and [modifiedAt] of the original asset
  void _updateSuccessfulAsset(AssetPath asset, String beforeHash) {
    var changedAsset = assetsCompressedSuccessfully.firstWhere(
      (e) => e.relativePath == asset.relative,
      orElse: () => ChangedAsset.empty(),
    );

    if (changedAsset == ChangedAsset.empty()) return;

    final index = assetsCompressedSuccessfully.indexOf(changedAsset);
    final outputPath = asset.getResolvedOutputPath(client.outputPath);
    // The compressed asset is written over the original when there is no output dir
    final outputFullPath = outputPath.absolute;
    final originalFullPath = asset.absolute;

    changedAsset = changedAsset.copyWith(
      outputPath: () => outputPath.relative,
      fileHashChanged: ChangedValue(
        before: beforeHash,
        after: fs.hash(outputFullPath),
      ),
      fileSizeChanged: changedAsset.fileSizeChanged.copyWith(
        after: () => fs.lengthSync(outputFullPath),
      ),
      modifiedAt: fs.lastModified(originalFullPath),
      compressionQuality: () => client.quality,
    );

    assetsCompressedSuccessfully[index] = changedAsset;

    updateChangelogSingleFile(
      changedAsset,
      assetsCompressedSuccessfully.where((e) => e.isCompressed).length,
    );
  }
}
