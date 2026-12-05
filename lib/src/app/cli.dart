import 'package:args/args.dart';
import 'package:media_asset_optimizer/src/io/tui/console.dart';
import 'package:path/path.dart' as p;

enum CliMode {
  compressAll('all', 'a'),
  compressSome('select', 's'),
  compressFile('', ''),
  dryRun('dry-run', 'd'),
  none('help', 'h');

  const CliMode(this.name, this.abbr);

  final String name;
  final String abbr;
}

enum CliArgs {
  quality('quality', 'q'),
  singleFile('single-file', 'f'),
  outputPath('output-path', 'o'),
  disableJpegSpoofing('disable-jpeg-spoofing', 'g'), // flag
  ffmpegPath('ffmpeg-path', 'p');

  const CliArgs(this.name, this.abbr);

  final String name;
  final String abbr;
}

const defaultPadding = 32;

class Cli {
  Cli({Console? console})
    : console = console ?? Console(),
      assert(
        console!.initialized,
        'Console() must be initialized asynchronously using Console.init()',
      );

  final Console console;

  /// File quality from 1 (smallest file) to 100 (best quality).
  ///
  /// When null, each media type keeps its own default.
  int? quality;

  /// Path to a single asset to compress instead of scanning the project.
  String? singleFile;
  String? outputPath;
  String? ffmpegPath;

  /// When true, we use the correct encoder for bmp, png, and ico files instead of
  /// jpeg encoder. This results in much larger file sizes but maintains format
  /// accuracy and transparency (png)
  ///
  /// It is `false` by default
  bool? disableJpegSpoofing;

  CliMode start(List<String> arguments) {
    final parser =
        ArgParser()
          ..addFlag(
            CliMode.none.name,
            abbr: CliMode.none.abbr,
            defaultsTo: false,
          )
          ..addFlag(
            CliMode.compressAll.name,
            abbr: CliMode.compressAll.abbr,
            defaultsTo: false,
          )
          ..addFlag(
            CliMode.compressSome.name,
            abbr: CliMode.compressSome.abbr,
            defaultsTo: false,
          )
          ..addFlag(
            CliMode.dryRun.name,
            abbr: CliMode.dryRun.abbr,
            defaultsTo: false,
          )
          ..addFlag(
            CliArgs.disableJpegSpoofing.name,
            abbr: CliArgs.disableJpegSpoofing.abbr,
            defaultsTo: false,
          )
          ..addOption(
            CliArgs.quality.name,
            abbr: CliArgs.quality.abbr,
            valueHelp: '1-100',
          )
          ..addOption(
            CliArgs.singleFile.name,
            abbr: CliArgs.singleFile.abbr,
            valueHelp: 'path/to/asset',
          )
          ..addOption(
            CliArgs.outputPath.name,
            abbr: CliArgs.outputPath.abbr,
            valueHelp: 'path/to/output/folder',
          )
          ..addOption(
            CliArgs.ffmpegPath.name,
            abbr: CliArgs.ffmpegPath.abbr,
            valueHelp: 'path/to/ffmpeg',
          );

    ArgResults argResults;
    try {
      argResults = parser.parse(arguments);
    } on FormatException catch (e) {
      console.printError(e.message);
      showHelp();
      return CliMode.none;
    }

    bool requestingHelp = argResults[CliMode.none.name] as bool;
    bool compressAll = argResults[CliMode.compressAll.name] as bool;
    bool compressSome = argResults[CliMode.compressSome.name] as bool;
    bool dryRun = argResults[CliMode.dryRun.name] as bool;
    bool disableSpoofing = argResults[CliArgs.disableJpegSpoofing.name] as bool;

    if (requestingHelp) {
      showHelp();
      return CliMode.none;
    }

    this.disableJpegSpoofing = disableSpoofing;

    final rawQuality = argResults[CliArgs.quality.name] as String?;
    if (rawQuality != null) {
      final quality = int.tryParse(rawQuality);
      if (quality == null || quality < 1 || quality > 100) {
        console.printError(
          'Invalid quality "$rawQuality". Choose a value between 1 and 100.',
        );
        return CliMode.none;
      }
      this.quality = quality;
    }

    final rawOutputPath = argResults[CliArgs.outputPath.name] as String?;
    final outputPath = rawOutputPath?.trim();
    if (outputPath != null && outputPath.isNotEmpty) {
      this.outputPath = p.normalize(outputPath);
    }

    final rawFfmpegPath = argResults[CliArgs.ffmpegPath.name] as String?;
    final ffmpegPath = rawFfmpegPath?.trim();
    if (ffmpegPath != null && ffmpegPath.isNotEmpty) {
      this.ffmpegPath = p.normalize(ffmpegPath);
    }

    final rawSingleFile = argResults[CliArgs.singleFile.name] as String?;
    final singleFile = rawSingleFile?.trim();
    if (singleFile != null && singleFile.isNotEmpty) {
      this.singleFile = singleFile;
      return CliMode.compressFile;
    }

    final noModeSpecified = !compressAll && !compressSome && !dryRun;

    if (noModeSpecified) {
      console.printHeader('Media Asset Optimizer');
      console.printInfo('Get started');
      int selection = 0;
      do {
        selection = showTutorial();
      } while (selection < 1);

      switch (selection) {
        case 1:
          compressAll = true;
          break;
        case 2:
          compressSome = true;
          break;
        case 3:
          dryRun = true;
          break;
        case 4:
          requestingHelp = true;
          break;
        default:
          console.printError('Invalid option. Please choose 1 - 4');
          break;
      }
    }

    if (requestingHelp) {
      showHelp();
      return CliMode.none;
    }

    if (compressAll) {
      return CliMode.compressAll;
    }

    if (compressSome) {
      return CliMode.compressSome;
    }

    if (dryRun) {
      return CliMode.dryRun;
    }

    return CliMode.none;
  }

