import 'package:example/pages_view.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:media_kit/media_kit.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  runApp(const ExampleApp());
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return CupertinoApp(
      title: 'media_asset_optimizer example',
      theme: CupertinoThemeData(
        primaryColor: CupertinoColors.systemTeal.highContrastColor,
        primaryContrastingColor: CupertinoColors.white,
      ),
      home: PagesView(),
    );
  }
}
