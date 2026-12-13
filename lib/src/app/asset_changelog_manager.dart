import 'dart:convert';

import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:media_asset_optimizer/src/models/changed_asset.dart';
import 'package:media_asset_optimizer/src/models/compression_result.dart';
import 'package:media_asset_optimizer/src/models/session.dart';
import 'package:media_asset_optimizer/src/utils/extension.dart';
import 'package:path/path.dart' as p;

/// Source of truth for asset changelogs
const logFile = 'media_log.json';

/// Manages the asset changelog file [logFile] to track previously compressed assets and skip them
/// on subsequent runs to prevent recompression
class AssetChangelogManager {
  final FileSystemClient fs;
  final Console console;

  /// Metadata about the current running session of the app
  Session session;

  /// List of files/assets from the [logFile]
  List<ChangedAsset> changelogAssets = [];

  /// Full changelog file path
  String get logPath => p.join(fs.projectRoot, logFile);

  /// Creates an AssetChangelogManager with a [FileSystemClient], [Console], and [Session]
  AssetChangelogManager({
    required this.fs,
    required this.console,
    required this.session,
  }) {
    try {
      if (fs.fileExists(logPath)) {
        final json = fs.readAsString(logPath);
        final jsonMap = jsonDecode(json);
        changelogAssets =
            jsonMap['files']
                .map<ChangedAsset>((e) => ChangedAsset.fromJson(e))
                .toList();
        session.outputPaths = Session.fromJson(jsonMap['session']).outputPaths;
      }
    } catch (e) {
      console.printError(e.toString());
    }
  }

  /// Updates the changelog file [logFile] using [result] after a completed app [Session]
  void updateChangelog(CompressionResult result) {
    if (!result.hasCompressed) {
      return;
    }
    final newlyChangedAssets = result.assetsCompressedSuccessfully;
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
      totalFilesCompressed: newlyChangedAssets.length,
      outputPaths:
          result.outputPath == null
              ? null
              : [...session.outputPaths, result.outputPath!],
    );

    final changelogJson =
        jsonEncode({
          'created_by': 'media_asset_optimizer',
          'description':
              'Created to track previously compressed assets so that they are not re-compressed on subsequent runs. Ignore this file with `--force`',
          'session': session.toJson(),
          'files': changelogAssets.map((e) => e.toJson()).toList(),
        }).formatJson();

    _saveToLogFile(changelogJson);
  }

  /// Compares assets from the [logFile] with [allAssets] to prevent repeated compression
  ///
  /// Returns a set of assets that are cleared for compression
  /// (i.e they haven't been compressed before, or some metadata about them changed and now allows recompression)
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
            final curHash = fs.hash(asset);
            if (curHash != changedAssetByPath.fileHashChanged.before &&
                curHash != changedAssetByPath.fileHashChanged.after) {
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

    // Exclude assets that are located in output directories from previous runs
    final previousOutputDirs = session.outputPaths
        .map(p.normalize)
        .where((dir) => dir.isNotEmpty && dir != '.')
        .toList(growable: false);

    return result.where((asset) {
      final normalizedAsset = p.normalize(asset);
      return !previousOutputDirs.any(
        (outputDir) => p.isWithin(outputDir, normalizedAsset),
      );
    }).toSet();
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

    return (changedAsset.fileSizeChanged.before == curSize ||
            changedAsset.fileSizeChanged.after == curSize) &&
        curModifiedAt == changedAsset.modifiedAt;
  }

  ChangedAsset? _getChangedAssetOfMatchingHash(String file) {
    final curHash = fs.hash(file);

    final changedAsset = changelogAssets.firstWhere(
      (asset) =>
          asset.fileHashChanged.before == curHash ||
          asset.fileHashChanged.after == curHash,
      orElse: () => ChangedAsset.empty(),
    );

    if (changedAsset == ChangedAsset.empty()) return null;
    return changedAsset;
  }

  void _saveToLogFile(String content) {
    fs.writeAsString(logPath, content.formatJson());
  }
}
