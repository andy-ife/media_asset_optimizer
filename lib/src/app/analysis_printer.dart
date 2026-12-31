import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/models/compression_result.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:media_asset_optimizer/src/utils/extension.dart';

/// Handles printing of dry run and compression analysis to the terminal.
class AnalysisPrinter {
  /// Creates an [AnalysisPrinter] with a [FileSystemClient] and [Console] to use for printing.
  AnalysisPrinter({required this.fs, Console? console})
    : console = console ?? Console(),
      assert(
        console != null && console.initialized,
        'Console() must be initialized asynchronously using Console.init()',
      );

  final FileSystemClient fs;
  final Console console;

  /// Prints analysis of the discovered files before compression. This includes the file tree,
  /// total assets, assets to be compressed, total size, skipped assets, target quality, and output path.
  void printCompressAnalysis(CompressionResult result) {
    final isAll =
        result.assetsToIgnore == null || result.assetsToIgnore!.isEmpty;
    console.printWarning(
      '\n🛠️  Assets MARKED FOR COMPRESSION (${isAll ? 'All media' : 'Selected media'} assets${isAll ? '' : ' only'}):',
    );
    if (result.assetsForCompression.isNotEmpty) {
      console.printWarning('(${result.assetsForCompression.length} files)');
      console.printTree(paths: result.assetsForCompressionTree, prefix: '');
    } else {
      console.printInfo('  None found.');
    }

    final selectedAssets = result.assetsForCompression.toSet();
    final totalAssets = result.allMediaAssets.length;
    final totalForCompression = selectedAssets.length;
    final spaceBefore = result.spaceOfMediaAssetsBeforeCompress;
    final totalSkippedAssets = result.skippedAssets?.length;

    console.printSubHeader('Pre-compression Summary:');
    console.printInfo(
      '• Total media assets (excluding hidden): ${totalAssets.toString()}',
    );

    console.printInfo(
      '• Assets marked for compression: ${totalForCompression.toString()}',
    );

    console.printInfo(
      '• Total media assets size: ${spaceBefore.toStorageString()}',
    );

    if (totalSkippedAssets != null && totalSkippedAssets > 0) {
      console.printInfo(
        '• Skipped assets (${result.force ? 'previous output directories' : 'previously compressed and output directories'}): $totalSkippedAssets',
      );
    }

    if (totalAssets > 0) {
      console.printInfo(
        '• Percentage selected for compression: ${((totalForCompression / totalAssets) * 100).toStringAsFixed(1)}%',
      );
    }

    console.printInfo('\n• Target quality: ${result.quality}');
    if (result.outputPath == null) {
      console.printWarning(
        'The operation will overwrite original files. Ensure you are using version control like Git, or  use --output-path to specify an output path and prevent overwrites',
      );
    } else {
      console.printInfo('• Output path: ${result.outputPath!.relative}');
    }

    console.printSuccess(
      '\n• Potential space to be saved (Rough estimate): ~${result.potentiallySavedSpace.toStorageString()}',
    );
  }

  /// Summarize what cleaning and compression would free up without
  /// changing any files. Meant to be more concise than the full
  /// [printCompressAnalysis] breakdown.
  void printDryRunAnalysis(CompressionResult result) {
    console.printHeader('Dry Run Analysis');
    console.printInfo('No files were changed. Here is what could be freed up:');

    final totalForCompression = result.assetsForCompression.length;
    final totalSkippedAssets = result.skippedAssets?.length;

    if (totalForCompression == 0) {
      console.printSuccess(
        '\n✨ Nothing to  compress. Your project is already lean.',
      );
      return;
    }

    if (totalForCompression == 0) {
      console.printInfo('  Nothing to compress.');
    } else {
      console.printInfo(
        '• Assets marked for compression: ${totalForCompression.toString()}',
      );
      if (totalSkippedAssets != null) {
        console.printInfo(
          '• Skipped assets (${result.force ? 'previous output directories' : 'previously compressed and output directories'}): $totalSkippedAssets',
        );
      }
      console.printInfo(
        '• Total media assets size: ${result.spaceOfMediaAssetsBeforeCompress.toStorageString()}',
      );
    }

    final totalPotentialSavings = result.potentiallySavedSpace;
    console.printSuccess(
      '\n• Potential space to be saved (Rough estimate): ~${totalPotentialSavings.toStorageString()}',
    );
    console.printInfo(
      '\nRun again without --dry-run to view detailed file trees and apply these changes.\nNote: Your final confirmation is required before any file is modified\n',
    );
  }

  /// Summarizes work done after a successful session.
  void printWorkSummary(CompressionResult? result) {
    final hasCompressed =
        result != null &&
        result.hasCompressed &&
        result.spaceOfMediaAssetsAfterCompress != null;

    if (hasCompressed) {
      console.printSuccess(
        "\nSpace taken by media assets before: ${result.spaceOfMediaAssetsBeforeCompress.to1dp.toStorageString()}",
      );
      console.printSuccess(
        'After compression: ${result.spaceOfMediaAssetsAfterCompress!.to1dp.toStorageString()}',
      );
      console.printSuccess(
        'Saved: ${(result.spaceOfMediaAssetsBeforeCompress - result.spaceOfMediaAssetsAfterCompress!).to1dp.toStorageString()}',
      );
      if (result.skippedAssets != null && result.skippedAssets!.isNotEmpty) {
        console.printWarning(
          '\n${result.skippedAssets!.length} ${result.force ? 'assets from output directories' : 'previously compressed assets'} were skipped (Check media_log.json for details).${result.force ? '' : '\nYou can override this behaviour and compress everything using --force'}',
        );
      }
    }
  }
}
