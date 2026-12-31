import 'dart:convert';

import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:media_asset_optimizer/src/models/asset_path.dart';
import 'package:media_asset_optimizer/src/models/changed_asset.dart';
import 'package:media_asset_optimizer/src/models/compression_result.dart';
import 'package:media_asset_optimizer/src/models/session.dart';
import 'package:media_asset_optimizer/src/utils/extension.dart';
import 'package:path/path.dart' as p;

/// Source of truth for asset changelogs.
const logFile = 'media_log.json';

/// Manages the asset changelog file [logFile] to track previously compressed assets and skip them
/// on subsequent runs to prevent recompression.
class AssetChangelogManager {
  final FileSystemClient fs;
  final Console console;

  /// Metadata about the current running session of the app.
  Session session;

  /// List of files/assets from the [logFile].
  List<ChangedAsset> _changelogAssets = [];

  /// Full changelog file path.
  AssetPath get _logPath =>
      AssetPath(projectRoot: fs.projectRoot, relative: logFile);

  /// Creates an AssetChangelogManager with a [FileSystemClient], [Console], and [Session].
  AssetChangelogManager({
    required this.fs,
    required this.console,
    required this.session,
  }) {
    try {
      if (fs.fileExists(_logPath.absolute)) {
        final json = fs.readAsString(_logPath.absolute);
        final jsonMap = jsonDecode(json);
        _changelogAssets =
            jsonMap['files']
                .map<ChangedAsset>((e) => ChangedAsset.fromJson(e))
                .toList();
        session.outputPaths = Session.fromJson(jsonMap['session']).outputPaths;
      }
    } catch (e) {
      console.printWarning(
        'Invalid $logFile contents: $e\n'
        'Defaulting to --force. All assets will be compressed.',
      );
      _changelogAssets = [];
      session = session.copyWith(force: true);
    }
  }

  /// Updates the changelog file [logFile] with a SINGLE file.
  ///
  /// Users may cancel the running app any time, so we must update the changelog file continuosly throughout the app session.
  /// We pass this to the [AssetCompressor] as a callback.
  ///
  /// Takes the just compressed [asset] and the [totalCompressed] successfully assets from the session so far.
  void updateChangelogSingleFile(ChangedAsset asset, int totalCompressed) {
    if (_changelogAssets.isEmpty) {
      _changelogAssets.add(asset);
    } else {
      _changelogAssets =
          _changelogAssets.map((changelogAsset) {
            if (asset.relativePath == changelogAsset.relativePath) {
              return asset;
            } else {
              return changelogAsset;
            }
          }).toList();

      if (!_changelogAssets
          .map((e) => e.relativePath)
          .contains(asset.relativePath)) {
        _changelogAssets.add(asset);
      }
    }

    session = session.copyWith(
      endedAt: () => DateTime.now(),
      totalFilesCompressed: totalCompressed,
    );

    final changelogJson =
        jsonEncode({
          'WARN': 'LAST SESSION DID NOT END PROPERLY!!!',
          'created_by': 'media_asset_optimizer',
          'description':
              'Created to track previously compressed assets and prevent recompression on subsequent runs. You can delete this file or ignore it with `--force`',
          'last_session': session.toJson(),
          'files': _changelogAssets.map((e) => e.toJson()).toList(),
        }).formatJson();

    _saveToLogFile(changelogJson);
  }

