import 'dart:ffi';
import 'dart:io';

typedef NativeConsoleRawModeNative = Int32 Function();
typedef NativeConsoleRawModeDart = int Function();

/// FFI bindings for enabling and disabling raw terminal mode.
///
/// Loads the platform-specific native library from `native_libs/macOS/console`
/// or `native_libs/windows/console`. macOS, Linux, and Windows are supported.
class NativeConsole {
  NativeConsole({this.libPath}) {
    final library = DynamicLibrary.open(libPath ?? _defaultLibraryPath);
    _enableRawMode = library
        .lookupFunction<NativeConsoleRawModeNative, NativeConsoleRawModeDart>(
          'native_console_enable_raw_mode',
        );
    _disableRawMode = library
        .lookupFunction<NativeConsoleRawModeNative, NativeConsoleRawModeDart>(
          'native_console_disable_raw_mode',
        );
  }

  /// Optional override for the native library path.
  final String? libPath;

  late final NativeConsoleRawModeDart _enableRawMode;
  late final NativeConsoleRawModeDart _disableRawMode;

  static String get _defaultLibraryPath {
    if (Platform.isWindows) {
      return 'native_libs/windows/console/native_console.dll';
    }
    if (Platform.isMacOS) {
      return 'native_libs/macOS/console/native_console.dylib';
    }
    if (Platform.isLinux) {
      return 'native_libs/macOS/console/native_console.so';
    }
    throw UnsupportedError(
      'Native console raw mode is only available on macOS, Linux and Windows.',
    );
  }

  /// Enables raw terminal mode.
  ///
  /// Throws a [StateError] if the native call fails. Redirected input is a
  /// no-op on all supported platforms.
  void enableRawMode() {
    final status = _enableRawMode();
    if (status != 0) {
      throw StateError('Could not enable raw terminal mode');
    }
  }

  /// Restores the terminal mode captured when raw mode was enabled.
  ///
  /// Throws a [StateError] if the native call fails.
  void disableRawMode() {
    final status = _disableRawMode();
    if (status != 0) {
      throw StateError('Could not restore terminal mode');
    }
  }
}
