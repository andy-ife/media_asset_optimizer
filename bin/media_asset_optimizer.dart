import 'package:media_asset_optimizer/media_asset_optimizer.dart';
import 'package:media_asset_optimizer/src/ui/console.dart';

Future<void> main(List<String> arguments) async {
  App(console: await Console().init()).start(arguments);
}
