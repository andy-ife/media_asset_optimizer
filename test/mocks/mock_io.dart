import 'dart:typed_data';

import 'package:media_asset_optimizer/src/io/file/bindings/av_transcoder.dart';
import 'package:media_asset_optimizer/src/io/file/bindings/ffmpeg_transcoder.dart';
import 'package:media_asset_optimizer/src/io/file/bindings/media_core_transcoder.dart';
import 'package:media_asset_optimizer/src/io/file/bindings/mf_transcoder.dart';
import 'package:media_asset_optimizer/src/io/file/compression_client.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/models/asset_path.dart';
import 'package:mocktail/mocktail.dart';

import 'sample_data.dart';

class MockFileSystemClient extends Mock implements FileSystemClient {
  /// Every [MockFileSystemClient] stubs commonly used methods by default
  MockFileSystemClient() {
    _registerDefaultFsStubs(this);
  }
}

class MockCompressionClient extends Mock implements CompressionClient {
  MockCompressionClient() {
    _registerDefaultCompressionClientStubs(this);
  }
}

class MockConsole extends Mock implements Console {
  MockConsole() {
    _registerDefaultConsoleStubs(this);
  }
}

class MockAvTranscoder extends Mock implements AvTranscoder {}

class MockFfmpegTranscoder extends Mock implements FfmpegTranscoder {}

class MockMediaCoreTranscoder extends Mock implements MediaCoreTranscoder {}

class MockMfTranscoder extends Mock implements MfTranscoder {}

void _registerDefaultFsStubs(MockFileSystemClient fs) {
  registerFallbackValue(Uint8List(0));
  when(() => fs.isWindows).thenReturn(false);
  when(() => fs.isMacOS).thenReturn(false);
  when(() => fs.isLinux).thenReturn(true);
  when(() => fs.projectRoot).thenReturn(sampleProjectRoot);
  when(() => fs.currentDir).thenReturn(sampleProjectRoot);
  when(() => fs.ignoredDirs).thenReturn(sampleIgnoredDirs);
  when(() => fs.fileExists(any())).thenAnswer((_) => true);
  when(() => fs.lengthSync(any())).thenAnswer((_) => 20);
  when(() => fs.writeAsBytes(any(), any())).thenAnswer((_) {});
  when(
    () => fs.readAsBytes(any()),
  ).thenAnswer((_) => Uint8List.fromList([0, 0, 0]));
  when(() => fs.createFile(any())).thenAnswer((_) {});
  when(() => fs.deleteSync(any())).thenAnswer((_) {});
  when(() => fs.directoryExists(any())).thenAnswer((_) => true);
  when(() => fs.exitApp(any())).thenAnswer((_) {});
  when(() => fs.getFilesRecursivelyRelative(any())).thenAnswer((_) => {});
  when(() => fs.isDirectory(any())).thenReturn(false);
  when(() => fs.isFile(any())).thenReturn(false);
  when(
    () => fs.cleanupOnAppExit(onExit: any(named: 'onExit')),
  ).thenAnswer((_) {});
  when(() => fs.createDir(any())).thenAnswer((_) {});
  when(() => fs.runProcess(any(), any())).thenAnswer((_) => FsProcessResult(0));
  when(() => fs.hash(any())).thenAnswer((_) => '');
  when(
    () => fs.lastModified(any()),
  ).thenAnswer((_) => DateTime.fromMicrosecondsSinceEpoch(0));
}

void _registerDefaultCompressionClientStubs(MockCompressionClient client) {
  registerFallbackValue(AssetPath.empty());
  when(() => client.compressImage(any())).thenAnswer((_) => 20);
  when(() => client.compressVideoOrAudio(any())).thenAnswer((_) => 20);
  when(() => client.compressMedia(any())).thenAnswer((_) => 20);
  when(() => client.isCurrentlyUnsupported(any())).thenAnswer((_) => false);
  when(() => client.initialized).thenReturn(true);
}

void _registerDefaultConsoleStubs(MockConsole console) {
  when(() => console.initialized).thenReturn(true);
  when(() => console.printError(any())).thenAnswer((_) {});
  when(() => console.printInfo(any())).thenAnswer((_) {});
  when(() => console.printHeader(any())).thenAnswer((_) {});
  when(() => console.printHint(any())).thenAnswer((_) {});
  when(() => console.buildTree(any())).thenAnswer((_) => {});
  when(() => console.printWarning(any())).thenAnswer((_) {});
  when(() => console.resetConsole()).thenAnswer((_) {});
  when(
    () => console.printSelect(
      message: any(named: 'message'),
      optionsAndHints: any(named: 'optionsAndHints'),
    ),
  ).thenAnswer((_) => 0);
}

void stubPrintLoading<T>(MockConsole console) {
  when(
    () => console.printLoading<T>(
      message: any(named: 'message'),
      work: any(named: 'work'),
    ),
  ).thenAnswer((invocation) async {
    final work = invocation.namedArguments[#work] as T Function();
    return work();
  });
}
