import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'package:media_asset_optimizer/src/exception/file_exception.dart';
import 'package:media_asset_optimizer/src/exception/transcoder_exception.dart';
import 'package:media_asset_optimizer/src/io/file/file_system_client.dart';
import 'package:media_asset_optimizer/src/io/tui/bindings/native_console.dart';
import 'package:media_asset_optimizer/src/io/tui/util/key.dart';
import 'package:media_asset_optimizer/src/io/tui/util/theme.dart';
import 'package:media_asset_optimizer/src/io/tui/components/multi_select.dart';
import 'package:media_asset_optimizer/src/io/tui/components/select.dart';
import 'package:path/path.dart' as p;

const ansiResetColor = '\x1B[0m';
const ansiCursorLeft = '\x1b[D';
const ansiCursorRight = '\x1b[C';
const ansiCursorUp = '\x1b[A';
const ansiCursorDown = '\x1b[B';

const ansiCursorPosition = '\x1b[6n';
const ansiEraseDisplay = '\x1b[2J';
const ansiEraseLine = '\x1b[2K';
const ansiEraseCursorToEnd = '\x1b[K';

const ansiRed = '\x1B[31m';
const ansiGreen = '\x1B[32m';
const ansiYellow = '\x1B[33m';
const ansiCyan = '\x1B[96m';

const ansiGrey = '\x1B[0;90m';
const ansiBold = '\x1B[1;37m';

String ansiUpdateCursorPosition(int row, int col) => '\x1b[$row;${col}H';

class Console {
  /// Simple wrapper around [Stdin] and [Stdout]
  ///
  /// Use this everywhere in the application that requires reading or writing to the terminal.
  /// Never use dart:io methods directly
  Console();

  /// Use this to initialize the native library
  Future<Console> init() async {
    final packageUri = Uri.parse(
      'package:media_asset_optimizer/media_asset_optimizer.dart',
    );
    final resolvedUri = await Isolate.resolvePackageUri(packageUri);
    if (resolvedUri == null) {
      // this shouldn't happen
      throw UnexpectedFileException(
        message: 'Could not resolve package path for media_asset_optimizer',
      );
    }
    String resolvedPath = p.normalize(p.dirname(p.dirname(resolvedUri.path)));

    final fs = FileSystemClient();

    if (fs.isWindows && resolvedPath.startsWith('\\')) {
      resolvedPath = resolvedPath.replaceFirst('\\', '');
    }

    final nativeLibsPath = p.join(resolvedPath, 'native_libs');

    if (fs.isWindows) {
      nativeConsole = NativeConsole(
        libPath: p.join(
          nativeLibsPath,
          'windows',
          'console',
          'native_console.dll',
        ),
      );
    } else if (fs.isMacOS) {
      nativeConsole = NativeConsole(
        libPath: p.join(
          nativeLibsPath,
          'macOS',
          'console',
          'native_console.dylib',
        ),
      );
    } else if (fs.isLinux) {
      nativeConsole = NativeConsole(
        libPath: p.join(
          nativeLibsPath,
          'macOS',
          'console',
          'native_console.so',
        ),
      );
    } else {
      throw UnsupportedPlatformException(null);
    }
    return this;
  }

  // Used to enable/disable raw mode on the native Windows/POSIX terminal
  late final NativeConsole nativeConsole;

  bool _isRawMode = false;

  set rawMode(bool value) {
    if (value) {
      nativeConsole.enableRawMode();
    } else {
      nativeConsole.disableRawMode();
    }
    _isRawMode = value;
  }

  bool get rawMode => _isRawMode;

  bool get hasTerminal => stdout.hasTerminal;

  int get terminalWidth => stdout.terminalColumns;

  bool loading = false; // tracks ongoing terminal work

  /// A print() implementation that is aware of ongoing terminal work
  ///
  /// The loading message/spinner is always shown on the last line of the terminal. If
  /// [_print] is called while some work is ongoing (i.e loading == true), [_print] will
  /// clear the current loading text before sending its output. It also leaves an extra newline
  /// so the loading work can continue printing its status once [_print] is done
  void _print(String value) {
    if (loading) write(ansiEraseLine); // clear the spinner
    return print(
      '${loading ? '\r' : ''}$value${loading && !value.endsWith('\n') ? '\n' : ''}',
    );
  }

