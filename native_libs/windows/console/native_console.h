#ifndef NATIVE_CONSOLE_H
#define NATIVE_CONSOLE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

#if defined(_WIN32) || defined(_WIN64)
#if defined(NATIVE_CONSOLE_BUILD_DLL)
#define NATIVE_CONSOLE_API __declspec(dllexport)
#else
#define NATIVE_CONSOLE_API __declspec(dllimport)
#endif
#else
#define NATIVE_CONSOLE_API
#endif

  typedef enum NativeConsoleStatus
  {
    NATIVE_CONSOLE_OK = 0,
    NATIVE_CONSOLE_ERR_ENABLE_RAW_MODE = 1,
    NATIVE_CONSOLE_ERR_DISABLE_RAW_MODE = 2
  } NativeConsoleStatus;

  /**
   * Puts the Windows console input buffer into raw mode.
   *
   * @return NATIVE_CONSOLE_OK on success or when there is no console,
   *         NATIVE_CONSOLE_ERR_ENABLE_RAW_MODE if SetConsoleMode fails.
   */
  NATIVE_CONSOLE_API int32_t native_console_enable_raw_mode(void);

  /**
   * Restores the console mode captured by native_console_enable_raw_mode.
   *
   * @return NATIVE_CONSOLE_OK on success,
   *         NATIVE_CONSOLE_ERR_DISABLE_RAW_MODE if SetConsoleMode fails.
   */
  NATIVE_CONSOLE_API int32_t native_console_disable_raw_mode(void);

#ifdef __cplusplus
}
#endif

#endif // NATIVE_CONSOLE_H
