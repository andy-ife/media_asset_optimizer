import 'package:media_asset_optimizer/src/app/cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../mocks/mock_io.dart';
import '../mocks/sample_data.dart';

void main() {
  group('Cli', () {
    final mockConsole = MockConsole();
    test('parses quality with --all', () {
      final cli = Cli(projectRoot: sampleProjectRoot, console: mockConsole);

      expect(cli.start(['--all', '--quality', '75']), CliMode.compressAll);
      expect(cli.quality, 75);
    });

    test('parses the short quality flag', () {
      final cli = Cli(projectRoot: sampleProjectRoot, console: mockConsole);

      expect(cli.start(['-a', '-q', '25']), CliMode.compressAll);
      expect(cli.quality, 25);
    });

    test('keeps quality null when not provided', () {
      final cli = Cli(projectRoot: sampleProjectRoot, console: mockConsole);

      expect(cli.start(['--all']), CliMode.compressAll);
      expect(cli.quality, isNull);
    });

    test('parses a single file', () {
      final cli = Cli(projectRoot: sampleProjectRoot, console: mockConsole);

      expect(
        cli.start([
          '--single-file',
          'assets/logo.png', // Windows: assume user used wrong path separator
        ]),
        CliMode.compressFile,
      );
      expect(cli.singleFile?.relative, sampleAsset('assets/logo.png').relative);
      expect(cli.singleFile?.absolute, sampleAsset('assets/logo.png').absolute);
    });

    test('parses the short single file flag', () {
      final cli = Cli(projectRoot: sampleProjectRoot, console: mockConsole);

      expect(cli.start(['-f', 'assets/logo.png']), CliMode.compressFile);
      expect(cli.singleFile?.relative, sampleAsset('assets/logo.png').relative);
      expect(cli.singleFile?.absolute, sampleAsset('assets/logo.png').absolute);
    });

    test('rejects quality outside 1-100', () {
      for (final quality in ['0', '101', 'high']) {
        final cli = Cli(projectRoot: sampleProjectRoot, console: mockConsole);
        expect(cli.start(['--all', '--quality', quality]), CliMode.none);
      }
    });

    test('does not launch the tutorial for --select', () {
      expect(
        Cli(
          projectRoot: sampleProjectRoot,
          console: mockConsole,
        ).start(['--select']),
        CliMode.compressSome,
      );
    });

    test('parses the help flag', () {
      expect(
        Cli(projectRoot: sampleProjectRoot, console: mockConsole).start(['-h']),
        CliMode.none,
      );
      expect(
        Cli(
          projectRoot: sampleProjectRoot,
          console: mockConsole,
        ).start(['--help']),
        CliMode.none,
      );
    });

    test('parses the output flag', () {
      final folder = p.join('out', 'compressed');
      final cli = Cli(projectRoot: sampleProjectRoot, console: mockConsole);
      expect(
        cli.start(['--all', '--output-path', folder]),
        CliMode.compressAll,
      );
      expect(cli.outputPath?.relative, sampleAsset('out/compressed').relative);
      expect(cli.start(['-a', '-o', folder]), CliMode.compressAll);
      expect(cli.outputPath?.relative, sampleAsset('out/compressed').relative);
      expect(cli.outputPath?.absolute, sampleAsset('out/compressed').absolute);
    });

    test('parses the output path in single file mode', () {
      final folder = p.join('out', 'compressed');
      final cli = Cli(projectRoot: sampleProjectRoot, console: mockConsole);

      expect(
        cli.start(['--single-file', 'assets/logo.png', '-o', folder]),
        CliMode.compressFile,
      );
      expect(cli.singleFile?.relative, sampleAsset('assets/logo.png').relative);
      expect(cli.outputPath?.relative, sampleAsset('out/compressed').relative);
    });

    test('parses the ffmpeg flag', () {
      const folder = '/usr/bin/';
      final cli = Cli(projectRoot: sampleProjectRoot, console: mockConsole);
      expect(
        cli.start(['--all', '--ffmpeg-path', folder]),
        CliMode.compressAll,
      );
      expect(cli.ffmpegPath?.absolute, p.normalize(p.join('/', 'usr', 'bin')));
      expect(cli.start(['-a', '-p', folder]), CliMode.compressAll);
    });

    test('dry run keeps parsed single file settings', () {
      final cli = Cli(projectRoot: sampleProjectRoot, console: mockConsole);
      expect(
        cli.start(['-f', 'assets/logo.png', '-d', '-q', '55', '-o', 'out']),
        CliMode.dryRun,
      );
      expect(cli.singleFile?.relative, sampleAsset('assets/logo.png').relative);
      expect(cli.quality, 55);
      expect(cli.outputPath?.relative, sampleAsset('out').relative);
    });

    test('dry run takes precedence over compressing modes', () {
      final cli = Cli(projectRoot: sampleProjectRoot, console: mockConsole);
      expect(cli.start(['-a', '-d']), CliMode.dryRun);
      expect(cli.start(['-s', '-d']), CliMode.dryRun);
    });
  });
}
