#include <windows.h>
#include <stdarg.h>
#include <stdio.h>

typedef void (__cdecl *retro_log_printf_t)(int level, const char *format, ...);
typedef void (__cdecl *retro_void_callback_t)(void);
typedef void (__cdecl *retro_void_arg_callback_t)(void *argument);
typedef unsigned char (__cdecl *retro_bool_arg_callback_t)(void *argument);

static EXCEPTION_POINTERS *g_last_exception = NULL;

static int __cdecl capture_exception(EXCEPTION_POINTERS *info)
{
    g_last_exception = info;
    return EXCEPTION_EXECUTE_HANDLER;
}

static unsigned long finish_exception(
    unsigned long exception_code,
    void **exception_address,
    void **stack_frames,
    unsigned long stack_capacity,
    unsigned long *stack_count)
{
    if (exception_address)
        *exception_address = (g_last_exception && g_last_exception->ExceptionRecord)
            ? g_last_exception->ExceptionRecord->ExceptionAddress : NULL;

    if (stack_count)
        *stack_count = 0;

    if (stack_frames && stack_capacity > 0 && stack_count)
    {
        ULONG capacity = stack_capacity > 32 ? 32 : stack_capacity;
        USHORT count = CaptureStackBackTrace(0, capacity, stack_frames, NULL);
        *stack_count = count;
    }

    return exception_code;
}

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

__declspec(dllexport) unsigned long __cdecl retro_log_bridge_invoke_void(
    void *function,
    void **exception_address,
    void **stack_frames,
    unsigned long stack_capacity,
    unsigned long *stack_count)
{
    g_last_exception = NULL;
    if (exception_address) *exception_address = NULL;
    if (stack_count) *stack_count = 0;
    if (function == NULL)
        return ERROR_INVALID_PARAMETER;

    __try
    {
        ((retro_void_callback_t)function)();
        return 0;
    }
    __except(capture_exception(GetExceptionInformation()))
    {
        return finish_exception(GetExceptionCode(), exception_address, stack_frames,
            stack_capacity, stack_count);
    }
}

__declspec(dllexport) unsigned long __cdecl retro_log_bridge_invoke_void_arg(
    void *function,
    void *argument,
    void **exception_address,
    void **stack_frames,
    unsigned long stack_capacity,
    unsigned long *stack_count)
{
    g_last_exception = NULL;
    if (exception_address) *exception_address = NULL;
    if (stack_count) *stack_count = 0;
    if (function == NULL)
        return ERROR_INVALID_PARAMETER;

    __try
    {
        ((retro_void_arg_callback_t)function)(argument);
        return 0;
    }
    __except(capture_exception(GetExceptionInformation()))
    {
        return finish_exception(GetExceptionCode(), exception_address, stack_frames,
            stack_capacity, stack_count);
    }
}

__declspec(dllexport) unsigned long __cdecl retro_log_bridge_invoke_bool_arg(
    void *function,
    void *argument,
    int *result,
    void **exception_address,
    void **stack_frames,
    unsigned long stack_capacity,
    unsigned long *stack_count)
{
    g_last_exception = NULL;
    if (result) *result = 0;
    if (exception_address) *exception_address = NULL;
    if (stack_count) *stack_count = 0;
    if (function == NULL || result == NULL)
        return ERROR_INVALID_PARAMETER;

    __try
    {
        *result = ((retro_bool_arg_callback_t)function)(argument) ? 1 : 0;
        return 0;
    }
    __except(capture_exception(GetExceptionInformation()))
    {
        return finish_exception(GetExceptionCode(), exception_address, stack_frames,
            stack_capacity, stack_count);
    }
}
