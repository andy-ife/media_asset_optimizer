import 'package:media_asset_optimizer/src/models/changed_size.dart';

/// Represents a file that may have been formerly optimized by the application.
///
/// Note that this class is not used to represent or encapsulate a file or path during regular application operations.
/// Its main use is to represent a (changed) file in the file list in `media_log.json`.
///
/// The `media_log.json` changelog file contains a list of [ChangedAsset.toJson]
class ChangedAsset {
  final String name;
  final String path;
  final String? outputPath;
  final ChangedHash fileHashChanged;
  final ChangedSize fileSizeChanged;
  final DateTime modifiedAt;
  final int? compressionQuality;
  final bool isCompressed;

  const ChangedAsset({
    required this.name,
    required this.path,
    required this.outputPath,
    required this.fileHashChanged,
    required this.fileSizeChanged,
    required this.modifiedAt,
    required this.compressionQuality,
    required this.isCompressed,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'path': path,
      if (outputPath != null) 'output_path': outputPath,
      'file_hash_changed': fileHashChanged.toJson(),
      'file_size_changed': fileSizeChanged.toJson(),
      'modified_at': modifiedAt.toIso8601String(),
      'compression_quality': compressionQuality ?? 80,
      'is_compressed': isCompressed,
    };
  }

  factory ChangedAsset.fromJson(Map<String, dynamic> json) {
    return ChangedAsset(
      name: json['name'],
      path: json['path'],
      outputPath: json['output_path'],
      fileHashChanged: ChangedHash.fromJson(json['file_hash_changed']),
      fileSizeChanged: ChangedSize.fromJson(json['file_size_changed']),
      modifiedAt: DateTime.parse(json['modified_at']),
      compressionQuality: json['compression_quality'],
      isCompressed: json['is_compressed'],
    );
  }

  factory ChangedAsset.empty() => ChangedAsset(
    name: '',
    path: '',
    outputPath: null,
    fileHashChanged: const ChangedHash(before: '', after: ''),
    fileSizeChanged: const ChangedSize(before: 0, after: 0),
    modifiedAt: DateTime.fromMillisecondsSinceEpoch(0),
    compressionQuality: null,
    isCompressed: false,
  );

  /// Creates a copy with the provided values replacing the current values.
  ///
  /// Nullable fields use callbacks so they can be explicitly cleared by
  /// returning `null`.
  ChangedAsset copyWith({
    String? name,
    String? path,
    String? Function()? outputPath,
    ChangedHash? fileHashChanged,
    ChangedSize? fileSizeChanged,
    DateTime? modifiedAt,
    int? Function()? compressionQuality,
    bool? isCompressed,
  }) {
    return ChangedAsset(
      name: name ?? this.name,
      path: path ?? this.path,
      outputPath: outputPath == null ? this.outputPath : outputPath(),
      fileHashChanged: fileHashChanged ?? this.fileHashChanged,
      fileSizeChanged: fileSizeChanged ?? this.fileSizeChanged,
      modifiedAt: modifiedAt ?? this.modifiedAt,
      compressionQuality:
          compressionQuality == null
              ? this.compressionQuality
              : compressionQuality(),
      isCompressed: isCompressed ?? this.isCompressed,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ChangedAsset &&
            name == other.name &&
            path == other.path &&
            outputPath == other.outputPath &&
            fileHashChanged == other.fileHashChanged &&
            fileSizeChanged == other.fileSizeChanged &&
            modifiedAt == other.modifiedAt &&
            compressionQuality == other.compressionQuality &&
            isCompressed == other.isCompressed;
  }

  @override
  int get hashCode => Object.hash(
    name,
    path,
    outputPath,
    fileHashChanged,
    fileSizeChanged,
    modifiedAt,
    compressionQuality,
    isCompressed,
  );
}
