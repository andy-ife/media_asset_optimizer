import 'package:media_asset_optimizer/media_asset_optimizer.dart';
import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';

/// Run app
Future<void> main(List<String> arguments) async {
  try {
    final fs = FileSystemClient();
    final console = await Console().init();
    final cli = Cli(projectRoot: fs.projectRoot, console: console);
    App(fs: fs, console: console, cli: cli).start(arguments);
  } catch (e) {
    print('\x1B[31m$e\x1B[0m');
  }
}
