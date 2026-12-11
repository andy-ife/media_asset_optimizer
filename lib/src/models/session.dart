import 'dart:convert';

import 'package:media_asset_optimizer/src/models/changed_size.dart';
import 'package:media_asset_optimizer/src/utils/extension.dart';

/// Represents one complete session/running of the application where at least one file was modified
class Session {
  final String command;
  final List<String> args;
  final ChangedSize bundleSize;
  final DateTime startedAt;
  final DateTime endedAt;
  final int totalFilesCompressed;
  final String projectVersion;
  final String mediaAssetOptimizerVersion;

  const Session({
    required this.command,
    required this.args,
    required this.bundleSize,
    required this.startedAt,
    required this.endedAt,
    required this.totalFilesCompressed,
    required this.projectVersion,
    required this.mediaAssetOptimizerVersion,
  });

  String toJson() {
    return jsonEncode({
      'media_asset_optimizer_version': mediaAssetOptimizerVersion,
      'command': command,
      'args': args,
      'bundle_size': bundleSize.toJson(),
      'started_at': startedAt.formatDate(showTime: true),
      'ended_at': endedAt.formatDate(showTime: true),
      'total_files_compressed': totalFilesCompressed,
      'project_version': projectVersion,
    });
  }

  factory Session.fromJson(String json) {
    final jsonMap = jsonDecode(json);
    return Session(
      command: jsonMap['command'],
      args: jsonMap['args'],
      bundleSize: ChangedSize.fromJson(jsonMap['bundle_size']),
      startedAt: jsonMap['started_at'],
      endedAt: jsonMap['ended_at'],
      totalFilesCompressed: jsonMap['total_files_compressed'],
      projectVersion: jsonMap['project_version'],
      mediaAssetOptimizerVersion: jsonMap['media_asset_optimizer_version'],
    );
  }
}
