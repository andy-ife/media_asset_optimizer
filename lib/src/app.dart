import 'package:media_asset_optimizer/src/app/analysis_printer.dart';
import 'package:media_asset_optimizer/src/app/asset_changelog_manager.dart';
import 'package:media_asset_optimizer/src/app/asset_compressor.dart';
import 'package:media_asset_optimizer/src/app/asset_usage_scanner.dart';
import 'package:media_asset_optimizer/src/exception/file_exception.dart';
import 'package:media_asset_optimizer/src/exception/transcoder_exception.dart';
import 'package:media_asset_optimizer/src/io/file/compression_client.dart';
import 'package:media_asset_optimizer/src/models/session.dart';
import 'package:media_asset_optimizer/src/runner.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:media_asset_optimizer/src/utils/asset_utils.dart';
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
    this.cli = cli ?? Cli(console: console);

    assert(
      console != null && console.initialized,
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

      String? outputPath = cli.outputPath;
      if (outputPath != null) {
        if (fs.isFile(outputPath)) {
          throw IsAFileException(outputPath);
        }

        final normalizedRoot = p.normalize(fs.projectRoot);
        final resolvedOutput =
            p.isAbsolute(outputPath)
                ? p.normalize(outputPath)
                : p.normalize(p.join(normalizedRoot, outputPath));
        if (!p.isWithin(normalizedRoot, resolvedOutput)) {
          throw NotRelativeToProjectRootException(outputPath);
        }

        if (!fs.directoryExists(outputPath)) {
          fs.createDir(outputPath);
        }
        outputPath = p.relative(resolvedOutput, from: normalizedRoot);
        fs.createDir(outputPath);
        cli.outputPath = outputPath;
      }

      String? ffmpegPath = cli.ffmpegPath;
      if (ffmpegPath != null && fs.isLinux) {
        String? ffmpeg;
        if (fs.isDirectory(ffmpegPath)) {
          final files = fs.getFilesRecursivelyRelative(ffmpegPath);
          ffmpeg = files.firstWhere(
            (e) => p.basename(e) == 'ffmpeg',
            orElse: () => '',
          );
        } else if (fs.isFile(ffmpegPath) &&
            p.basename(ffmpegPath) == 'ffmpeg') {
          ffmpeg = ffmpegPath;
        }

        if (ffmpeg == null || ffmpeg.isEmpty) {
          throw InvalidFfmpegPathException(null);
        }
        cli.ffmpegPath = ffmpeg;
      }

      final bool isSingleFileRun =
          cliMode == CliMode.compressFile ||
          (cliMode == CliMode.dryRun && cli.singleFile != null);
      final Set<String> allAssets;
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
              outputPaths: [],
              force: cli.force,
              mode: cliMode,
            ).init(),
      );

      final mediaAssets = allAssets.where(AssetUtils.isMedia).toSet();
      final assetsToCompress =
          cli.force
              ? mediaAssets
              : changelogManager.getUntrackedAssetsForCompression(mediaAssets);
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
          client:
              await CompressionClient(
                fs: fs,
                quality: cli.quality,
                outputPath: cli.outputPath,
                ffmpegPath: cli.ffmpegPath,
              ).init(),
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
