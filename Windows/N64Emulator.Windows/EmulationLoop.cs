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

    public EmulationLoop(RetroCore core) => _core = core;

    public void Start()
    {
        if (_running) return;
        _running = true;
        _thread = new Thread(Loop)
        {
            IsBackground = true,
            Name = "N64 emulation thread",
            Priority = ThreadPriority.AboveNormal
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
        long frameTicks = Math.Max(1, (long)(Stopwatch.Frequency / Math.Clamp(_core.TargetFPS, 30, 120)));
        long deadline = Stopwatch.GetTimestamp();

        while (_running)
        {
            while (_commands.TryDequeue(out Action? command))
                command();

            if (!_running) break;

            if (_paused)
            {
                _wake.WaitOne(60);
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
                int sleepMs = (int)(remaining * 1000.0 / Stopwatch.Frequency);
                if (sleepMs > 1)
                    _wake.WaitOne(sleepMs - 1);

                while (_running && deadline > Stopwatch.GetTimestamp())
                    Thread.SpinWait(64);
            }
            else if (remaining < -frameTicks * 3)
            {
                deadline = Stopwatch.GetTimestamp();
            }
        }

        while (_commands.TryDequeue(out Action? pending))
            pending();
    }

    public void Stop()
    {
        if (!_running) return;
        _running = false;
        _wake.Set();
        if (_thread is not null && _thread != Thread.CurrentThread)
            _thread.Join(TimeSpan.FromSeconds(5));
        _thread = null;
    }

    public void Dispose()
    {
        Stop();
        _wake.Dispose();
    }
}
