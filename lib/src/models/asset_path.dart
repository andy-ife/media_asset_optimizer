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
  /// This constructor performs standard operations for every path:
  /// - Normalizes separators
  /// - Ensures that [absolute] and [relative] live within [projectRoot]
  /// - Lowercases extensions
  /// - Trims whitespace
  AssetPath({
    required String absolute,
    required String relative,
    required String projectRoot,
  }) {
    final lowercasedAbsolute =
        '${p.withoutExtension(absolute.trim())}${p.extension(absolute.trim()).toLowerCase()}';
    final lowercasedRelative =
        '${p.withoutExtension(relative.trim())}${p.extension(relative.trim()).toLowerCase()}';
    final lowercasedProjectRoot =
        '${p.withoutExtension(projectRoot.trim())}${p.extension(projectRoot.trim().toLowerCase())}';

    final normalizedAbsolute = p.normalize(lowercasedAbsolute);
    final normalizedRelative = p.normalize(lowercasedRelative);
    final normalizedProjectRoot = p.normalize(lowercasedProjectRoot);

    if (!p.isAbsolute(normalizedAbsolute)) {
      throw NotAbsoluteException(absolute);
    }

    if (!p.isWithin(normalizedProjectRoot, normalizedAbsolute)) {
      throw NotRelativeToProjectRootException(absolute);
    }

    if (!p.isWithin(normalizedProjectRoot, normalizedRelative)) {
      throw NotRelativeToProjectRootException(relative);
    }

    _projectRoot = normalizedProjectRoot;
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
}
