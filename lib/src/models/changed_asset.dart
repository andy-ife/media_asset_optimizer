import 'dart:convert';

import 'package:media_asset_optimizer/src/models/changed_size.dart';
import 'package:media_asset_optimizer/src/utils/extension.dart';

/// Represents a file that may have been formerly optimized by the application.
///
/// Note that this class is not used to represent a file during regular application operations.
/// Its main use is to represent a (changed) file in the file list in `media_log.json`.
///
/// The `media_log.json` changelog file contains a list of [ChangedAsset.toJson]
class ChangedAsset {
  final String name;
  final String path;
  final String? outputPath;
  final String hash;
  final ChangedSize fileSize;
  final DateTime modifiedAt;
  final int? compressionQuality;
  final bool isCompressed;

  const ChangedAsset({
    required this.name,
    required this.path,
    required this.outputPath,
    required this.hash,
    required this.fileSize,
    required this.modifiedAt,
    required this.compressionQuality,
    required this.isCompressed,
  });

  String toJson() {
    return jsonEncode({
      'name': name,
      'path': path,
      if (outputPath != null) 'output_path': outputPath,
      'hash': hash,
      'size': fileSize.toJson(),
      'modified_at': modifiedAt.formatDate(showTime: true),
      'compression_quality': compressionQuality ?? 80,
      'is_compressed': isCompressed,
    });
  }

  factory ChangedAsset.fromJson(String json) {
    final jsonMap = jsonDecode(json);
    return ChangedAsset(
      name: jsonMap['name'],
      path: jsonMap['path'],
      outputPath: jsonMap['output_patu'],
      hash: jsonMap['hash'],
      fileSize: ChangedSize.fromJson(jsonMap['size']),
      modifiedAt: jsonMap['modified_at'],
      compressionQuality: jsonMap['compression_quality'],
      isCompressed: jsonMap['is_compressed'],
    );
  }

  factory ChangedAsset.empty() => ChangedAsset(
    name: '',
    path: '',
    outputPath: null,
    hash: '',
    fileSize: const ChangedSize(before: 0, after: 0),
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
    String? hash,
    ChangedSize? fileSize,
    DateTime? modifiedAt,
    int? Function()? compressionQuality,
    bool? isCompressed,
  }) {
    return ChangedAsset(
      name: name ?? this.name,
      path: path ?? this.path,
      outputPath: outputPath == null ? this.outputPath : outputPath(),
      hash: hash ?? this.hash,
      fileSize: fileSize ?? this.fileSize,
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
            hash == other.hash &&
            fileSize.before == other.fileSize.before &&
            fileSize.after == other.fileSize.after &&
            modifiedAt == other.modifiedAt &&
            compressionQuality == other.compressionQuality &&
            isCompressed == other.isCompressed;
  }

  @override
  int get hashCode => Object.hash(
    name,
    path,
    outputPath,
    hash,
    fileSize.before,
    fileSize.after,
    modifiedAt,
    compressionQuality,
    isCompressed,
  );
}
