import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:media_asset_optimizer/src/exception/file_exception.dart';
import 'package:path/path.dart' as p;

/// Simple wrapper around dart:io.
///
/// Contains information about the Dart process, current project and directories.
class FileSystemClient {
  /// Creates a [FileSystemClient].
  ///
  /// Throws a [ProjectRootNotFoundException] if the app is not started from a valid Dart/Flutter project directory.
  ///
  /// [ignoredDirs] is a list of folders to ignore during file system operations.
  FileSystemClient({List<String>? ignoredDirs})
    : ignoredDirs = ignoredDirs ?? ['test', 'build'] {
    _findProjectRoot();
  }

  /// Absolute path to project root.
  late final String projectRoot;

  /// Absolute path to pubspec file.
  late final String pubspecPath;

  final List<String> ignoredDirs; // folders to ignore during code search

  void _findProjectRoot() {
    var dir = currentDir;
    final pubspecPath = p.join(dir, 'pubspec.yaml');
    if (fileExists(pubspecPath)) {
      projectRoot = dir;
      this.pubspecPath = pubspecPath;
      return;
    }
    throw ProjectRootNotFoundException();
  }

  // ===========
  // Process
  // ===========
  FsProcessResult runProcess(String executable, List<String> args) {
    final result = Process.runSync(executable, args);
    return FsProcessResult(result.exitCode);
  }

  void exitApp(int code) {
    exit(code);
  }

  void cleanupOnAppExit({required Function onExit}) {
    ProcessSignal.sigint.watch().listen((signal) {
      onExit();
      exitApp(signal.signalNumber);
    });

    if (!Platform.isWindows) {
      ProcessSignal.sigterm.watch().listen((signal) {
        onExit();
        exitApp(signal.signalNumber);
      });
    }
  }

  void cleanup() {}

  // ===========
  // Platform
  // ===========

  bool get isWindows => Platform.isWindows;
  bool get isMacOS => Platform.isMacOS;
  bool get isLinux => Platform.isLinux;

  String readPubspec() {
    return readAsString(pubspecPath);
  }

  // ============
  // File
  // ============

  bool fileExists(String path) {
    return File(path).existsSync();
  }

  bool isFile(String path) {
    return fileExists(path) &&
        FileSystemEntity.typeSync(path) == FileSystemEntityType.file;
  }

  void createFile(String path) {
    return File(path).createSync(recursive: true);
  }

  String readAsString(String path) {
    return File(path).readAsStringSync();
  }

  Uint8List readAsBytes(String path) {
    return File(path).readAsBytesSync();
  }

  void writeAsBytes(String path, Uint8List bytes) {
    return File(path).writeAsBytesSync(bytes);
  }

  void writeAsString(String path, String content) {
    return File(path).writeAsStringSync(content);
  }

  int lengthSync(String path) {
    return File(path).lengthSync();
  }

  Future<int> length(String path) {
    return File(path).length();
  }

  Future<void> delete(String path) {
    return File(path).delete();
  }

  void deleteSync(String path) {
    return File(path).deleteSync(recursive: true);
  }

  DateTime lastModified(String path) {
    return File(path).lastModifiedSync();
  }

  String hash(String path) {
    final bytes = readAsBytes(path);
    return sha256.convert(bytes).toString();
  }

  // ============
  // Directory
  // ============

  bool directoryExists(String path) {
    return Directory(path).existsSync();
  }

  bool isDirectory(String path) {
    return directoryExists(path) &&
        FileSystemEntity.typeSync(path) == FileSystemEntityType.directory;
  }

  void createDir(String path) {
    return Directory(path).createSync(recursive: true);
  }

  String get currentDir => Directory.current.absolute.path;

  String getParentDir(String path) {
    return Directory(path).parent.path;
  }

  /// Recursively gets all files in a directory relative to project root.
  Set<String> getFilesRecursivelyRelative(String dirPath) {
    final files = <String>{};
    if (!directoryExists(dirPath)) return files;
    try {
      for (var entity in _listFilesSync(dirPath)) {
        if (isFile(entity)) {
          files.add(
            p.relative(entity, from: projectRoot).replaceAll('\\', '/'),
          );
        }
      }
    } catch (e) {
      throw UnexpectedFileException(message: e.toString());
    }
    return files;
  }

  Set<String> _listFilesSync(String path) {
    return Directory(path).listSync(recursive: true).map((e) => e.path).toSet();
  }
}

final class FsProcessResult {
  FsProcessResult(this.exitCode);
  int exitCode;
}
