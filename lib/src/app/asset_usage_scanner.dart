import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/exception/file_exception.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:media_asset_optimizer/src/utils/asset_utils.dart';
import 'package:path/path.dart' as p;

/// Base Flutter assets dir
const assetsDir = 'assets';

/// Android resources dir
const androidAssetsDir = 'android/app/src/main/res';

/// iOS assets dir
const iosAssetsDir = 'ios/Runner/Assets/Assets.xcassets';

/// All assets
List<String> get allAssetsDirs => [assetsDir, androidAssetsDir, iosAssetsDir];

final pubspecNameRegex = RegExp(r'^\s*name:\s*([a-z0-9_]+)', multiLine: true);
final pubspecEnvironmentRegex = RegExp(
  r'^\s*environment:\s*\n(?:[ \t]+.+\n?)*',
  multiLine: true,
);

/// Scans the project for all assets - both media and non-media.
///
/// Checks the pubspec.yaml file, [assetsDir], [androidAssetsDir], and [iosAssetsDir].
class AssetUsageScanner {
  /// Creates an [AssetUsageScanner] with a [FileSystemClient] and [Console]
  AssetUsageScanner({required this.fs, Console? console})
    : console = console ?? Console(),
      assert(
        console != null && console.initialized,
        'Console() must be initialized asynchronously using Console.init()',
      );

  final FileSystemClient fs;
  final Console console;

  /// Scans the entire project for all assets, including non-media. Excludes hidden and ignored dirs.
  Future<Set<String>> getAllAssets() {
    return console.printLoading<Set<String>>(
      message: 'Finding project assets (Excluding hidden and ignored dirs)',
      work: () {
        return {
          ...getFlutterAssets(),
          ...getAndroidAssets(),
          ...getIosAssets(),
          ...getPubspecAssets(),
        };
      },
    );
  }

  /// Scans the Flutter assets folder
  Set<String> getFlutterAssets() {
    return findAllFilesInDirectory(p.join(fs.projectRoot, assetsDir));
  }

  /// Scans the Android resources folder
  Set<String> getAndroidAssets() {
    return findAllFilesInDirectory(p.join(fs.projectRoot, androidAssetsDir));
  }

  /// Scans the iOS assets folder
  Set<String> getIosAssets() {
    return findAllFilesInDirectory(p.join(fs.projectRoot, iosAssetsDir));
  }

  /// Retrieves assets declared in the pubspec.yaml file
  Set<String> getPubspecAssets() {
    return extractPubspecAssets();
  }

  // ===============
  // Helpers
  // ==============

  /// Returns the list of assets from the assets section if present in pubspec.yaml
  Set<String> extractPubspecAssets() {
    final pubspecContent = fs.readPubspec();
    if (!(pubspecNameRegex.hasMatch(pubspecContent) &&
        pubspecEnvironmentRegex.hasMatch(pubspecContent))) {
      throw InvalidPubspecFileException();
    }

    final assetRegex = RegExp(r'assets:\s*((?:\s+-\s+.+\n)+)', multiLine: true);
    final match = assetRegex.firstMatch(pubspecContent);
    if (match == null) return {};
    final assetLines =
        match
            .group(1)!
            .split('\n')
            .where((line) => line.trim().startsWith('-'))
            .map(
              (line) => line
                  .trim()
                  .substring(1)
                  .trim()
                  .replaceAll("'", '')
                  .replaceAll('"', ''),
            )
            .toList();
    final assets = <String>{};
    for (var declaration in assetLines) {
      String path = declaration;
      if (declaration.contains(fs.projectRoot)) {
        path = p.relative(declaration, from: fs.projectRoot);
      }
      if (fs.isDirectory(path)) {
        assets.addAll(fs.getFilesRecursivelyRelative(path));
      } else {
        assets.add(path);
      }
    }
    return assets;
  }

  /// Find all files in a directory.
  ///
  /// Excludes hidden files
  Set<String> findAllFilesInDirectory(String dir) {
    final files = <String>{};
    if (!fs.directoryExists(dir)) {
      return files;
    }
    for (var entity in fs.getFilesRecursivelyRelative(dir)) {
      if (_shouldIgnore(dir)) continue;
      try {
        if (fs.isFile(entity)) {
          if (!p.basename(entity).startsWith('.')) {
            files.add(p.relative(entity, from: fs.projectRoot));
          }
        }
      } catch (e) {
        console.printError('Error listing files in $dir: $e');
      }
    }
    if (files.isEmpty) {
      console.printWarning('\nNo files found in the assets directory $dir');
    } else {
      console.printInfo(
        '\nFound ${files.length} files in ${p.relative(dir, from: fs.projectRoot)}${p.separator}',
      );
      final nonMedia = files.where((e) => !AssetUtils.isMedia(e));
      if (nonMedia.isNotEmpty) {
        console.printInfo(
          '${nonMedia.length} are non-media files or unsupported',
        );
      }
    }
    return files;
  }

  bool _shouldIgnore(String path) {
    final filePath = path;
    final rootPath = fs.projectRoot;
    return fs.ignoredDirs.any((dir) {
      final ignoredPath = p.join(rootPath, dir);
      return filePath.contains(ignoredPath);
    });
  }
}
