import 'dart:io';
import 'dart:isolate';

import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:media_asset_optimizer/src/models/changed_value.dart';
import 'package:path/path.dart' as p;

const _packageName = 'media_asset_optimizer';
final _pubspecVersionRegex = RegExp(
  r'^\s*version:\s*([^\s#]+)',
  multiLine: true,
);

/// Represents a complete or running session of the application where at least one file is modified.
class Session {
  /// The command that started the session.
  final String command;

  /// Cli args list.
  final List<String> args;

  /// Release bundle size before and after compression.
  final ChangedValue<int>? bundleSize;

  /// Session start.
  final DateTime startedAt;

  /// Session end.
  final DateTime? endedAt;

  /// How many files were compressed in the session.
  final int totalFilesCompressed;

  /// Whether this session was run in `force` mode.
  ///
  /// Force mode makes the app ignore media_log.json, and compress everything (except previous output dirs).
  final bool force;

  /// Cli mode for the session.
  final CliMode mode;

  /// List of relative output paths for past and current sessions.
  ///
  /// Contents of these folders are ignored unless the --force flag is used.
  List<String> outputPaths;

  /// Project version where the package was used.
  late final String projectVersion;

  /// Package version.
  late final String mediaAssetOptimizerVersion;

  /// Create a session.
  Session({
    required this.command,
    required this.args,
    required this.bundleSize,
    required this.startedAt,
    required this.endedAt,
    required this.outputPaths,
    required this.totalFilesCompressed,
    required this.force,
    required this.mode,
  });

  /// Use this to initialize the Session.
  ///
  /// Locates the running Dart package and gets the version as well as the project version.
  Future<Session> init() async {
    projectVersion = _readVersionFromPubspec(
      p.join(Directory.current.path, 'pubspec.yaml'),
    );
    mediaAssetOptimizerVersion = await _readRunningPackageVersion();
    return this;
  }

  @override
  String toString() =>
      'Session(command: $command, args: $args, bundleSize: $bundleSize, '
      'startedAt: $startedAt, endedAt: $endedAt, '
      'totalFilesCompressed: $totalFilesCompressed, force: $force, '
      'mode: $mode, outputPaths: $outputPaths)';

  Map<String, dynamic> toJson() {
    return {
      'media_asset_optimizer_version': mediaAssetOptimizerVersion,
      'command': command,
      'args': args,
      if (bundleSize != null) 'bundle_size': bundleSize?.toJson(),
      'started_at': startedAt.toIso8601String(),
      if (endedAt != null) 'ended_at': endedAt?.toIso8601String(),
      'output_paths': outputPaths,
      'force': force,
      'mode': mode.name,
      'total_files_compressed': totalFilesCompressed,
      'project_version': projectVersion,
    };
  }

  factory Session.fromJson(Map<String, dynamic> json) {
    final session = Session(
      command: json['command'],
      args: json['args'].map<String>((e) => e.toString()).toList(),
      bundleSize:
          json['bundle_size'] == null
              ? null
              : ChangedValue.fromJson(json['bundle_size']),
      startedAt: DateTime.parse(json['started_at']),
      endedAt:
          json['ended_at'] == null ? null : DateTime.parse(json['ended_at']),
      totalFilesCompressed: json['total_files_compressed'],
      outputPaths:
          json['output_paths'].map<String>((e) => e.toString()).toList(),
      force: json['force'] as bool,
      mode: CliMode.values.firstWhere((e) => e.name == json['mode'].toString()),
    );
    session.projectVersion = json['project_version'];
    session.mediaAssetOptimizerVersion = json['media_asset_optimizer_version'];
    return session;
  }

  /// Creates a copy with the provided values replacing the current values.
  ///
  /// Nullable fields use callbacks so they can be explicitly cleared by
  /// returning `null`.
  Session copyWith({
    String? command,
    List<String>? args,
    ChangedValue<int>? Function()? bundleSize,
    DateTime? startedAt,
    DateTime? Function()? endedAt,
    int? totalFilesCompressed,
    String? projectVersion,
    String? mediaAssetOptimizerVersion,
    List<String>? outputPaths,
    bool? force,
    CliMode? mode,
  }) {
    final copy = Session(
      command: command ?? this.command,
      args: args ?? this.args,
      bundleSize: bundleSize == null ? this.bundleSize : bundleSize(),
      startedAt: startedAt ?? this.startedAt,
      endedAt: endedAt == null ? this.endedAt : endedAt(),
      totalFilesCompressed: totalFilesCompressed ?? this.totalFilesCompressed,
      outputPaths: outputPaths ?? this.outputPaths,
      force: force ?? this.force,
      mode: mode ?? this.mode,
    );
    copy.projectVersion = projectVersion ?? this.projectVersion;
    copy.mediaAssetOptimizerVersion =
        mediaAssetOptimizerVersion ?? this.mediaAssetOptimizerVersion;
    return copy;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Session &&
            command == other.command &&
            _listEquals(args, other.args) &&
            bundleSize?.before == other.bundleSize?.before &&
            bundleSize?.after == other.bundleSize?.after &&
            startedAt == other.startedAt &&
            endedAt == other.endedAt &&
            totalFilesCompressed == other.totalFilesCompressed &&
            _listEquals(outputPaths, other.outputPaths) &&
            force == other.force &&
            mode == other.mode &&
            projectVersion == other.projectVersion &&
            mediaAssetOptimizerVersion == other.mediaAssetOptimizerVersion;
  }

  @override
  int get hashCode => Object.hash(
    command,
    Object.hashAll(args),
    bundleSize == null
        ? null
        : Object.hash(bundleSize!.before, bundleSize!.after),
    startedAt,
    endedAt,
    totalFilesCompressed,
    outputPaths,
    force,
    mode,
    projectVersion,
    mediaAssetOptimizerVersion,
  );
}

bool _listEquals(List<String> first, List<String> second) {
  if (identical(first, second)) return true;
  if (first.length != second.length) return false;
  for (var i = 0; i < first.length; i++) {
    if (first[i] != second[i]) return false;
  }
  return true;
}

String _readVersionFromPubspec(String path) {
  try {
    final content = File(path).readAsStringSync();
    final match = _pubspecVersionRegex.firstMatch(content);
    return match?.group(1)?.replaceAll(RegExp(r'''^["']|["']$'''), '') ??
        'unknown';
  } on FileSystemException {
    return 'unknown';
  }
}

Future<String> _readRunningPackageVersion() async {
  final uri = await Isolate.resolvePackageUri(
    Uri.parse('package:$_packageName/$_packageName.dart'),
  );
  if (uri == null || !uri.isScheme('file')) return 'unknown';

  // Package root is the parent of the package's 'lib' directory.
  final packageRoot = p.dirname(p.dirname(uri.toFilePath()));
  return _readVersionFromPubspec(p.join(packageRoot, 'pubspec.yaml'));
}
