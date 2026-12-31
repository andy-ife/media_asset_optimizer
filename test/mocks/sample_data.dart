import 'dart:io';

import 'package:media_asset_optimizer/src/models/asset_path.dart';

const validPubspec = '''
name: dio
version: 5.11.1

description: |
  A powerful HTTP networking package,
  supports Interceptors,
  Aborting and canceling a request,
  Custom adapters, Transformers, etc.
topics:
  - dio
  - http
  - network
  - interceptor
  - middleware
homepage: https://github.com/cfug/dio
repository: https://github.com/cfug/dio/blob/main/dio
issue_tracker: https://github.com/cfug/dio/issues

environment:
  sdk: '>=2.18.0 <4.0.0'

dependencies:
  async: ^2.8.2
  collection: ^1.16.0
  http_parser: ^4.0.0
  meta: ^1.5.0
  mime: '>=1.0.0 <3.0.0'
  path: ^1.8.0

  dio_web_adapter: '>=1.1.0 <3.0.0'

dev_dependencies:
  lints: any
  test: ^1.5.1
  build_runner: any
  coverage: ^1.0.3
  crypto: ^3.0.2
  mockito: ^5.2.0

  # Shared test package.
  dio_test:
    git:
      url: https://github.com/cfug/dio
      path: dio_test
  
  assets:
  - assets/awesome_vid.mp4
  - assets/awesome_aud.mp3
  - assets/awesome_pic.jpg
  - android/app/src/main/res/raw/alarm.wav
  - android/app/src/main/res/drawable/background.png
  - ios/Runner/Assets.xcassets/AppIcon.appiconset/AppIcon-20@2x.png
  - ios/Runner/Assets.xcassets/LaunchBackground.imageset/background.png
''';

const validPubspecNoAssets = '''
name: dio
version: 5.11.1

description: |
  A powerful HTTP networking package,
  supports Interceptors,
  Aborting and canceling a request,
  Custom adapters, Transformers, etc.
topics:
  - dio
  - http
  - network
  - interceptor
  - middleware
homepage: https://github.com/cfug/dio
repository: https://github.com/cfug/dio/blob/main/dio
issue_tracker: https://github.com/cfug/dio/issues

environment:
  sdk: '>=2.18.0 <4.0.0'

dependencies:
  async: ^2.8.2
  collection: ^1.16.0
  http_parser: ^4.0.0
  meta: ^1.5.0
  mime: '>=1.0.0 <3.0.0'
  path: ^1.8.0

  dio_web_adapter: '>=1.1.0 <3.0.0'

dev_dependencies:
  lints: any
  test: ^1.5.1
  build_runner: any
  coverage: ^1.0.3
  crypto: ^3.0.2
  mockito: ^5.2.0

  # Shared test package.
  dio_test:
    git:
      url: https://github.com/cfug/dio
      path: dio_test
  
''';

/// missing package `name:` field
const invalidPubspec = '''
version: 5.11.1

description: |
  A powerful HTTP networking package,
  supports Interceptors,
  Aborting and canceling a request,
  Custom adapters, Transformers, etc.
topics:
  - dio
  - http
  - network
  - interceptor
  - middleware
homepage: https://github.com/cfug/dio
repository: https://github.com/cfug/dio/blob/main/dio
issue_tracker: https://github.com/cfug/dio/issues

environment:
  sdk: '>=2.18.0 <4.0.0'

dependencies:
  async: ^2.8.2
  collection: ^1.16.0
  http_parser: ^4.0.0
  meta: ^1.5.0
  mime: '>=1.0.0 <3.0.0'
  path: ^1.8.0

  dio_web_adapter: '>=1.1.0 <3.0.0'

dev_dependencies:
  lints: any
  test: ^1.5.1
  build_runner: any
  coverage: ^1.0.3
  crypto: ^3.0.2
  mockito: ^5.2.0

  # Shared test package.
  dio_test:
    git:
      url: https://github.com/cfug/dio
      path: dio_test
''';

final Set<AssetPath> samplePubspecAssets = {
  sampleAsset('assets/awesome_vid.mp4'),
  sampleAsset('assets/awesome_aud.mp3'),
  sampleAsset('assets/awesome_pic.jpg'),
  sampleAsset('android/app/src/main/res/raw/alarm.wav'),
  sampleAsset('android/app/src/main/res/drawable/background.png'),
  sampleAsset(
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/AppIcon-20@2x.png',
  ),
  sampleAsset(
    'ios/Runner/Assets.xcassets/LaunchBackground.imageset/background.png',
  ),
};

final Set<AssetPath> sampleFlutterAssets = {
  sampleAsset('assets/images/logo.png'),
  sampleAsset('assets/images/banner.jpg'),
  sampleAsset('assets/icons/home.svg'),
  sampleAsset('assets/audio/alert.wav'),
  sampleAsset('assets/videos/intro.mp4'),
};

final Set<AssetPath> sampleAndroidAssets = {
  sampleAsset('android/app/src/main/res/drawable/background.png'),
  sampleAsset('android/app/src/main/res/drawable-hdpi/icon.png'),
  sampleAsset('android/app/src/main/res/raw/alarm.wav'),
  sampleAsset('android/app/src/main/res/raw/theme.mp3'),
};

final Set<AssetPath> sampleIosAssets = {
  sampleAsset(
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/AppIcon-20@2x.png',
  ),
  sampleAsset(
    'ios/Runner/Assets.xcassets/LaunchBackground.imageset/background.png',
  ),
  sampleAsset('ios/Runner/Assets.xcassets/Sounds/alert.wav'),
};

String get sampleProjectRoot =>
    Platform.isWindows ? 'C:\\rootProj' : '/rootProj';

String get sampleFfmpegPath =>
    Platform.isWindows
        ? 'C:\\Program Files\\ffmpeg\\ffmpeg'
        : '/usr/bin/ffmpeg';

const sampleIgnoredDirs = ['test', 'build'];

AssetPath sampleAsset(String relative) =>
    AssetPath(projectRoot: sampleProjectRoot, relative: relative);
