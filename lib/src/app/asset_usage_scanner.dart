import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/exception/file_exception.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:media_asset_optimizer/src/models/asset_path.dart';
import 'package:media_asset_optimizer/src/utils/asset_utils.dart';

/// Scans the project for all assets - both media and non-media.
///
/// Checks the pubspec.yaml file, [_assetsDir], [_androidAssetsDir], and [_iosAssetsDir].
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

  /// Base Flutter assets dir
  AssetPath get _assetsDir =>
      AssetPath(projectRoot: fs.projectRoot, relative: 'assets');

  /// Android resources dir
  AssetPath get _androidAssetsDir => AssetPath(
    projectRoot: fs.projectRoot,
    relative: 'android/app/src/main/res',
  );

  /// iOS assets dir
  AssetPath get _iosAssetsDir => AssetPath(
    projectRoot: fs.projectRoot,
    relative: 'ios/Runner/Assets/Assets.xcassets',
  );

  /// All assets
  List<AssetPath> get allAssetsDirs => [
    _assetsDir,
    _androidAssetsDir,
    _iosAssetsDir,
  ];

  final pubspecNameRegex = RegExp(r'^\s*name:\s*([a-z0-9_]+)', multiLine: true);
  final pubspecEnvironmentRegex = RegExp(
    r'^\s*environment:\s*\n(?:[ \t]+.+\n?)*',
    multiLine: true,
  );

  /// Scans the entire project for all assets, including non-media. Excludes hidden and ignored dirs.
  Future<Set<AssetPath>> getAllAssets() {
    return console.printLoading<Set<AssetPath>>(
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
  Set<AssetPath> getFlutterAssets() {
    return findAllAssetsInDirectory(_assetsDir);
  }

  /// Scans the Android resources folder
  Set<AssetPath> getAndroidAssets() {
    return findAllAssetsInDirectory(_androidAssetsDir);
  }

  /// Scans the iOS assets folder
  Set<AssetPath> getIosAssets() {
    return findAllAssetsInDirectory(_iosAssetsDir);
  }

  /// Retrieves assets declared in the pubspec.yaml file
  Set<AssetPath> getPubspecAssets() {
    return extractPubspecAssets();
  }

  // ===============
  // Helpers
  // ==============

  /// Returns the list of assets from the assets section if present in pubspec.yaml
  Set<AssetPath> extractPubspecAssets() {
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
    final assets = <AssetPath>{};
    for (var declaration in assetLines) {
      if (fs.isDirectory(declaration)) {
        assets.addAll(
          fs.getFilesRecursivelyRelative(declaration).map((file) {
            return AssetPath(projectRoot: fs.projectRoot, relative: file);
          }),
        );
      } else {
        // if declaration is not relative, [AssetPath] handles it for us
        assets.add(
          AssetPath(projectRoot: fs.projectRoot, relative: declaration),
        );
      }
    }
    return assets;
  }

  /// Find all [AssetPath] in a directory.
  ///
  /// Excludes hidden files
  Set<AssetPath> findAllAssetsInDirectory(AssetPath dir) {
    final files = <AssetPath>{};
    if (!fs.directoryExists(dir.absolute)) {
      return files;
    }
    for (var entity in fs.getFilesRecursivelyRelative(dir.absolute)) {
      if (_shouldIgnore(dir.absolute) || _shouldIgnore(dir.relative)) continue;
      try {
        if (fs.isFile(entity)) {
          // exclude hidden
          if (!AssetPath.basename(entity).startsWith('.')) {
            files.add(AssetPath(projectRoot: fs.projectRoot, relative: entity));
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
        '\nFound ${files.length} files in ${dir.relative}${AssetPath.platformSeparator}',
      );
      final nonMedia = files.where((e) => !AssetUtils.isMedia(e.absolute));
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
      final ignoredPath = '$rootPath${AssetPath.platformSeparator}$dir';
      return filePath.contains(ignoredPath);
    });
  }
}
