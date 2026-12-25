import 'package:example/pages_view.dart';
import 'package:flutter/cupertino.dart';
import 'package:media_kit/media_kit.dart';

/// ### example
///
/// The assets/ folder has two subfolders: original/ and compressed/.
///
/// When run, the sample app displays a side-by-side comparison of matching assets from these folders to show the difference in quality. 
/// The assets should have matching names in both folders e.g assets/original/logo.png and assets/compressed/logo.png.
///
/// You can play around with these files and use media_asset_optimizer to try different quality settings. 
/// Remember to specify the output folder as `assets/compressed`. For example:
///
/// ```sh
/// dart run media_asset_optimizer -o assets/compressed -a -q 60  # Try different -q (--quality) values
/// ```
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
