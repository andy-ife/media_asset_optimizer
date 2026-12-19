import 'package:media_asset_optimizer/src/exception/file_exception.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:path/path.dart' as p;

/// Represents the path to a project Asset.
///
/// This can be any kind of folder or file. `Asset` is our domain name.
class AssetPath {
  /// Absolute path to project root
  late final String _projectRoot;

  /// Whether [absolute] is allowed to live outside [_projectRoot]
  late final bool _skipRelativeCheck;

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
    final normalizedProjectRoot = _normalizePath(projectRoot);
    if (!p.isAbsolute(normalizedProjectRoot)) {
      throw NotAbsoluteException(projectRoot);
    }

    _projectRoot = normalizedProjectRoot;
    _skipRelativeCheck = skipRelativeCheck;

    var normalizedAbsolute = _normalizePath(
      absolute ?? p.join(normalizedProjectRoot, relative),
    );
    var normalizedRelative = _normalizePath(relative);

    if (p.isAbsolute(normalizedRelative)) {
      // [relative] mistakenly holds an absolute path
      normalizedAbsolute = normalizedRelative;
      normalizedRelative = p.normalize(
        p.relative(normalizedAbsolute, from: normalizedProjectRoot),
      );
    } else if (!p.isAbsolute(normalizedAbsolute)) {
      // [absolute] mistakenly holds a relative path
      normalizedAbsolute = p.normalize(
        p.join(normalizedProjectRoot, normalizedRelative),
      );
    }

    if (!p.isAbsolute(normalizedAbsolute)) {
      throw NotAbsoluteException(normalizedAbsolute);
    }

    if (!skipRelativeCheck) {
      if (!p.isWithin(normalizedProjectRoot, normalizedAbsolute)) {
        throw NotRelativeToProjectRootException(normalizedAbsolute);
      }

      final expectedRelative = p.normalize(
        p.relative(normalizedAbsolute, from: normalizedProjectRoot),
      );
      if (!p.equals(expectedRelative, normalizedRelative)) {
        throw NotRelativeToProjectRootException(relative);
      }
    }

    this.absolute = normalizedAbsolute;
    this.relative = normalizedRelative;
  }

  AssetPath copyWith({String? absolute, String? relative}) {
    if (absolute != null && relative == null) {
      return AssetPath(
        projectRoot: _projectRoot,
        relative: absolute,
        skipRelativeCheck: _skipRelativeCheck,
      );
    }

    return AssetPath(
      projectRoot: _projectRoot,
      relative: relative ?? this.relative,
      absolute: absolute ?? (relative == null ? this.absolute : null),
      skipRelativeCheck: _skipRelativeCheck,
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

  // path Helpers

  static String get platformSeparator => p.separator;

  static String basename(String path) => p.basename(path);

  static String extension(String path) => p.extension(path);

  static bool isWithin(String parent, String child) =>
      p.isWithin(parent, child);
}

String _normalizePath(String path) {
  final trimmed = path.trim();
  final extension = p.extension(trimmed).toLowerCase();
  return p.normalize('${p.withoutExtension(trimmed)}$extension');
}