  void showHelp() {
    console.printHeader("Help");
    console.printInfo('Optimize your project\'s assets');
    console.printInfo("\nMain command:");
    console.printHint('`dart run media_asset_optimizer`\n');
    console.printInfo('Flags (optional):');
    _printModeHelp(CliMode.compressAll, 'Compress all project assets');
    _printModeHelp(CliMode.compressSome, 'Select some assets to ignore');
    _printModeHelp(
      CliMode.dryRun,
      'Dry run (See potential size savings without touching anything)',
    );
    _printArgHelp(
      CliArgs.quality,
      'File quality: 1 = worst quality, 100 = best quality',
      valueHelp: '<1-100>',
    );
    _printArgHelp(
      CliArgs.singleFile,
      'Compress one asset, e.g. assets/logo.png',
      valueHelp: '<path>',
    );
    _printArgHelp(
      CliArgs.outputPath,
      'Choose an output path to store the compressed assets',
      valueHelp: '<outputPath>',
    );
    _printArgHelp(
      CliArgs.disableJpegSpoofing,
      'Use the matching encoder for .bmp, .ico, and .png instead of forcing JPEG encoding on them. Results in much larget file sizes',
    );
    _printModeHelp(CliMode.none, 'Help');
  }

  void _printModeHelp(CliMode mode, String description) {
    _printHelpEntry(mode.name, mode.abbr, description);
  }

  void _printArgHelp(CliArgs arg, String description, {String? valueHelp}) {
    _printHelpEntry(arg.name, arg.abbr, description, valueHelp: valueHelp);
  }

  void _printHelpEntry(
    String name,
    String abbr,
    String description, {
    String? valueHelp,
  }) {
    final flag = [
      if (abbr.isNotEmpty && name.isNotEmpty)
        '-$abbr, --$name'
      else if (abbr.isNotEmpty)
        '-$abbr'
      else if (name.isNotEmpty)
        '--$name',
      if (valueHelp != null) valueHelp,
    ].join(' ');
    console.printInfo('${flag.padRight(defaultPadding)}$description');
  }

  int showTutorial() {
    return console.printSelect(
          message: 'Options',
          optionsAndHints: {
            '1. Compress all': 'Compress all non-hidden assets in the project',
            '2. Compress some': 'Select which assets to skip',
            '3. Dry run': 'Estimate savings without touching anything',
            '4. Help': 'Help',
          },
        ) +
        1;
  }
}