  /// Updates the changelog file [logFile] using [result] after a completed app [Session].
  ///
  /// Call this at the end of a complete non-user-cancelled session.
  void updateChangelog(CompressionResult result) {
    if (!result.hasCompressed) {
      return;
    }
    final newlyChangedAssets = List.of(result.assetsCompressedSuccessfully);
    final totalCompressed = newlyChangedAssets.length;
    if (_changelogAssets.isEmpty ||
        (session.force && session.mode == CliMode.compressAll)) {
      _changelogAssets = newlyChangedAssets;
    } else {
      _changelogAssets =
          _changelogAssets.map((changelogAsset) {
            final newlyChanged = newlyChangedAssets.firstWhere(
              (e) => e.relativePath == changelogAsset.relativePath,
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
      _changelogAssets.addAll(newlyChangedAssets);
    }

    final outputPaths =
        {
          ...session.outputPaths,
          if (result.outputPath != null) result.outputPath!.relative,
        }.toList();

    session = session.copyWith(
      endedAt: () => DateTime.now(),
      totalFilesCompressed: totalCompressed,
      outputPaths: outputPaths,
    );

    final changelogJson =
        jsonEncode({
          'created_by': 'media_asset_optimizer',
          'description':
              'Created to track previously compressed assets and prevent recompression on subsequent runs. You can delete this file or ignore it with `--force`',
          'last_session': session.toJson(),
          'files': _changelogAssets.map((e) => e.toJson()).toList(),
        }).formatJson();

    _saveToLogFile(changelogJson);
  }

  /// Compares assets from the [logFile] with [allAssets] to prevent repeated compression.
  ///
  /// Returns a set of assets that are cleared for compression
  /// (i.e they haven't been compressed before, or some metadata about them changed and now allows recompression).
  Set<AssetPath> getUntrackedAssetsForCompression(Set<AssetPath> allAssets) {
    final result = <AssetPath>{};

    // Only filter the assets if we're not in force mode, and changelog actually has assets to filter against.
    if (!session.force && _changelogAssets.isNotEmpty) {
      for (var asset in allAssets) {
        try {
          // first check for name and path
          final changedAssetByPath = _getChangedAssetOfMatchingNameAndPath(
            asset,
          );

          if (changedAssetByPath == null) {
            // check hashes
            final changedAssetByHash = _getChangedAssetOfMatchingHash(
              asset.absolute,
            );
            if (changedAssetByHash == null) {
              result.add(asset);
            }
            continue;
          } else {
            // check for size and modified_at
            if (_assetSizeAndModifiedAtAreUnchanged(
              changedAssetByPath,
              asset,
            )) {
              continue;
            } else {
              // last resort: check hash
              final curHash = fs.hash(asset.absolute);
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
    } else {
      result.addAll(allAssets);
    }

    // Exclude assets that are located in output directories from previous runs.
    // This is done even in --force mode or when changelog list is empty.
    final previousOutputDirs = session.outputPaths
        .where((dir) => dir.isNotEmpty && dir != '.')
        .map((dir) => AssetPath(projectRoot: fs.projectRoot, relative: dir))
        .toList(growable: false);

    return result.where((asset) {
      return !previousOutputDirs.any(
        (outputDir) => p.isWithin(outputDir.absolute, asset.absolute),
      );
    }).toSet();
  }

  ChangedAsset? _getChangedAssetOfMatchingNameAndPath(AssetPath asset) {
    final changedAsset = _changelogAssets.firstWhere(
      (cur) =>
          cur.name == p.basename(asset.absolute) &&
          (cur.relativePath == asset.relative ||
              cur.outputPath == asset.relative),
      orElse: () => ChangedAsset.empty(),
    );

    if (changedAsset == ChangedAsset.empty()) return null;
    return changedAsset;
  }

  bool _assetSizeAndModifiedAtAreUnchanged(
    ChangedAsset changedAsset,
    AssetPath curAsset,
  ) {
    final curSize = fs.lengthSync(curAsset.absolute);
    final curModifiedAt = fs.lastModified(curAsset.absolute);

    return (changedAsset.fileSizeChanged.before == curSize ||
            changedAsset.fileSizeChanged.after == curSize) &&
        curModifiedAt == changedAsset.modifiedAt;
  }

  ChangedAsset? _getChangedAssetOfMatchingHash(String file) {
    final curHash = fs.hash(file);

    final changedAsset = _changelogAssets.firstWhere(
      (asset) =>
          asset.fileHashChanged.before == curHash ||
          asset.fileHashChanged.after == curHash,
      orElse: () => ChangedAsset.empty(),
    );

    if (changedAsset == ChangedAsset.empty()) return null;
    return changedAsset;
  }

  void _saveToLogFile(String content) {
    fs.writeAsString(_logPath.absolute, content.formatJson());
  }
}
