using System.Collections.Concurrent;
using System.Diagnostics;

namespace N64Emulator.Windows;

internal sealed class EmulationLoop : IDisposable
{
    private readonly RetroCore _core;
    private readonly ConcurrentQueue<Action> _commands = new();
    private readonly AutoResetEvent _wake = new(false);
    private Thread? _thread;
    private volatile bool _running;
    private volatile bool _paused;
    private long _frameTimeBits;

    public bool IsPaused => _paused;
    public double FrameTimeMilliseconds => BitConverter.Int64BitsToDouble(Interlocked.Read(ref _frameTimeBits));
    public event Action<Exception>? Faulted;

    public EmulationLoop(RetroCore core) => _core = core;

    public void Start()
    {
        if (_running) return;
        _running = true;
        _thread = new Thread(Loop)
        {
            IsBackground = true,
            Name = "N64 emulation thread",
            // Do not starve Windows or other applications on older PCs.
            Priority = ThreadPriority.Normal
        };
        _thread.Start();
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

    private void Loop()
    {
        try
        {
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
                    // Yield the CPU instead of busy-spinning; this matters on low-end PCs.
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
            try { Faulted?.Invoke(ex); } catch { }
        }
    }

    public void Stop()
    {
        _running = false;
        _wake.Set();

        Thread? thread = _thread;
        if (thread is not null && thread != Thread.CurrentThread)
        {
            // Never unload the native core while retro_run may still be executing.
            // A timed join here could dispose the DLL underneath the emulation thread.
            thread.Join();
        }
        _thread = null;
    }

    public void Dispose()
    {
        Stop();
        _wake.Dispose();
    }
}