import 'package:media_asset_optimizer/src/app/analysis_printer.dart';
import 'package:media_asset_optimizer/src/app/asset_changelog_manager.dart';
import 'package:media_asset_optimizer/src/app/asset_compressor.dart';
import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:media_asset_optimizer/src/models/asset_path.dart';
import 'package:media_asset_optimizer/src/models/compression_result.dart';

/// Orchestrates the workflow between different app components
class Runner {
  /// Creates a [Runner] with a [CliMode], [AssetCompressor], [AnalysisPrinter], and [AssetChangelogManager]
  ///
  /// [Runner] acts as an orchestrator directing the interactions between these different components
  const Runner({
    required this.cliMode,
    required this.compressor,
    required this.printer,
    required this.changelogManager,
    this.singleFile,
  });

  /// The [CliMode] for the current session
  final CliMode cliMode;

  /// Asset to compress when [cliMode] is [CliMode.compressFile].
  final AssetPath? singleFile;

  /// The [AssetCompressor] that handles the actual file compression
  final AssetCompressor compressor;

  /// [AnalysisPrinter] handles dry run and compression analysis terminal output
  final AnalysisPrinter printer;

  /// Handles changelog file tracking and skipping previously compressed assets
  final AssetChangelogManager changelogManager;

  /// Begins the execution of the different components
  ///
  /// After the initial setup in [App], this is where the rest of the application's operations resides
  Future<void> run() async {
    switch (cliMode) {
      case CliMode.compressAll || CliMode.compressSome:
        {
          final result = await compress(
            selectAssetsToIgnore: cliMode == CliMode.compressSome,
          );
          if (result == null) return;

          if (result.hasCompressed) {
            changelogManager.updateChangelog(result);
            printer.printWorkSummary(result);
          }
          break;
        }
      case CliMode.compressFile:
        {
          if (singleFile == null) {
            break;
          }
          final result = await compressor.compressFile(singleFile!);
          if (result != null && result.hasCompressed) {
            changelogManager.updateChangelog(result);
            printer.printWorkSummary(result);
          }
          break;
        }
      case CliMode.dryRun:
        {
          dryRun();
          break;
        }
      case CliMode.none:
        {
          break;
        }
    }
  }

  /// Dry run mode helper
  void dryRun() {
    final compressResult =
        singleFile != null
            ? compressor.analyzeFile(singleFile!)
            : compressor.analyze();
    if (compressResult == null) return;

    printer.printDryRunAnalysis(compressResult);
  }

  /// Compression helper
  Future<CompressionResult?> compress({
    required bool selectAssetsToIgnore,
  }) async {
    final compress0 = compressor.analyze();
    printer.printCompressAnalysis(compress0);

    final compress1 = await compressor.compressMultiple(
      selectAssetsToIgnore: selectAssetsToIgnore,
    );
    return compress1;
  }
}
