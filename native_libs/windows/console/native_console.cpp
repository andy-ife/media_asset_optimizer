#define WIN32_LEAN_AND_MEAN
#define NOMINMAX

#include "native_console.h"

#include <windows.h>

namespace
{
  HANDLE g_input_handle = INVALID_HANDLE_VALUE;
  DWORD g_original_input_mode = 0;
  bool g_has_original_input_mode = false;
} // namespace

extern "C"
{
  int32_t native_console_enable_raw_mode(void)
  {
    if (!g_has_original_input_mode)
    {
      const HANDLE input_handle = GetStdHandle(STD_INPUT_HANDLE);
      if (input_handle == INVALID_HANDLE_VALUE || input_handle == nullptr)
      {
        return NATIVE_CONSOLE_OK;
      }

      DWORD mode = 0;
      // Redirected input is not a console; treat it as a no-op like
      // TermLibWindows.
      if (!GetConsoleMode(input_handle, &mode))
      {
        return NATIVE_CONSOLE_OK;
      }

      g_input_handle = input_handle;
      g_original_input_mode = mode;
      g_has_original_input_mode = true;
    }

    const DWORD raw =
        (g_original_input_mode | ENABLE_EXTENDED_FLAGS |
         ENABLE_VIRTUAL_TERMINAL_INPUT) &
        ~(ENABLE_ECHO_INPUT |
          ENABLE_PROCESSED_INPUT |
          ENABLE_LINE_INPUT |
          ENABLE_WINDOW_INPUT |
          ENABLE_QUICK_EDIT_MODE);

    if (!SetConsoleMode(g_input_handle, raw))
    {
      return NATIVE_CONSOLE_ERR_ENABLE_RAW_MODE;
    }

    return NATIVE_CONSOLE_OK;
  }

  int32_t native_console_disable_raw_mode(void)
  {
    if (!g_has_original_input_mode)
    {
      return NATIVE_CONSOLE_OK;
    }

    if (!SetConsoleMode(g_input_handle, g_original_input_mode))
    {
      return NATIVE_CONSOLE_ERR_DISABLE_RAW_MODE;
    }

    return NATIVE_CONSOLE_OK;
  }
} // extern "C"
