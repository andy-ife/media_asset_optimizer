import 'package:media_asset_optimizer/src/exception/file_exception.dart';
import 'package:path/path.dart' as p;

enum AssetType { image, video, audio, unkown }

const imageExtensions = [
  '.jpg',
  '.jpeg',
  '.png',
  '.gif',
  '.webp',
  '.tif',
  '.tiff',
  '.bmp',
  '.ico',
];
const videoExtensions = ['.mp4', '.m4v', '.mov', '.3gp', '.3g2', '.webm'];
const audioExtensions = ['.m4a', '.mp3', '.ogg', '.opus', '.wav', '.aac'];

/// Represents the path to a project Asset.
///
/// This can be any kind of folder or file. `Asset` is our domain name.
class AssetPath {
  /// Absolute path to project root.
  late final String _projectRoot;

  /// Whether [absolute] is allowed to live outside [_projectRoot]
  late final bool _skipRelativeCheck;

  /// Absolute path.
  late final String absolute;

  /// Relative path.
  late final String relative;

  /// Create an [AssetPath] with [absolute], [relative], and [projectRoot] paths.
  ///
  /// This constructor performs standard operations for every path:
  /// - Normalizes separators
  /// - Handles same path passed as [absolute] and [relative]
  /// - If an absolute path is mistakenly passed as [relative], it is reassigned to [absolute] and vice-versa
  /// - Ensures that [absolute] and [relative] live within [projectRoot]
  /// - Lowercases extensions
  /// - Trims whitespace
  ///
  /// Notes:
  /// [projectRoot] MUST be an absolute path
  /// [relative] is relative to [projectRoot]
  /// [skipRelativeCheck] is used when we want to allow a path that may not be relative to [projectRoot] e.g ffmpeg binary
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
      if (!p.equals(normalizedProjectRoot, normalizedAbsolute) &&
          !p.isWithin(normalizedProjectRoot, normalizedAbsolute)) {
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

  AssetPath._empty() {
    _projectRoot = '';
    _skipRelativeCheck = true;
    absolute = '';
    relative = '';
  }

  /// Used to represent a null or empty AssetPath.
  factory AssetPath.empty() => AssetPath._empty();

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
  String toString() => 'AssetPath(absolute: $absolute, relative: $relative)';

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AssetPath &&
            absolute == other.absolute &&
            relative == other.relative;
  }

  @override
  int get hashCode => Object.hash(absolute, relative);

  static List<String> get allExtensions =>
      imageExtensions + videoExtensions + audioExtensions;

  bool isImage() =>
      imageExtensions.contains(p.extension(absolute, 2).toLowerCase());
  bool isVideo() =>
      videoExtensions.contains(p.extension(absolute, 2).toLowerCase());
  bool isAudio() =>
      audioExtensions.contains(p.extension(absolute, 2).toLowerCase());
  bool isMedia() => isImage() || isVideo() || isAudio();

  AssetType getAssetType() =>
      isImage()
          ? AssetType.image
          : isVideo()
          ? AssetType.video
          : isAudio()
          ? AssetType.audio
          : AssetType.unkown;

  /// Builds the final output file path using the output directory [outputDir].
  ///
  /// [relative] is simply appended to [outputDir]. e.g:
  /// - input = assets/logo.png
  /// - outputDir = assets/compressed
  /// - outputPath = assets/compressed/assets/logo.png
  AssetPath getResolvedOutputPath(AssetPath? outputDir) {
    if (outputDir == null) {
      return this;
    }
    final fullAssetPath = p.join(outputDir.absolute, relative);
    return AssetPath(
      absolute: fullAssetPath,
      relative: p.relative(fullAssetPath, from: _projectRoot),
      projectRoot: _projectRoot,
    );
  }

  static String extension(String path) => p.extension(path);
}

String _normalizePath(String path) {
  final trimmed = path.trim();
  return p.normalize(trimmed);
}
