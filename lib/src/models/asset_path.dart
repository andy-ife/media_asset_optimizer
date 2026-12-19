import 'dart:io';

import 'package:media_asset_optimizer/src/exception/file_exception.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:path/path.dart' as p;

/// Represents the path to a project Asset.
///
/// This can be any kind of folder or file. `Asset` is our domain name.
class AssetPath {
  /// Absolute path to project root
  late final String _projectRoot;

  /// Absolute path
  late final String absolute;

  /// Relative path
  late final String relative;

  /// Create an [AssetPath] with [absolute], [relative], and [projectRoot].
  ///
  ///
  /// This constructor performs standard operations for every path:
  /// - Normalizes separators
  /// - Handles same path passed as [absolute] and [relative]
  /// - If an absolute path is mistakenly passed as [relative], it is reassigned to [absolute] and vice-versa
  /// - Ensures that [absolute] and [relative] live within [projectRoot]
  /// - Lowercases extensions
  /// - Trims whitespace
  ///
  /// Note:
  /// [projectRoot] MUST be an absolute path
  /// [relative] is relative to [projectRoot]
  ///
  /// [skipRelativeCheck] is for special paths that may not be relative to [projectRoot] e.g ffmpeg binary
  AssetPath({
    required String projectRoot,
    required String relative,
    String? absolute,
    bool skipRelativeCheck = false,
  }) {
    absolute = absolute ?? p.join(projectRoot, relative);

    // lowercase ext
    final lowercasedAbsolute =
        '${p.withoutExtension(absolute.trim())}${p.extension(absolute.trim()).toLowerCase()}';
    final lowercasedRelative =
        '${p.withoutExtension(relative.trim())}${p.extension(relative.trim()).toLowerCase()}';
    final lowercasedProjectRoot =
        '${p.withoutExtension(projectRoot.trim())}${p.extension(projectRoot.trim().toLowerCase())}';

    // normalize
    var normalizedAbsolute = p.normalize(lowercasedAbsolute);
    var normalizedRelative = p.normalize(lowercasedRelative);
    var normalizedProjectRoot = p.normalize(lowercasedProjectRoot);

    _projectRoot = normalizedProjectRoot;

    if (!p.isAbsolute(projectRoot)) {
      throw FileSystemException('$projectRoot must be an absolute path');
    }

    if (!normalizedAbsolute.contains(normalizedRelative)) {
      throw FileSystemException('$absolute and $relative are different files');
    }

    if (normalizedRelative == normalizedAbsolute) {
      final (rel, abs) = _handleDuplicatePaths(
        normalizedRelative,
        normalizedAbsolute,
      );
      normalizedRelative = rel;
      normalizedAbsolute = abs;
    }

    if (p.isAbsolute(normalizedRelative)) {
      final (rel, abs) = _handleAbsPassedAsRelative(
        normalizedRelative,
        normalizedAbsolute,
      );
      normalizedRelative = rel;
      normalizedAbsolute = abs;
    }

    if (p.isRelative(normalizedAbsolute)) {
      final (rel, abs) = _handleRelativePassedAsAbs(
        normalizedRelative,
        normalizedAbsolute,
      );
      normalizedRelative = rel;
      normalizedAbsolute = abs;
    }

    if (!p.isAbsolute(normalizedAbsolute)) {
      throw NotAbsoluteException(absolute);
    }

    if (!p.isRelative(normalizedRelative)) {
      throw NotRelativeToProjectRootException(normalizedRelative);
    }

    if (!skipRelativeCheck) {
      if (!p.isWithin(normalizedProjectRoot, normalizedAbsolute)) {
        throw NotRelativeToProjectRootException(absolute);
      }

      if (!normalizedAbsolute.endsWith(normalizedRelative)) {
        throw NotRelativeToProjectRootException(relative);
      }
    }

    this.absolute = normalizedAbsolute;
    this.relative = normalizedRelative;
  }

  AssetPath copyWith({String? absolute, String? relative}) {
    return AssetPath(
      absolute: absolute ?? this.absolute,
      relative: relative ?? this.relative,
      projectRoot: _projectRoot,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AssetPath &&
            absolute == other.absolute &&
            relative == other.relative;
  }

  @override
  int get hashCode => Object.hash(absolute, relative);

  bool isFile(FileSystemClient fs) {
    return fs.isFile(absolute);
  }

  bool isDirectory(FileSystemClient fs) {
    return fs.isDirectory(absolute);
  }

  /// Input (relative, absolute)
  /// Returns (relative, absolute)
  (String, String) _handleDuplicatePaths(String path1, String path2) {
    assert(path1 == path2, 'paths are not duplicate');
    if (p.isAbsolute(path1)) {
      return (p.relative(path1, from: _projectRoot), path1);
    } else {
      return (path1, p.join(_projectRoot, path1));
    }
  }

  (String, String) _handleAbsPassedAsRelative(String path1, String path2) {
    // relative mistakenly holds an absolute path
    assert(
      p.isAbsolute(path1) || p.isAbsolute(path2),
      'at least one path should be absolute',
    );
    final abs = [path1, path2].firstWhere(
      (e) => p.isAbsolute(e) && p.isWithin(_projectRoot, e),
      orElse: () => '',
    );
    if (abs.isEmpty) {
      throw NotRelativeToProjectRootException('paths: $path1, $path2');
    }

    final rel = p.relative(abs, from: _projectRoot);

    return (abs, rel);
  }

  (String, String) _handleRelativePassedAsAbs(String path1, String path2) {
    // absolute mistakenly holds a relative path
    assert(
      p.isRelative(path1) || p.isRelative(path2),
      'at least one path should be relative',
    );
    final rel = [
      path1,
      path2,
    ].firstWhere((e) => p.isRelative(e), orElse: () => '');
    if (rel.isEmpty) {
      throw NotRelativeToProjectRootException('paths: $path1, $path2');
    }

    final abs = p.join(_projectRoot, rel);

    return (abs, rel);
  }

  static String get platformSeparator => p.separator;

  static String basename(String path) => p.basename(path);
}