  void write(String value) {
    assert(
      !value.contains('\n'),
      'write() shouldn\'t print newlines. Use one of the print() methods instead',
    );
    stdout.write(value);
  }

  Key readKey() {
    final wasRaw = rawMode;
    if (!wasRaw) rawMode = true;
    try {
      return _readRawKey();
    } finally {
      if (!wasRaw) rawMode = false;
    }
  }

  Key _readRawKey() {
    Key key;
    int charCode;
    var codeUnit = 0;

    while (codeUnit <= 0) {
      codeUnit = stdin.readByteSync();
      if (codeUnit == -1) {
        // Unix raw terminals use a short VTIME timeout, which also returns
        // -1. Only redirected input can reliably signal EOF this way.
        if (!stdin.hasTerminal) {
          return Key.control(ControlCharacter.ctrlD);
        }
      }
    }

    if (codeUnit >= 0x01 && codeUnit <= 0x1a) {
      // 1 -> 26 = A -> Z
      // Ctrl+A thru Ctrl+Z are mapped to the 1st-26th entries in the
      // enum, so it's easy to convert them across
      key = Key.control(ControlCharacter.values[codeUnit]);
    } else if (codeUnit == 0x1b) {
      // escape sequence (e.g. \x1b[A for up arrow)
      key = Key.control(ControlCharacter.escape);

      final escapeSequence = <String>[];

      charCode = stdin.readByteSync();
      if (charCode == -1) {
        return key;
      }
      escapeSequence.add(String.fromCharCode(charCode));

      if (charCode == 127) {
        key = Key.control(ControlCharacter.wordBackspace);
      } else if (escapeSequence[0] == '[') {
        charCode = stdin.readByteSync();
        if (charCode == -1) {
          return key;
        }
        escapeSequence.add(String.fromCharCode(charCode));

        switch (escapeSequence[1]) {
          case 'A':
            key.controlChar = ControlCharacter.arrowUp;
            break;
          case 'B':
            key.controlChar = ControlCharacter.arrowDown;
            break;
          case 'C':
            key.controlChar = ControlCharacter.arrowRight;
            break;
          case 'D':
            key.controlChar = ControlCharacter.arrowLeft;
            break;
          case 'H':
            key.controlChar = ControlCharacter.home;
            break;
          case 'F':
            key.controlChar = ControlCharacter.end;
            break;
          default:
            if (escapeSequence[1].codeUnits[0] > '0'.codeUnits[0] &&
                escapeSequence[1].codeUnits[0] < '9'.codeUnits[0]) {
              charCode = stdin.readByteSync();
              if (charCode == -1) {
                return key;
              }
              escapeSequence.add(String.fromCharCode(charCode));
              if (escapeSequence[2] != '~') {
                key.controlChar = ControlCharacter.unknown;
              } else {
                switch (escapeSequence[1]) {
                  case '1':
                    key.controlChar = ControlCharacter.home;
                    break;
                  case '3':
                    key.controlChar = ControlCharacter.delete;
                    break;
                  case '4':
                    key.controlChar = ControlCharacter.end;
                    break;
                  case '5':
                    key.controlChar = ControlCharacter.pageUp;
                    break;
                  case '6':
                    key.controlChar = ControlCharacter.pageDown;
                    break;
                  case '7':
                    key.controlChar = ControlCharacter.home;
                    break;
                  case '8':
                    key.controlChar = ControlCharacter.end;
                    break;
                  default:
                    key.controlChar = ControlCharacter.unknown;
                }
              }
            } else {
              key.controlChar = ControlCharacter.unknown;
            }
        }
      } else if (escapeSequence[0] == 'O') {
        charCode = stdin.readByteSync();
        if (charCode == -1) {
          return key;
        }
        escapeSequence.add(String.fromCharCode(charCode));
        assert(escapeSequence.length == 2);
        switch (escapeSequence[1]) {
          case 'H':
            key.controlChar = ControlCharacter.home;
            break;
          case 'F':
            key.controlChar = ControlCharacter.end;
            break;
          case 'P':
            key.controlChar = ControlCharacter.F1;
            break;
          case 'Q':
            key.controlChar = ControlCharacter.F2;
            break;
          case 'R':
            key.controlChar = ControlCharacter.F3;
            break;
          case 'S':
            key.controlChar = ControlCharacter.F4;
            break;
          default:
        }
      } else if (escapeSequence[0] == 'b') {
        key.controlChar = ControlCharacter.wordLeft;
      } else if (escapeSequence[0] == 'f') {
        key.controlChar = ControlCharacter.wordRight;
      } else {
        key.controlChar = ControlCharacter.unknown;
      }
    } else if (codeUnit == 0x7f) {
      key = Key.control(ControlCharacter.backspace);
    } else if (codeUnit == 0x00 || (codeUnit >= 0x1c && codeUnit <= 0x1f)) {
      key = Key.control(ControlCharacter.unknown);
    } else {
      // assume other characters are printable
      key = Key.printable(String.fromCharCode(codeUnit));
    }
    return key;
  }

