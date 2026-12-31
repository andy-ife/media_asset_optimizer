import 'package:media_asset_optimizer/media_asset_optimizer.dart';
import 'package:media_asset_optimizer/src/utils/extension.dart';

/// Represents a file that may have been formerly optimized by the application.
///
/// Note that this class is not used to represent or encapsulate a file or path during regular application operations.
/// Its main use is to represent a (changed) file in the file list in `media_log.json`.
///
/// The `media_log.json` changelog file contains a list of [ChangedAsset.toJson].
class ChangedAsset {
  /// The basename of the asset (with extension).
  final String name;

  /// The relative path of the asset.
  final String relativePath;

  /// The relative output path of the asset.
  final String? outputPath;

  /// File hash before and after compression.
  final ChangedValue<String> fileHashChanged;

  /// File size before and after compression.
  final ChangedValue<int> fileSizeChanged;

  /// Last modified.
  final DateTime modifiedAt;

  /// Compression quality.
  final int? compressionQuality;

  /// Create a [ChangedAsset].
  const ChangedAsset({
    required this.name,
    required this.relativePath,
    required this.outputPath,
    required this.fileHashChanged,
    required this.fileSizeChanged,
    required this.modifiedAt,
    required this.compressionQuality,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'path': relativePath,
      if (outputPath != null) 'output_path': outputPath,
      'file_hash': fileHashChanged.toJson(),
      'file_size': {
        ...fileSizeChanged.toJson(),
        'before_str': fileSizeChanged.before.toStorageString(),
        'after_str': fileSizeChanged.after?.toStorageString(),
      },
      'modified_at': modifiedAt.toIso8601String(),
      'compression_quality': compressionQuality ?? 80,
    };
  }

  factory ChangedAsset.fromJson(Map<String, dynamic> json) {
    return ChangedAsset(
      name: json['name'],
      relativePath: json['path'],
      outputPath: json['output_path'],
      fileHashChanged: ChangedValue.fromJson(json['file_hash']),
      fileSizeChanged: ChangedValue.fromJson(json['file_size']),
      modifiedAt: DateTime.parse(json['modified_at']),
      compressionQuality: json['compression_quality'],
    );
  }

  factory ChangedAsset.empty() => ChangedAsset(
    name: '',
    relativePath: '',
    outputPath: null,
    fileHashChanged: const ChangedValue(before: '', after: ''),
    fileSizeChanged: const ChangedValue(before: 0, after: 0),
    modifiedAt: DateTime.fromMillisecondsSinceEpoch(0),
    compressionQuality: null,
  );

  @override
  String toString() =>
      'ChangedAsset(name: $name, relativePath: $relativePath, '
      'outputPath: $outputPath, fileHashChanged: $fileHashChanged, '
      'fileSizeChanged: $fileSizeChanged, modifiedAt: $modifiedAt, '
      'compressionQuality: $compressionQuality)';

  /// Creates a copy with the provided values replacing the current values.
  ///
  /// Nullable fields use callbacks so they can be explicitly cleared by
  /// returning `null`.
  ChangedAsset copyWith({
    String? name,
    String? path,
    String? Function()? outputPath,
    ChangedValue<String>? fileHashChanged,
    ChangedValue<int>? fileSizeChanged,
    DateTime? modifiedAt,
    int? Function()? compressionQuality,
  }) {
    return ChangedAsset(
      name: name ?? this.name,
      relativePath: path ?? relativePath,
      outputPath: outputPath == null ? this.outputPath : outputPath(),
      fileHashChanged: fileHashChanged ?? this.fileHashChanged,
      fileSizeChanged: fileSizeChanged ?? this.fileSizeChanged,
      modifiedAt: modifiedAt ?? this.modifiedAt,
      compressionQuality:
          compressionQuality == null
              ? this.compressionQuality
              : compressionQuality(),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ChangedAsset &&
            name == other.name &&
            relativePath == other.relativePath &&
            outputPath == other.outputPath &&
            fileHashChanged == other.fileHashChanged &&
            fileSizeChanged == other.fileSizeChanged &&
            modifiedAt == other.modifiedAt &&
            compressionQuality == other.compressionQuality;
  }

  @override
  int get hashCode => Object.hash(
    name,
    relativePath,
    outputPath,
    fileHashChanged,
    fileSizeChanged,
    modifiedAt,
    compressionQuality,
  );

  bool get isCompressed =>
      fileSizeChanged.after != null &&
      fileSizeChanged.after! < fileSizeChanged.before;
}
