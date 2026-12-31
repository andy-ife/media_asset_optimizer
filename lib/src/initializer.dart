import 'package:media_asset_optimizer/src/app/analysis_printer.dart';
import 'package:media_asset_optimizer/src/app/asset_changelog_manager.dart';
import 'package:media_asset_optimizer/src/app/asset_compressor.dart';
import 'package:media_asset_optimizer/src/app/asset_usage_scanner.dart';
import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:media_asset_optimizer/src/exception/file_exception.dart'
    show IsAFileException;
import 'package:media_asset_optimizer/src/exception/transcoder_exception.dart';
import 'package:media_asset_optimizer/src/io/file/compression_client.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:media_asset_optimizer/src/models/asset_path.dart';
import 'package:path/path.dart' as p;

import 'models/session.dart';

/// The result of an the initialization/setup process.
///
/// This is passed to [Worker] to use to proceed with app work.
typedef InitializationResult =
    ({
      CliMode cliMode,
      AssetPath? singleFile,
      AssetCompressor compressor,
      AnalysisPrinter printer,
      AssetChangelogManager changelogManager,
    });

/// Handles initialization/setup work for the app, including running the cli and scanning the project.
class Initializer {
  /// Creates an [Initializer] with a [FileSystemClient], [Console], and [Cli]
  const Initializer({
    required this.fs,
    required this.console,
    required this.cli,
  });

  /// The [FileSystemClient] to be used for this session.
  ///
  /// Handles io file operations.
  final FileSystemClient fs;

  /// The [Console] to be used for this session.
  ///
  /// Handles printing output to the terminal and reading user input.
  final Console console;

  /// The [Cli] to be used for this session.
  ///
  /// Starts the interactive Cli and records user flags and inputs.
  final Cli cli;

  /// Performs app initialization.
  Future<InitializationResult> initialize(List<String> args) async {
    if (fs.projectRoot != fs.currentDir) {
      console.printInfo('Changed project root to: ${fs.projectRoot}');
    }

    final cliMode = cli.start(args);

    if (cliMode == CliMode.none) {
      fs.exitApp(0);
    }

    // output path
    AssetPath? outputPath = cli.outputPath;
    if (outputPath != null && fs.isFile(outputPath.absolute)) {
      throw IsAFileException(outputPath.relative);
    }

    // ffmpeg path
    AssetPath? ffmpegPath = cli.ffmpegPath;
    if (ffmpegPath != null && fs.isLinux) {
      AssetPath? ffmpeg;
      if (fs.isDirectory(ffmpegPath.absolute)) {
        final files = fs.getFilesRecursivelyRelative(ffmpegPath.absolute);
        final ffBinaryPath = files.firstWhere(
          (e) => p.basenameWithoutExtension(e) == 'ffmpeg',
          orElse: () => '',
        );
        ffmpeg =
            ffBinaryPath.isEmpty
                ? AssetPath.empty()
                : AssetPath(
                  projectRoot: fs.projectRoot,
                  relative: ffBinaryPath,
                  skipRelativeCheck: true,
                );
      } else if (fs.isFile(ffmpegPath.absolute) &&
          p.basenameWithoutExtension(ffmpegPath.absolute) == 'ffmpeg') {
        ffmpeg = ffmpegPath;
      }

      if (ffmpeg == null || ffmpeg == AssetPath.empty()) {
        throw InvalidFfmpegPathException(null);
      }
      cli.ffmpegPath = ffmpeg;
    }

    // single file mode
    final bool isSingleFileRun =
        cliMode == CliMode.compressFile ||
        (cliMode == CliMode.dryRun && cli.singleFile != null);
    final Set<AssetPath> allAssets;
    if (isSingleFileRun) {
      // A single file does not need the whole project scanned.
      allAssets = {};
    } else {
      final scanner = AssetUsageScanner(fs: fs, console: console);
      allAssets = await scanner.getAllAssets();
    }

    if (allAssets.isEmpty && !isSingleFileRun) {
      console.printInfo('\nNo assets found in the project. Exiting.');
      fs.exitApp(0);
    }

    final changelogManager = AssetChangelogManager(
      fs: fs,
      console: console,
      session:
          await Session(
            command: cli.command,
            args: args,
            bundleSize: null,
            startedAt: DateTime.now(),
            endedAt: null,
            totalFilesCompressed: 0,
            outputPaths: outputPath == null ? [] : [outputPath.relative],
            force: cli.force,
            mode: cliMode,
          ).init(),
    );

    final mediaAssets = allAssets.where((e) => e.isMedia()).toSet();
    final assetsToCompress = changelogManager.getUntrackedAssetsForCompression(
      mediaAssets,
    );
    final skippedAssets = mediaAssets.difference(assetsToCompress).toList();

    final result = (
      cliMode: cliMode,
      singleFile: cli.singleFile,
      compressor: AssetCompressor(
        allAssets: allAssets,
        assetsToCompress: assetsToCompress.toList(),
        skippedAssets: skippedAssets,
        fs: fs,
        console: console,
        force: cli.force,
        client:
            await CompressionClient(
              fs: fs,
              quality: cli.quality,
              outputPath: cli.outputPath,
              ffmpegPath: cli.ffmpegPath,
            ).init(),
        updateChangelogSingleFile: changelogManager.updateChangelogSingleFile,
      ),
      printer: AnalysisPrinter(fs: fs, console: console),
      changelogManager: changelogManager,
    );

    return result;
  }
}
