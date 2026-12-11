import 'dart:convert';

import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:media_asset_optimizer/src/models/changed_asset.dart';
import 'package:media_asset_optimizer/src/models/changed_size.dart';
import 'package:media_asset_optimizer/src/models/compression_result.dart';
import 'package:media_asset_optimizer/src/models/session.dart';
import 'package:media_asset_optimizer/src/utils/asset_utils.dart';
import 'package:media_asset_optimizer/src/utils/extension.dart';
import 'package:path/path.dart' as p;

const logFile = 'media_log.json';

class AssetChangelogManager {
  final FileSystemClient fs;
  final Console console;
  Session session;

  /// List of files/assets from the [logFile]
  List<ChangedAsset> changelogAssets = [];

  /// Map of file paths to their 'before' size i.e size before compression
  final Map<String, int> _fileSizesBefore = {};

  /// A list of files that compressed successfully during the session
  final List<String> _filesCompressed = [];

  /// Updates the map of 'before' file sizes. Call this during the single pass file size checks before compression
  void updateFileSizesBefore(MapEntry<String, int> entry) {
    _fileSizesBefore.addEntries([entry]);
  }

  /// Updates the list of files that failed
  void updateFilesCompressed(String path) {
    _filesCompressed.add(path);
  }

  String get logPath => p.join(fs.projectRoot, logFile);

  AssetChangelogManager({
    required this.fs,
    required this.console,
    required this.session,
  }) {
    try {
      if (fs.fileExists(logPath)) {
        final json = fs.readAsString(logPath);
        final jsonMap = jsonDecode(json);
        changelogAssets = jsonMap['files'].map(ChangedAsset.fromJson).toList();
      }
    } catch (e) {
      console.printError(e.toString());
    }
  }

  void updateChangelog(CompressionResult result) {
    if (!result.hasCompressed) {
      return;
    }
    final newlyChangedAssets =
        result.assetsForCompression.map((path) {
          final resolvedPath = AssetUtils.getResolvedOutputPath(
            fs.projectRoot,
            result.outputPath,
            path,
          );
          return ChangedAsset(
            name: p.basename(path),
            path: path,
            outputPath: result.outputPath == null ? null : resolvedPath,
            hash: fs.hash(resolvedPath),
            fileSize: ChangedSize(
              before: _fileSizesBefore[path] ?? fs.lengthSync(path),
              after: fs.lengthSync(resolvedPath),
            ),
            modifiedAt: fs.lastModified(resolvedPath),
            compressionQuality: result.quality,
            isCompressed: _filesCompressed.contains(path),
          );
        }).toList();
    if (changelogAssets.isEmpty ||
        (result.force && result.cliMode == CliMode.compressAll)) {
      changelogAssets = newlyChangedAssets;
    } else {
      changelogAssets =
          changelogAssets.map((changelogAsset) {
            final newlyChanged = newlyChangedAssets.firstWhere(
              (e) => e.path == changelogAsset.path,
              orElse: () => ChangedAsset.empty(),
            );
            if (newlyChanged == ChangedAsset.empty()) {
              return changelogAsset;
            } else {
              newlyChangedAssets.remove(newlyChanged);
              return newlyChanged;
            }
          }).toList();
      // append the rest (these are new files)
      changelogAssets.addAll(newlyChangedAssets);
    }

    session = session.copyWith(
      endedAt: () => DateTime.now(),
      totalFilesCompressed: _filesCompressed.length,
    );

    final changelogJson =
        jsonEncode({
          'created_by': 'media_asset_optimizer',
          'description':
              'Created to track previously compressed assets so that they are not re-compressed on subsequent runs of the tool. You can tell the tool to ignore this file and compress all assets by using the `--force` flag',
          'session': session.toJson(),
          'files': changelogAssets.map((e) => e.toJson()).toList(),
        }).formatJson();

    _saveToLogFile(changelogJson);
  }

  Set<String> getUntrackedAssetsForCompression(Set<String> allAssets) {
    if (changelogAssets.isEmpty) {
      return allAssets;
    }

    final result = <String>{};

    for (var asset in allAssets) {
      try {
        // first check for name and path
        final changedAssetByPath = _getChangedAssetOfMatchingNameAndPath(asset);

        if (changedAssetByPath == null) {
          // check hashes
          final changedAssetByHash = _getChangedAssetOfMatchingHash(asset);
          if (changedAssetByHash == null) {
            result.add(asset);
          }
          continue;
        } else {
          // check was compressed
          if (!changedAssetByPath.isCompressed) {
            result.add(asset);
            continue;
          }
          // check for size and modified_at
          if (_assetSizeAndModifiedAtAreUnchanged(changedAssetByPath, asset)) {
            continue;
          } else {
            // last resort: check hash
            if (fs.hash(asset) != changedAssetByPath.hash) {
              result.add(asset);
            }
          }
        }
      } catch (e) {
        console.printError(
          'Error reading file hash for $asset: ${e.toString()}',
        );
        console.printError('Skipping...');
        continue;
      }
    }

    return result;
  }

  ChangedAsset? _getChangedAssetOfMatchingNameAndPath(String file) {
    final changedAsset = changelogAssets.firstWhere(
      (asset) =>
          asset.name == p.basename(file) &&
          (asset.path == file || asset.outputPath == file),
      orElse: () => ChangedAsset.empty(),
    );

    if (changedAsset == ChangedAsset.empty()) return null;
    return changedAsset;
  }

  bool _assetSizeAndModifiedAtAreUnchanged(
    ChangedAsset changedAsset,
    String curAsset,
  ) {
    final curSize = fs.lengthSync(curAsset);
    final curModifiedAt = fs.lastModified(curAsset);

    return changedAsset.fileSize.after == curSize &&
        curModifiedAt == changedAsset.modifiedAt;
  }

  ChangedAsset? _getChangedAssetOfMatchingHash(String file) {
    final curHash = fs.hash(file);

    final changedAsset = changelogAssets.firstWhere(
      (asset) => asset.hash == curHash,
      orElse: () => ChangedAsset.empty(),
    );

    if (changedAsset == ChangedAsset.empty()) return null;
    return changedAsset;
  }

  void _saveToLogFile(String content) {
    fs.writeAsString(logPath, content.formatJson());
  }
}