  /// col => x
  /// row => y
  Point? get cursorPosition {
    final wasRaw = rawMode;
    if (!wasRaw) rawMode = true;
    try {
      write(ansiCursorPosition);
      // A terminal reports <ESC>[row;colR. Stop at EOF or after a short,
      // bounded response rather than echoing untrusted terminal input.
      final result = StringBuffer();
      for (var i = 0; i < 16; i++) {
        final readByte = stdin.readByteSync();
        if (readByte == -1) break;
        result.writeCharCode(readByte);
        if (readByte == 0x52) break; // 'R'
      }
      final response = result.toString();
      if (!response.startsWith('\x1b[') || !response.endsWith('R')) {
        return null;
      }
      final coords = response.substring(2, response.length - 1).split(';');
      if (coords.length != 2) return null;
      final row = int.tryParse(coords[0]);
      final col = int.tryParse(coords[1]);
      if (row == null || col == null || row < 1 || col < 1) return null;
      return Point(col - 1, row - 1);
    } catch (e) {
      rethrow;
    } finally {
      if (!wasRaw) rawMode = false;
    }
  }

  /// Windows 10+ now supports setting cursor position via ANSI
  /// No need for native calls via ffi
  set cursorPosition(Point? value) {
    if (value == null) return;
    write(ansiUpdateCursorPosition(value.y.toInt() + 1, value.x.toInt() + 1));
  }

  void cursorUp() {
    write(ansiCursorUp);
  }

  void eraseLine() {
    write(ansiEraseLine);
  }

  void eraseCursorToEnd() {
    write(ansiEraseCursorToEnd);
  }

  void showCursor() {
    write('\x1B[?25h');
  }

  void hideCursor() {
    write('\x1B[?25l');
  }

  void resetConsole() {
    showCursor();
    write(ansiResetColor);
    final wasRaw = _isRawMode;
    if (wasRaw) rawMode = false;
  }

  String? read() {
    try {
      return stdin.readLineSync();
    } on StdinException {
      showCursor();
      exit(0); // app cancelled by user (Ctrl+C)
    }
  }

  void printHeader(String title) {
    printHint('\n=============');
    printInfo(title);
    printHint('=============\n');
  }

  void printSubHeader(String title, {bool nl = true}) {
    printInfo('${nl ? '\n' : ''}$ansiBold$title$ansiResetColor');
  }

  void printDivider() {
    printHint('=============');
  }

  /// Print error. Adds leading and trailing newlines by default
  void printError(String message) {
    _print('$ansiRed$message$ansiResetColor');
  }

  /// For small phrases/snippets
  void printHint(String message) {
    _print('$ansiCyan$message$ansiResetColor');
  }

  void printInputPrompt(String message) {
    write('${'$ansiCyan>$ansiResetColor'}  $ansiBold$message$ansiResetColor');
  }

  void printInfo(String message) {
    _print(message);
  }

  void printWarning(String message) {
    _print('$ansiYellow$message$ansiResetColor');
  }

  void printSuccess(String message) {
    _print('$ansiGreen$message$ansiResetColor');
  }

