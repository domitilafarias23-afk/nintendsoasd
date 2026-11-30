using System.Collections.Concurrent;
using System.Diagnostics;

namespace N64Emulator.Windows;

internal sealed class EmulationLoop : IDisposable
{
    private readonly RetroCore _core;
    private readonly ConcurrentQueue<Action> _commands = new();
    private readonly AutoResetEvent _wake = new(false);
    private readonly ManualResetEventSlim _initialized = new(false);
    private Thread? _thread;
    private volatile bool _running;
    private volatile bool _paused;
    private Exception? _startupException;
    private long _frameTimeBits;

    public bool IsPaused => _paused;
    public double FrameTimeMilliseconds => BitConverter.Int64BitsToDouble(Interlocked.Read(ref _frameTimeBits));
    public event Action<Exception>? Faulted;

    public EmulationLoop(RetroCore core) => _core = core;

    // Initialize, load the ROM and run every frame on this same thread.
    // Libretro cores are not guaranteed to be thread-safe across lifecycle calls.
    public void Start(Action initialize)
    {
        if (_running) return;

        _startupException = null;
        _initialized.Reset();
        _running = true;
        _thread = new Thread(() => Loop(initialize))
        {
            IsBackground = true,
            Name = "N64 emulation thread",
            Priority = ThreadPriority.Normal
        };
        _thread.Start();

        // Keep the UI flow synchronous until the core has finished loading.
        // The native core is already running on its dedicated emulation thread.
        _initialized.Wait();
        if (_startupException is not null)
            throw new InvalidOperationException("Não foi possível inicializar o núcleo do Nintendo 64.", _startupException);
    }

    public void SetPaused(bool paused)
    {
        _paused = paused;
        _wake.Set();
    }

    public Task<T> InvokeAsync<T>(Func<T> action)
    {
        if (!_running)
            return Task.FromException<T>(new InvalidOperationException("O emulador não está em execução."));

        var completion = new TaskCompletionSource<T>(TaskCreationOptions.RunContinuationsAsynchronously);
        _commands.Enqueue(() =>
        {
            try { completion.TrySetResult(action()); }
            catch (Exception ex) { completion.TrySetException(ex); }
        });
        _wake.Set();
        return completion.Task;
    }

    private void Loop(Action initialize)
    {
        bool startupSucceeded = false;
        try
        {
            initialize();
            startupSucceeded = true;
            _initialized.Set();

            long frameTicks = Math.Max(1, (long)(Stopwatch.Frequency / Math.Clamp(_core.TargetFPS, 30, 60)));
            long deadline = Stopwatch.GetTimestamp();

            while (_running)
            {
                while (_commands.TryDequeue(out Action? command))
                    command();

                if (!_running) break;

                if (_paused)
                {
                    _wake.WaitOne(100);
                    deadline = Stopwatch.GetTimestamp();
                    continue;
                }

                long frameStart = Stopwatch.GetTimestamp();
                _core.RunFrame();
                long frameEnd = Stopwatch.GetTimestamp();
                double frameMs = (frameEnd - frameStart) * 1000.0 / Stopwatch.Frequency;
                Interlocked.Exchange(ref _frameTimeBits, BitConverter.DoubleToInt64Bits(frameMs));

                deadline += frameTicks;
                long remaining = deadline - Stopwatch.GetTimestamp();
                if (remaining > 0)
                {
                    int waitMs = Math.Clamp((int)(remaining * 1000.0 / Stopwatch.Frequency), 1, 10);
                    _wake.WaitOne(waitMs);
                }
                else if (remaining < -frameTicks * 3)
                {
                    deadline = Stopwatch.GetTimestamp();
                }
            }
        }
        catch (Exception ex)
        {
            _running = false;
            if (!startupSucceeded)
            {
                _startupException = ex;
                // A partially initialized core must be torn down on the same thread.
                try { _core.Dispose(); } catch { }
                _initialized.Set();
            }
            else
            {
                try { Faulted?.Invoke(ex); } catch { }
            }
        }
    }

    public void Stop(Action? shutdown = null)
    {
        Thread? thread = _thread;

        // Run retro_unload_game/retro_deinit on the emulation thread before it exits.
        if (shutdown is not null && _running && thread is not null && thread != Thread.CurrentThread)
        {
            try
            {
                InvokeAsync(() =>
                {
                    // Stop the frame loop before unloading native code. Otherwise
                    // the worker could start one more retro_run after Dispose().
                    _running = false;
                    shutdown();
                    return true;
                }).GetAwaiter().GetResult();
            }
            catch { }
        }

        _running = false;
        _wake.Set();

        if (thread is not null && thread != Thread.CurrentThread)
            thread.Join();

        _thread = null;
    }

    public void Dispose()
    {
        Stop();
        _wake.Dispose();
        _initialized.Dispose();
    }
}
