import 'package:media_asset_optimizer/src/initializer.dart';
import 'package:media_asset_optimizer/src/worker.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';

/// Starts the application process.
class App {
  /// Creates an [App] with a [FileSystemClient], [Console], and [Cli].
  ///
  /// We should generally use the same [fs], [console], and [cli] objects across a session (i.e create them at app start and pass down via constructors).
  /// [Console] should be initialized using [Console.init].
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

  /// The [FileSystemClient] to be used for this session.
  ///
  /// Handles io file operations.
  late final FileSystemClient fs;

  /// The [Console] to be used for this session.
  ///
  /// Handles printing output to the terminal and reading user input.
  late final Console console;

  /// The [Cli] to be used for this session.
  ///
  /// Starts the interactive Cli and records user flags and inputs.
  late final Cli cli;

  /// Starts the app
  Future<void> start(List<String> args) async {
    fs.cleanupOnAppExit(
      onExit: () {
        cleanup();
      },
    );

    try {
      // Init
      final initializer = Initializer(fs: fs, console: console, cli: cli);
      final result = await initializer.initialize(args);

      // Work
      final worker = Worker(
        cliMode: result.cliMode,
        singleFile: result.singleFile,
        compressor: result.compressor,
        printer: result.printer,
        changelogManager: result.changelogManager,
      );

      await worker.run();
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
