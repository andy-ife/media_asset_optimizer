import 'package:media_asset_optimizer/src/app/analysis_printer.dart';
import 'package:media_asset_optimizer/src/app/asset_changelog_manager.dart';
import 'package:media_asset_optimizer/src/app/asset_compressor.dart';
import 'package:media_asset_optimizer/src/app/asset_usage_scanner.dart';
import 'package:media_asset_optimizer/src/exception/file_exception.dart';
import 'package:media_asset_optimizer/src/exception/transcoder_exception.dart';
import 'package:media_asset_optimizer/src/io/file/compression_client.dart';
import 'package:media_asset_optimizer/src/models/asset_path.dart';
import 'package:media_asset_optimizer/src/models/session.dart';
import 'package:media_asset_optimizer/src/runner.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:path/path.dart' as p;

/// Starts the application process.
class App {
  /// Creates an [App] with a [FileSystemClient], [Console], and [Cli].
  ///
  /// We should generally use the same [fs], [console], and [cli] objects across a session (i.e create them at app start and pass down via constructors).
  /// [Console] should be initialized using [Console.init]
  App({FileSystemClient? fs, Console? console, Cli? cli}) {
    this.fs = fs ?? FileSystemClient(ignoredDirs: ['test', 'build']);
    this.console = console ?? Console();
    this.cli =
        cli ?? Cli(projectRoot: this.fs.projectRoot, console: this.console);

    assert(
      this.console.initialized,
      'Console() must be initialized asynchronously using Console.init()',
    );
  }

  /// The [FileSystemClient] to be used for this session
  ///
  /// Handles io file operations
  late final FileSystemClient fs;

  /// The [Console] to be used for this session.
  ///
  /// Handles printing output to the terminal and reading user input
  late final Console console;

  /// The [Cli] to be used for this session
  ///
  /// Starts the interactive Cli and records user flags and inputs
  late final Cli cli;

  /// Starts the app
  Future<void> start(List<String> args) async {
    fs.cleanupOnAppExit(
      onExit: () {
        cleanup();
      },
    );

    // App
    try {
      if (fs.projectRoot != fs.currentDir) {
        console.printInfo('Changed project root to: ${fs.projectRoot}');
      }

      final cliMode = cli.start(args);

      if (cliMode == CliMode.none) {
        fs.exitApp(0);
      }

      AssetPath? outputPath = cli.outputPath;
      if (outputPath != null && fs.isFile(outputPath.absolute)) {
        throw IsAFileException(outputPath.relative);
      }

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
      final assetsToCompress = changelogManager
          .getUntrackedAssetsForCompression(mediaAssets);
      final skippedAssets = mediaAssets.difference(assetsToCompress).toList();

      // Start
      final runner = Runner(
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

      await runner.run();
    } catch (e) {
      console.printError(e.toString());
    } finally {
      cleanup();
      fs.exitApp(0);
    }
  }

  /// Stuff to do just before the app shuts down
  void cleanup() {
    console.resetConsole();
  }
}
