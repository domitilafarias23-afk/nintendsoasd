#include <windows.h>
#include <stdarg.h>
#include <stdio.h>

typedef void (__cdecl *retro_log_printf_t)(int level, const char *format, ...);

// The libretro API requires a C varargs function pointer. This native trampoline
// consumes the variable arguments safely and sends the formatted line to the
// Windows debugger without crossing the variadic ABI boundary into managed code.
static void __cdecl retro_log_bridge_callback(int level, const char *format, ...)
{
    (void)level;

    if (format == NULL)
        return;

    char message[2048];
    va_list args;
    va_start(args, format);
    int written = vsnprintf_s(message, sizeof(message), _TRUNCATE, format, args);
    va_end(args);

    if (written < 0)
        message[sizeof(message) - 1] = '\0';

    OutputDebugStringA("[Mupen64Plus] ");
    OutputDebugStringA(message);
    OutputDebugStringA("\n");
}

__declspec(dllexport) void *__cdecl retro_log_bridge_get_callback(void)
{
    return (void *)(retro_log_printf_t)retro_log_bridge_callback;
}
