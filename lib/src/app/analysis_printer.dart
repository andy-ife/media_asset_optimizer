import 'package:media_asset_optimizer/src/app/asset_compressor.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:media_asset_optimizer/src/utils/extension.dart';

class AnalysisPrinter {
  AnalysisPrinter({required this.fs, Console? console})
    : console = console ?? Console(),
      assert(
        console!.initialized,
        'Console() must be initialized asynchronously using Console.init()',
      );

  final FileSystemClient fs;
  final Console console;

  void printCompressAnalysis(CompressResult result) {
    final isAll =
        result.assetsToIgnore == null || result.assetsToIgnore!.isEmpty;
    console.printWarning(
      '\n🔨 Assets MARKED FOR COMPRESSION (${isAll ? 'All media' : 'Selected media'} assets${isAll ? '' : ' only'}):',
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
    final totalNotSelected = result.allMediaAssets
        .difference(selectedAssets)
        .length;
    final spaceBefore = result.spaceOfMediaAssetsBeforeCompress;

    console.printSubHeader('Pre-compression Summary:');
    console.printInfo(
      '• Total assets (excluding hidden): ${totalAssets.toString()}',
    );

    console.printInfo(
      '• Assets marked for compression: ${totalForCompression.toString()}',
    );

    console.printInfo(
      '• Total media assets size: ${spaceBefore.toStorageString()}',
    );

    console.printInfo(
      '• Assets not selected for compression: ${totalNotSelected.toString()}',
    );

    if (totalAssets > 0) {
      console.printInfo(
        '• Percentage selected for compression: ${((totalForCompression / totalAssets) * 100).toStringAsFixed(1)}%',
      );
    }

    console.printInfo('\n• Target quality: ${result.quality}');
    if (result.outputPath == null) {
      console.printWarning(
        'The operation will overwrite original files. Ensure you are using version control like Git, or specify an output path to prevent overwrites',
      );
    } else {
      console.printInfo('• Output path: ${result.outputPath}');
    }

    console.printSuccess(
      '\n• Potential space to be saved: ${result.potentiallySavedSpace.toStorageString()}',
    );
  }

  /// Summarize what cleaning and compression would free up without
  /// changing any files. Meant to be more concise than the full
  /// [printCompressAnalysis] breakdown.
  void printDryRunAnalysis(CompressResult compressResult) {
    console.printHeader('Dry Run Analysis');
    console.printInfo('No files were changed. Here is what could be freed up:');

    final totalForCompression = compressResult.assetsForCompression.length;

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
      console.printInfo(
        '• Total media assets size: ${compressResult.spaceOfMediaAssetsBeforeCompress.toStorageString()}',
      );
      console.printInfo(
        '• Potential savings: ${compressResult.potentiallySavedSpace.toStorageString()}',
      );
    }

    final totalPotentialSavings = compressResult.potentiallySavedSpace;
    console.printSubHeader('Total Potential Savings:');
    console.printSuccess(
      '• Potential total savings: ${totalPotentialSavings.toStorageString()}',
    );
    console.printInfo(
      '\nRun again without --dry-run to view detailed file trees and apply these changes.',
    );
  }

  void printWorkSummary(CompressResult? compressResult) {
    final hasCompressed =
        compressResult != null &&
        compressResult.hasCompressed &&
        compressResult.spaceOfMediaAssetsAfterCompress != null;

    if (hasCompressed) {
      console.printSuccess(
        "\nSpace taken by media assets before: ${compressResult.spaceOfMediaAssetsBeforeCompress.to1dp.toStorageString()}",
      );
      console.printSuccess(
        'After compression: ${compressResult.spaceOfMediaAssetsAfterCompress!.to1dp.toStorageString()}',
      );
      console.printSuccess(
        'Saved: ${(compressResult.spaceOfMediaAssetsBeforeCompress - compressResult.spaceOfMediaAssetsAfterCompress!).to1dp.toStorageString()}',
      );
    }
  }
}
