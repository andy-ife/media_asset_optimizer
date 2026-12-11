import 'dart:convert';

import 'package:media_asset_optimizer/src/models/changed_size.dart';
import 'package:media_asset_optimizer/src/utils/extension.dart';

/// Represents a file that may have been formerly optimized by the application.
///
/// Note that this class is not used to represent a file during regular application operations.
/// Its main use is to represent a (changed) file in the file list in `media_log.json`.
///
/// The `media_log.json` changelog file contains a list of [ChangedFile.toJson]
class ChangedFile {
  final String name;
  final String path;
  final String? outputPath;
  final String hash;
  final ChangedSize fileSize;
  final DateTime modifiedAt;
  final DateTime createdAt;
  final int? compressionQuality;
  final bool isCompressed;

  const ChangedFile({
    required this.name,
    required this.path,
    required this.outputPath,
    required this.hash,
    required this.fileSize,
    required this.modifiedAt,
    required this.createdAt,
    required this.compressionQuality,
    required this.isCompressed,
  });

  String toJson() {
    return jsonEncode({
      'name': name,
      'path': path,
      'output_path': outputPath,
      'hash': hash,
      'size': fileSize.toJson(),
      'modified_at': modifiedAt.formatDate(showTime: true),
      'created_at': createdAt.formatDate(showTime: true),
      'compression_quality': compressionQuality,
      'is_compressed': isCompressed,
    });
  }

  factory ChangedFile.fromJson(String json) {
    final jsonMap = jsonDecode(json);
    return ChangedFile(
      name: jsonMap['name'],
      path: jsonMap['path'],
      outputPath: jsonMap['output_patu'],
      hash: jsonMap['hash'],
      fileSize: ChangedSize.fromJson(jsonMap['size']),
      modifiedAt: jsonMap['modified_at'],
      createdAt: jsonMap['created_at'],
      compressionQuality: jsonMap['compression_quality'],
      isCompressed: jsonMap['is_compressed'],
    );
  }
}
