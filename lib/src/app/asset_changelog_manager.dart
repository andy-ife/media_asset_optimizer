import 'dart:convert';

import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:media_asset_optimizer/src/models/changed_asset.dart';
import 'package:media_asset_optimizer/src/models/changed_size.dart';
import 'package:media_asset_optimizer/src/models/compression_result.dart';
import 'package:media_asset_optimizer/src/models/session.dart';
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

  /// Updates the map of 'before' file sizes. Call this during the single pass file size checks before compression
  void updateFileSizesBefore(MapEntry<String, int> entry) {
    _fileSizesBefore.addEntries([entry]);
  }

  AssetChangelogManager({
    required this.fs,
    required this.console,
    required this.session,
  }) {
    try {
      if (fs.fileExists(logFile)) {
        final json = fs.readAsString(logFile);
        final jsonMap = jsonDecode(json);
        changelogAssets = jsonMap['files'].map(ChangedAsset.fromJson);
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
        result.assetsForCompression
            .map(
              (path) => ChangedAsset(
                name: p.basename(path),
                path: path,
                outputPath:
                    result.outputPath == null
                        ? null
                        : p.join(result.outputPath!, path),
                hash: fs.hash(path),
                fileSize: ChangedSize(
                  before:
                      _fileSizesBefore[path] ??
                      fs.readAsBytes(path).lengthInBytes,
                  after: fs.readAsBytes(path).lengthInBytes,
                ),
                modifiedAt: DateTime.now(),
                compressionQuality: result.quality,
                isCompressed: true,
              ),
            )
            .toList();
    if (changelogAssets.isEmpty ||
        (result.force && result.assetsForCompression.length > 1)) {
      changelogAssets = newlyChangedAssets;
    } else {
      changelogAssets.addAll(newlyChangedAssets);
    }

    session = session.copyWith();

    final changelogJson =
        jsonEncode({
          'created_by': 'media_asset_optimizer',
          'description':
              'Created to track previously compressed assets so that they are not re-compressed on subsequent runs of the tool. You can tell the tool to ignore this file and compress all assets by using the `--force` flag',
          'session': session.toJson(),
          'files': changelogAssets.map((e) => e.toJson()),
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
        console.printError(e.toString());
        continue;
      }
    }

    return result;
  }

  ChangedAsset? _getChangedAssetOfMatchingNameAndPath(String file) {
    final changedAsset = changelogAssets.firstWhere(
      (asset) => asset.name == p.basename(file) && asset.path == file,
      orElse: () => ChangedAsset.empty(),
    );

    if (changedAsset == ChangedAsset.empty()) return null;
    return changedAsset;
  }

  bool _assetSizeAndModifiedAtAreUnchanged(
    ChangedAsset changedAsset,
    String curAsset,
  ) {
    final curSize = fs.readAsBytes(curAsset).lengthInBytes;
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
    fs.writeAsString(logFile, content.formatJson());
  }
}
