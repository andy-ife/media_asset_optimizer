import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:media_asset_optimizer/src/models/changed_asset.dart';

/// Represents the result of a compression session by the application
class CompressionResult {
  CompressionResult({
    required this.allMediaAssets,
    required this.assetsForCompression,
    required this.assetsCompressedSuccessfully,
    required this.skippedAssets,
    required this.assetsToIgnore,
    required this.assetsForCompressionTree,
    required this.spaceOfMediaAssetsBeforeCompress,
    required this.potentiallySavedSpace,
    required this.spaceOfMediaAssetsAfterCompress,
    required this.quality,
    required this.outputPath,
    required this.hasAnalyzed,
    required this.hasCompressed,
    required this.force,
    required this.cliMode,
  });

  /// All assets in the project including non-media assets
  Set<String> allMediaAssets;

  /// Assets to be compressed. Media assets only. Usually excludes previously compressed assets via media_log.json,
  /// but this behaviour can be overriden using `--force` Cli Flag
  List<String> assetsForCompression;

  /// Assets compressed successfully without errors.
  /// Ready to be processed by [AssetChangelogManager] and added to the [logFile]
  List<ChangedAsset> assetsCompressedSuccessfully;

  /// List of previously compressed assets from media_log.json that we are skipping
  List<String>? skippedAssets;

  /// User-specified list of assets to ignore
  List<String>? assetsToIgnore;

  /// Used to print the file tree
  Map<String, dynamic> assetsForCompressionTree;

  /// Space taken by all media assets before compression
  double spaceOfMediaAssetsBeforeCompress;

  /// Estimated space that will be saved after compression. Calculated before compression
  double potentiallySavedSpace;

  /// Accurate space taken by media assets after compression. Calculated after compression
  double? spaceOfMediaAssetsAfterCompress;

  /// Compression quality. Default is 80
  int quality;

  /// Output folder for compressed files
  String? outputPath;

  /// Whether analysis has been performed
  bool hasAnalyzed;

  /// Whether compression has been performed
  bool hasCompressed;

  /// Whether the app was run in `force` mode
  ///
  /// Force mode makes the app ignore media_log.json, and compress everything
  bool force;

  /// The [CliMode] that the session was run in
  CliMode cliMode;
}
