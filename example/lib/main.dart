import 'package:example/pages_view.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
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
        primaryColor: Colors.blueGrey[700],
        primaryContrastingColor: Colors.white,
      ),
      home: PagesView(),
    );
  }
}
