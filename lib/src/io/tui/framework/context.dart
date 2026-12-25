part of 'framework.dart';

/// [Context] is used by [Component] and [State] to actually render
/// things to the console, and to act as a state store during rendering,
/// which will store things such as the number or renderings done and the
/// amount of lines used by a specific render, so that the [State] can
/// clear old lines and render new stuffs automatically.
///
/// Ensure to pass an initialized [Console] to the [Context] constructor
class Context {
  Context({required this.console});
  final Console console;

  /// Resets the Console.
  void reset() {
    console.showCursor();
    console.resetConsole();
  }

  int _renderCount = 0;

  /// Indicates how many times the [Context] has rendered.
  int get renderCount => _renderCount;

  /// Increases the [renderCount] by one.
  void increaseRenderCount() => _renderCount++;

  /// Sets the [renderCount] to `0`.
  void resetRenderCount() => _renderCount = 0;

  int _linesCount = 0;

  /// Indicates how many lines the context is used for rendering.
  int get linesCount => _linesCount;

  /// Increases the [linesCount] by one.
  void increaseLinesCount() => _linesCount++;

  /// Sets the [linesCount] to `0`.
  void resetLinesCount() => _linesCount = 0;

  /// Removes the lines from the last render and reset the lines count.
  void wipe() {
    erasePreviousLine(linesCount);
    resetLinesCount();
  }

  /// Returns terminal width in terms of characters.
  int get windowWidth => console.terminalWidth;

  /// Returns terminal height in terms of lines.
  int get windowHeight => console.terminalRows;

  /// Shows the cursor.
  void showCursor() => console.showCursor();

  /// Hide the cursor.
  void hideCursor() => console.hideCursor();

  /// Writes a string to the console.
  void write(String text) => console.write(text);

  /// Increases the number of lines written for the current render,
  /// and writes a line to the the console.
  void writeln([String? text]) {
    increaseLinesCount();
    console.printInfo(text ?? '');
  }

  /// Erase one line above the current cursor by default.
  ///
  /// If the argument [n] is supplied, it will repeat the process
  /// to [n] times.
  void erasePreviousLine([int n = 1]) {
    for (var i = 0; i < n; i++) {
      console.cursorUp();
      console.eraseLine();
    }
  }

  /// Reads a key press, same as dartconsole library's
  /// `readKey()` function but this function handles the `Ctrl+C` key
  /// press to immediately exit from the process.
  Key readKey() => _handleKey(console.readKey());

  /// Reads a line, same as dartconsole library's `readLine()` function,
  /// and it's partially taken from the source code of it and modified
  /// for custom use cases, such as accepting initial text as an argument,
  /// and allowing to disable rendering the key press, to use in the [Password]
  /// component.
  String readLine({String initialText = '', bool noRender = false}) {
    var buffer = initialText;
    var index = buffer.length;

    final screenRow = console.cursorPosition?.y ?? 0;
    final screenColOffset = console.cursorPosition?.x ?? 0;
    final bufferMaxLength = console.terminalWidth - screenColOffset - 3;

    if (buffer.isNotEmpty && !noRender) {
      write(buffer);
    }

    while (true) {
      final key = readKey();

      if (key.isControl) {
        switch (key.controlChar) {
          case ControlCharacter.enter:
            writeln();
            return buffer;
          case ControlCharacter.backspace:
          case ControlCharacter.ctrlH:
            if (index > 0) {
              buffer = buffer.substring(0, index - 1) + buffer.substring(index);
              index--;
            }
          case ControlCharacter.delete:
          case ControlCharacter.ctrlD:
            if (index < buffer.length - 1) {
              buffer = buffer.substring(0, index) + buffer.substring(index + 1);
            }

          case ControlCharacter.ctrlU:
            buffer = '';
            index = 0;
          case ControlCharacter.ctrlK:
            buffer = buffer.substring(0, index);
          case ControlCharacter.arrowLeft:
          case ControlCharacter.ctrlB:
            index = index > 0 ? index - 1 : index;
          case ControlCharacter.arrowRight:
          case ControlCharacter.ctrlF:
            index = index < buffer.length ? index + 1 : index;
          case ControlCharacter.wordLeft:
            if (index > 0) {
              final bufferLeftOfCursor = buffer.substring(0, index - 1);
              final lastSpace = bufferLeftOfCursor.lastIndexOf(' ');
              index = lastSpace != -1 ? lastSpace + 1 : 0;
            }
          case ControlCharacter.home:
          case ControlCharacter.ctrlA:
            index = 0;
          case ControlCharacter.end:
          case ControlCharacter.ctrlE:
            index = buffer.length;
          default:
            break;
        }
      } else {
        if (buffer.length < bufferMaxLength) {
          if (index == buffer.length) {
            buffer += key.char;
            index++;
          } else {
            buffer =
                buffer.substring(0, index) + key.char + buffer.substring(index);
            index++;
          }
        }
      }

      if (!noRender) {
        console.hideCursor(); // Prevents the cursor jumping being seen
        console.cursorPosition = Point(screenRow, screenColOffset);
        console.eraseCursorToEnd();
        write(buffer);
        console.cursorPosition = Point(screenRow, screenColOffset + index);
        console.showCursor();
      }
    }
  }

  Key _handleKey(Key key) {
    if (key.isControl && key.controlChar == ControlCharacter.ctrlC) {
      reset();
      exit(1);
    }
    return key;
  }
}
