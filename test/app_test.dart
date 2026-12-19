import 'package:media_asset_optimizer/src/app.dart';
import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:media_asset_optimizer/src/exception/file_exception.dart';
import 'package:media_asset_optimizer/src/exception/transcoder_exception.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/models/asset_path.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'mocks/mock_io.dart';
import 'mocks/sample_data.dart';

void main() {
  group('App', () {
    // Non-media file keeps the runner from touching the real filesystem;
    const singleFile = 'notes.txt';
    final projectRoot = '/fake_project';

    final fs = MockFileSystemClient();
    final console = MockConsole();

    when(() => fs.projectRoot).thenReturn(projectRoot);
    when(() => fs.currentDir).thenReturn(projectRoot);
    stubPrintLoading<Set<AssetPath>>(console);

    test('throws if output path is a file instead of directory', () async {
      when(() => fs.isDirectory(any())).thenAnswer((_) => false);
      when(() => fs.isFile(any())).thenAnswer((_) => true);
      await App(
        fs: fs,
        console: console,
      ).start(['--single-file', singleFile, '-o', singleFile]);
      verify(
        () => console.printError(IsAFileException(singleFile).toString()),
      ).called(1);
    });

    test(
      'if not started from project root (e.g from a project subdir), we locate project root',
      () async {
        final fs = MockFileSystemClient();
        when(() => fs.currentDir).thenReturn('$projectRoot/a/random/path');
        when(() => fs.projectRoot).thenReturn(projectRoot);

        await App(fs: fs, console: console).start(['-a']);

        verify(
          () => console.printInfo('Changed project root to: /fake_project'),
        ).called(1);
        expect(fs.projectRoot, '/fake_project');
      },
    );

    test(
      'require a pubspec.yaml file in at least one dir in the path',
      () async {
        expect(
          () => NoPubspecFileSystem(projectRoot: projectRoot),
          throwsA(isA<ProjectRootNotFoundException>()),
        );
      },
    );

    test('when an output path is passed, it is created', () async {
      final fs = MockFileSystemClient();
      when(() => fs.isDirectory(any())).thenAnswer((_) => true);
      await App(fs: fs, console: console).start(['-o', singleFile]);
      verify(() => fs.createDir(p.normalize(singleFile))).called(1);
    });

    test(
      'when no project assets are found and no single file is passed, we exit',
      () async {
        final fs = MockFileSystemClient();
        when(() => fs.directoryExists(any())).thenAnswer((_) => false);
        when(() => fs.readPubspec()).thenAnswer((_) => validPubspecNoAssets);
        await App(fs: fs, console: console).start(['-a']);
        verify(
          () => fs.directoryExists(p.join(sampleProjectRoot, 'assets')),
        ).called(1);
        verify(
          () => console.printInfo('\nNo assets found in the project. Exiting.'),
        );
        verify(() => fs.exitApp(any())).called(greaterThanOrEqualTo(1));
      },
    );

    test('outputPath, if passed, must be relative to project root', () async {
      final fs = MockFileSystemClient();
      when(() => fs.isDirectory(any())).thenAnswer((_) => true);
      await App(
        fs: fs,
        console: console,
      ).start(['-o', '/path/not/contain/project/root', '-a']);
      verify(
        () => console.printError(
          NotRelativeToProjectRootException(
            p.normalize('/path/not/contain/project/root'),
          ).toString(),
        ),
      ).called(1);
    });

    test(
      'rejects output paths outside the project before creating them',
      () async {
        final fs = MockFileSystemClient();
        when(() => fs.isDirectory(any())).thenAnswer((_) => true);
        await App(fs: fs, console: console).start(['-o', '../outside', '-a']);
        verifyNever(() => fs.createDir(any()));
        verify(
          () => console.printError(
            NotRelativeToProjectRootException(
              p.normalize(p.join(sampleProjectRoot, '../outside')),
            ).toString(),
          ),
        ).called(1);
      },
    );

    test('if ffmpegPath is valid, it is used normally', () async {
      final fs = MockFileSystemClient();
      final cli = Cli(projectRoot: fs.projectRoot, console: console);
      final ffmpegPath = p.normalize('/usr/bin');
      when(() => fs.isDirectory(ffmpegPath)).thenAnswer((_) => true);
      when(() => fs.getFilesRecursivelyRelative(ffmpegPath)).thenAnswer(
        (_) => {'/usr/bin/ffmpeg', '/usr/bin/ffprobe', '/usr/bin/some_bin'},
      );

      await App(
        fs: fs,
        console: console,
        cli: cli,
      ).start(['-a', '--ffmpeg-path', ffmpegPath]);
      expect(
        p.normalize(cli.ffmpegPath!.absolute),
        p.normalize('$ffmpegPath/ffmpeg'),
      );
    });
    test(
      'if ffmpegPath is directory, ffmpeg must be found in it or its subdirs',
      () async {
        final fs = MockFileSystemClient();
        final ffmpegPath = p.normalize('/usr/bin');
        when(() => fs.isDirectory(ffmpegPath)).thenAnswer((_) => true);
        when(
          () => fs.getFilesRecursivelyRelative(ffmpegPath),
        ).thenAnswer((_) => {});
        await App(
          fs: fs,
          console: console,
        ).start(['-a', '--ffmpeg-path', ffmpegPath]);
        verify(
          () => console.printError(InvalidFfmpegPathException(null).toString()),
        ).called(1);
      },
    );

    test('if ffmpegPath is a file, it must be a valid ffmpeg binary', () async {
      final fs = MockFileSystemClient();
      final ffmpegPath = '/usr/bin/wrong_bin';
      when(() => fs.isDirectory(ffmpegPath)).thenAnswer((_) => false);
      when(() => fs.isFile(ffmpegPath)).thenAnswer((_) => true);
      await App(
        fs: fs,
        console: console,
      ).start(['-a', '--ffmpeg-path', ffmpegPath]);
      verify(
        () => console.printError(InvalidFfmpegPathException(null).toString()),
      ).called(1);
    });
  });
}

/// A fake file system that should throw ProjectRootNotFoundException when it calls super()
/// Meant to test that a valid pubspec.yaml project is required for the app to run
class NoPubspecFileSystem extends FileSystemClient {
  NoPubspecFileSystem({required String projectRoot})
    : _projectRoot = projectRoot,
      super(ignoredDirs: const ['test', 'build']);
  final String _projectRoot;

  @override
  String get projectRoot => _projectRoot;

  @override
  bool fileExists(String path) => false;

  /// we return the projectRoot here to simulate that we've reached the root of the file tree
  /// without finding pubspec.yaml
  @override
  String getParentDir(String path) => _projectRoot;
}