  /// Offloads [work] to a separate Isolate, while printing [message]
  /// and a loading animation on the main Isolate
  ///
  /// Important to remember that [work] runs in a new Isolate, so variables
  /// from the main Isolate are copied implicitly to the new Isolate.
  /// Meaning that mutating them in the new Isolate will NOT reflect in the
  /// old Isolate
  Future<T> printLoading<T>({
    required String message,
    required T Function() work,
  }) async {
    late final T result;
    loading = true;

    Isolate.run(work)
        .then((data) {
          result = data;
        })
        .whenComplete(() {
          loading = false;
        });

    int i = 2;
    hideCursor();
    do {
      String dots = '.' * ((i % 3) + 1);
      write('\r$ansiCyan$message${dots.padRight(4)}$ansiResetColor');
      i++;
      await Future.delayed(const Duration(milliseconds: 500));
    } while (loading);
    write(ansiEraseLine);
    showCursor();
    return result;
  }

  /// Asks the user to select multiple options check by using spacebar to select, and enter to confirm.
  /// Returns a list of selected indexes.
  List<int> printMultiSelect({
    required String message,
    required List<String> options,
    List<bool>? defaults,
  }) {
    try {
      print('');
      return MultiSelect.withTheme(
        prompt: message,
        options: options,
        defaults: defaults,
        theme: Theme.basicTheme.copyWith(
          inputSuffix: '',
          successSuffix: '',
          messageStyle: (x) => x,
          hintStyle: (x) => '$ansiCyan$x$ansiResetColor',
          errorStyle: (x) => '$ansiRed$x$ansiResetColor',
          activeItemStyle: (x) => x,
          inactiveItemStyle: (x) => '$ansiGrey$x$ansiResetColor',
          activeItemPrefix: '$ansiCyan>$ansiResetColor',
          checkedItemPrefix: '$ansiCyan✔$ansiResetColor',
          uncheckedItemPrefix: ' ',
          pickedItemPrefix: '$ansiCyan✔$ansiResetColor',
          unpickedItemPrefix: ' ',
        ),
      ).interact(this);
    } catch (e) {
      resetConsole();
      throw UnexpectedFileException(message: e.toString());
    }
  }

  /// Asks the user to select one out of multiple options.
  /// [optionsAndHints] is a map of options (keys) and their respective, optional hints (values).
  /// Hint will be shown in dim text when the associated item is hovered
  int printSelect({
    required String message,
    required Map<String, String?> optionsAndHints,
  }) {
    String? getHint(String option) =>
        optionsAndHints.entries.firstWhere((e) => e.key == option).value;

    try {
      print('');
      return Select.withTheme(
        prompt: message,
        options: optionsAndHints.keys.toList(),
        theme: Theme.basicTheme.copyWith(
          inputSuffix: '',
          successSuffix: '',
          messageStyle: (x) => x,
          hintStyle: (x) => '$ansiCyan$x$ansiResetColor',
          errorStyle: (x) => '$ansiRed$x$ansiResetColor',
          activeItemStyle: (x) =>
              '$ansiBold$x$ansiResetColor ${getHint(x) == null ? '' : '$ansiGrey(${getHint(x)})$ansiResetColor'}',
          inactiveItemStyle: (x) => '$ansiGrey$x$ansiResetColor',
          activeItemPrefix: '$ansiCyan>$ansiResetColor',
          checkedItemPrefix: '$ansiCyan✔$ansiResetColor',
          uncheckedItemPrefix: ' ',
          pickedItemPrefix: '$ansiCyan✔$ansiResetColor',
          unpickedItemPrefix: ' ',
        ),
      ).interact(this);
    } catch (e) {
      resetConsole();
      throw UnexpectedFileException(message: e.toString());
    }
  }

  /// Prints items in a 2 - 6 column matrix
  /// Useful for long lists
  void printMatrix(Set<String> items) {
    if (items.length < 6) {
      for (var asset in items) {
        printInfo('• $asset');
      }
    } else {
      final matrix = _getBestMatrix(items, minSpacing: 8);
      if (matrix.length == 1) {
        // single list
        for (var asset in items) {
          printInfo('• $asset');
        }
      } else {
        // matrix
        for (var i in matrix) {
          printInfo(i.join());
        }
      }
    }
  }

