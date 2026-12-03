#include "native_console.h"

#include <termios.h>
#include <unistd.h>

namespace
{
  struct termios g_original_termios{};
  bool g_has_original_termios = false;
} // namespace

extern "C"
{
  int32_t native_console_enable_raw_mode(void)
  {
    if (!g_has_original_termios)
    {
      // Redirected input is not a TTY; treat it as a no-op like TermLibUnix.
      if (tcgetattr(STDIN_FILENO, &g_original_termios) != 0)
      {
        return NATIVE_CONSOLE_OK;
      }
      g_has_original_termios = true;
    }

    struct termios raw = g_original_termios;
    cfmakeraw(&raw);
    raw.c_cc[VMIN] = 0;
    raw.c_cc[VTIME] = 1;

    if (tcsetattr(STDIN_FILENO, TCSANOW, &raw) != 0)
    {
      return NATIVE_CONSOLE_ERR_ENABLE_RAW_MODE;
    }

    return NATIVE_CONSOLE_OK;
  }

  int32_t native_console_disable_raw_mode(void)
  {
    if (!g_has_original_termios)
    {
      return NATIVE_CONSOLE_OK;
    }

    if (tcsetattr(STDIN_FILENO, TCSANOW, &g_original_termios) != 0)
    {
      return NATIVE_CONSOLE_ERR_DISABLE_RAW_MODE;
    }

    return NATIVE_CONSOLE_OK;
  }
} // extern "C"