  List<List<String>> _getBestMatrix(
    Set<String> items, {
    int maxColumns = 6,
    int minSpacing = 8,
  }) {
    final terminalWidth = hasTerminal ? this.terminalWidth : 80;
    var bestMatrix = <List<String>>[];

    while (maxColumns > 0) {
      if (maxColumns == 1) {
        return [items.toList()];
      }

      final matrix = _buildMatrix(items, maxColumns);
      final longestRow = matrix
          .map((e) => e.length)
          .reduce((a, b) => max(a, b));
      final cols = List<List<String>>.generate(longestRow, (_) => []);

      // get cols
      for (int i = 0; i < matrix.length; i++) {
        final row = matrix[i];
        for (int j = 0; j < row.length; j++) {
          final cur = row[j];
          cols[j].insert(i, cur);
        }
      }

      // get required width of all columns
      int totalRequiredWidth = 0;
      final colWidths = <int>[];
      for (var col in cols) {
        final widths = col.map((e) => e.length + minSpacing);
        final maxWidth = widths.reduce((a, b) => max(a, b));
        colWidths.add(maxWidth);
        totalRequiredWidth += maxWidth;
      }

      // check if requiredWidth will fit in terminalWidth
      if (totalRequiredWidth > terminalWidth) {
        maxColumns--;
        continue;
      } else {
        // add the widths to the cols
        final formattedCols = cols.indexed.map((cur) {
          final index = cur.$1;
          final col = cur.$2;
          return col.map((e) {
            return e.padRight(colWidths[index]);
          }).toList();
        }).toList();

        // convert cols list to rows list
        bestMatrix = matrix.map((_) => <String>[]).toList();
        for (int i = 0; i < formattedCols.length; i++) {
          final col = formattedCols[i];
          for (int j = 0; j < col.length; j++) {
            final cur = col[j];
            bestMatrix[j].insert(i, cur);
          }
        }
        break;
      }
    }

    return bestMatrix;
  }

  List<List<String>> _buildMatrix(Set<String> items, int colCount) {
    final matrix = <List<String>>[];
    final rowCount = (items.length / colCount).ceil();

    // populate matrix
    for (int row = 0; row < rowCount; row++) {
      for (int col = 0; col < colCount; col++) {
        final listIndex = (row * colCount) + col;
        if (listIndex >= items.length) break;
        final item = items.elementAt(listIndex);
        final newRow = (matrix.elementAtOrNull(row) ?? [])..add(item);
        if (matrix.elementAtOrNull(row) == null) {
          matrix.add(newRow);
        } else {
          matrix[row] = newRow;
        }
      }
    }
    return matrix;
  }

  // ===========
  // File trees
  // ===========

  Map<String, dynamic> treePaths = {};

  Map<String, dynamic> buildTree(List<String> paths) {
    Map<String, dynamic> root = SplayTreeMap<String, dynamic>();
    for (var path in paths) {
      final parts = p.split(path);
      Map<String, dynamic> currentNode = root;
      for (var i = 0; i < parts.length; i++) {
        final part = parts[i];
        if (i == parts.length - 1) {
          currentNode[part] = true;
        } else {
          currentNode.putIfAbsent(part, () => SplayTreeMap<String, dynamic>());
          currentNode = currentNode[part];
        }
      }
    }
    treePaths = root;
    return root;
  }

  void printTree({Map<String, dynamic>? paths, String? prefix}) {
    final node = paths ?? treePaths;
    final keys = node.keys.toList();
    final prefix0 = prefix ?? '';

    for (var i = 0; i < keys.length; i++) {
      final key = keys[i];
      final isLastEntry = (i == keys.length - 1);
      final entityPrefix = isLastEntry ? '└── ' : '├── ';
      final childPrefix = prefix0 + (isLastEntry ? '    ' : '│   ');
      printInfo('$prefix0$entityPrefix$key');
      if (node[key] is Map) {
        printTree(paths: node[key], prefix: childPrefix);
      }
    }
  }

  void buildAndPrintTree(List<String> paths) {
    buildTree(paths);
    printTree();
  }
}
