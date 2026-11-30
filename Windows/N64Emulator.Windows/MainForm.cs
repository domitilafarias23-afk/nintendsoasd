using System.Diagnostics;
using System.IO.Compression;
using System.Runtime.InteropServices;
using System.Text;

namespace N64Emulator.Windows;

internal sealed class MainForm : Form
{
    [StructLayout(LayoutKind.Sequential)]
    private struct MemoryStatusEx
    {
        public uint Length;
        public uint MemoryLoad;
        public ulong TotalPhys;
        public ulong AvailPhys;
        public ulong TotalPageFile;
        public ulong AvailPageFile;
        public ulong TotalVirtual;
        public ulong AvailVirtual;
        public ulong AvailExtendedVirtual;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GlobalMemoryStatusEx(ref MemoryStatusEx buffer);

    private readonly KeyboardState _keyboard = new();
    private readonly AppSettings _settings = AppSettings.Load();
    private readonly Process _process = Process.GetCurrentProcess();

    private readonly FrameSurface _frameSurface = new();
    private readonly Label _hud = new();
    private readonly ToolStripStatusLabel _status = new("Pronto — abra uma ROM N64.");
    private readonly System.Windows.Forms.Timer _paintTimer = new() { Interval = 33 };
    private readonly System.Windows.Forms.Timer _metricsTimer = new() { Interval = 1000 };

    private RetroCore? _core;
    private EmulationLoop? _loop;
    private string? _currentRomPath;
    private string? _saveDirectory;
    private Button? _saveButton;
    private Button? _pauseButton;
    private long _videoFrames;
    private long _lastVideoFrames;
    private DateTime _lastMetricsAt = DateTime.UtcNow;
    private TimeSpan _lastCpuTime;
    private bool _hasRunMetrics;
    private bool _coreFaulted;

    public MainForm()
    {
        Text = "N64 Emulator — Windows";
        StartPosition = FormStartPosition.CenterScreen;
        ClientSize = new Size(1180, 760);
        MinimumSize = new Size(820, 560);
        BackColor = Color.FromArgb(10, 13, 20);
        ForeColor = Color.White;
        Font = new Font("Segoe UI", 9);
        KeyPreview = true;
        AllowDrop = true;

        BuildLayout();
        WireEvents();

        _process.Refresh();
        _lastCpuTime = _process.TotalProcessorTime;
        _paintTimer.Start();
        _metricsTimer.Start();
    }

    private void BuildLayout()
    {
        var shell = new TableLayoutPanel
        {
            Dock = DockStyle.Fill,
            RowCount = 3,
            ColumnCount = 1,
            BackColor = Color.FromArgb(10, 13, 20)
        };
        shell.RowStyles.Add(new RowStyle(SizeType.Absolute, 48));
        shell.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        shell.RowStyles.Add(new RowStyle(SizeType.Absolute, 25));
        Controls.Add(shell);

        var toolbar = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill,
            FlowDirection = FlowDirection.LeftToRight,
            WrapContents = false,
            Padding = new Padding(10, 7, 8, 4),
            BackColor = Color.FromArgb(22, 29, 42)
        };
        shell.Controls.Add(toolbar, 0, 0);

        var open = MakeToolButton("ABRIR ROM", "📂");
        open.Click += (_, _) => OpenRomDialog();
        toolbar.Controls.Add(open);

        _saveButton = MakeToolButton("SAVE STATES", "▣");
        _saveButton.Enabled = false;
        _saveButton.Click += (_, _) => OpenSaveStates();
        toolbar.Controls.Add(_saveButton);

        var settings = MakeToolButton("CONFIGURAÇÕES", "⚙");
        settings.Click += (_, _) => OpenSettings();
        toolbar.Controls.Add(settings);

        var controls = MakeToolButton("TECLAS", "⌨");
        controls.Click += (_, _) => ShowControls();
        toolbar.Controls.Add(controls);

        _pauseButton = MakeToolButton("PAUSAR", "Ⅱ");
        _pauseButton.Enabled = false;
        _pauseButton.Click += (_, _) => TogglePause();
        toolbar.Controls.Add(_pauseButton);

        var display = new Panel { Dock = DockStyle.Fill, BackColor = Color.Black };
        shell.Controls.Add(display, 0, 1);

        display.Controls.Add(_frameSurface);
        _hud.AutoSize = true;
        _hud.MaximumSize = new Size(500, 0);
        _hud.BackColor = Color.FromArgb(190, 15, 20, 29);
        _hud.ForeColor = Color.White;
        _hud.Font = new Font("Consolas", 9, FontStyle.Bold);
        _hud.Padding = new Padding(10, 8, 10, 8);
        _hud.Location = new Point(13, 13);
        _hud.Visible = _settings.ShowHUD;
        display.Controls.Add(_hud);
        _hud.BringToFront();

        var statusStrip = new StatusStrip
        {
            Dock = DockStyle.Fill,
            BackColor = Color.FromArgb(22, 29, 42),
            ForeColor = Color.Gainsboro,
            SizingGrip = false
        };
        statusStrip.Items.Add(_status);
        shell.Controls.Add(statusStrip, 0, 2);
    }

    private static Button MakeToolButton(string text, string icon)
    {
        return new Button
        {
            Text = $"{icon}  {text}",
            AutoSize = true,
            Height = 32,
            MinimumSize = new Size(118, 30),
            FlatStyle = FlatStyle.Flat,
            BackColor = Color.FromArgb(42, 55, 75),
            ForeColor = Color.White,
            Font = new Font("Segoe UI", 8.5f, FontStyle.Bold),
            Margin = new Padding(4, 0, 4, 0),
            Cursor = Cursors.Hand,
            TabStop = false
        };
    }

    private void WireEvents()
    {
        KeyDown += MainFormKeyDown;
        KeyUp += MainFormKeyUp;
        Deactivate += (_, _) => _keyboard.Clear();

        DragEnter += (_, e) =>
        {
            if (e.Data?.GetDataPresent(DataFormats.FileDrop) == true)
                e.Effect = DragDropEffects.Copy;
        };
        DragDrop += (_, e) =>
        {
            if (e.Data?.GetData(DataFormats.FileDrop) is string[] files && files.Length > 0)
                LoadRomFromPath(files[0]);
        };

        _paintTimer.Tick += (_, _) => _frameSurface.Invalidate();
        _metricsTimer.Tick += (_, _) => UpdatePerformanceHud();
        FormClosing += (_, _) => StopCurrentGame();
    }

    private void MainFormKeyDown(object? sender, KeyEventArgs e)
    {
        if (e.KeyCode == Keys.F1)
        {
            _settings.ShowHUD = !_settings.ShowHUD;
            _hud.Visible = _settings.ShowHUD;
            _settings.Save();
            e.Handled = true;
            e.SuppressKeyPress = true;
            return;
        }

        if (e.KeyCode == Keys.F2)
        {
            ShowControls();
            e.Handled = true;
            e.SuppressKeyPress = true;
            return;
        }

        _keyboard.SetKey(e.KeyCode, true);

        // Do not let Enter/Space activate whichever toolbar button has focus.
        // The same key event is still recorded above and reaches the N64 core.
        if (IsEmulatorKey(e.KeyCode))
        {
            e.Handled = true;
            e.SuppressKeyPress = true;
        }
    }

    private void MainFormKeyUp(object? sender, KeyEventArgs e)
    {
        _keyboard.SetKey(e.KeyCode, false);
        if (IsEmulatorKey(e.KeyCode))
        {
            e.Handled = true;
            e.SuppressKeyPress = true;
        }
    }

    private static bool IsEmulatorKey(Keys key) =>
        key is Keys.W or Keys.A or Keys.S or Keys.D
            or Keys.Space or Keys.ControlKey or Keys.Z
            or Keys.I or Keys.J or Keys.K or Keys.L
            or Keys.Q or Keys.E or Keys.Enter
            or Keys.Up or Keys.Down or Keys.Left or Keys.Right;

    private void OpenRomDialog()
    {
        using var dialog = new OpenFileDialog
        {
            Title = "Escolher ROM de Nintendo 64",
            Filter = "ROMs N64 (*.z64;*.n64;*.v64;*.zip)|*.z64;*.n64;*.v64;*.zip|Todos os arquivos (*.*)|*.*",
            CheckFileExists = true
        };
        if (dialog.ShowDialog(this) == DialogResult.OK)
            LoadRomFromPath(dialog.FileName);
    }

    private void LoadRomFromPath(string sourcePath)
    {
        try
        {
            string romPath = ImportRom(sourcePath);
            StopCurrentGame();

            _status.Text = "Carregando Mupen64Plus-Next...";
            Application.DoEvents();

            byte[] romBytes = File.ReadAllBytes(romPath);
            var core = new RetroCore(_keyboard, _settings.FastRenderer);
            _core = core;
            core.FrameAvailable += (pixels, width, height, pitch) =>
            {
                Interlocked.Increment(ref _videoFrames);
                _frameSurface.SubmitFrame(pixels, width, height, pitch);
            };

            var loop = new EmulationLoop(core);
            _loop = loop;
            loop.Faulted += ex =>
            {
                if (!IsHandleCreated || IsDisposed) return;
                try
                {
                    BeginInvoke(new Action(() =>
                    {
                        _coreFaulted = true;
                        _status.Text = "Falha nativa no núcleo. Consulte o diagnóstico.";
                        string logPath = WriteCrashReport(ex);
                        MessageBox.Show(this,
                            "O núcleo do jogo parou de executar. Não fechei o programa para você poder conferir o diagnóstico.\\n\\n" +
                            "Relatório: " + logPath + "\\n\\n" + ex.Message,
                            "Falha ao executar a ROM", MessageBoxButtons.OK, MessageBoxIcon.Error);
                        _pauseButton!.Enabled = false;
                    }));
                }
                catch { }
            };
            // Libretro lifecycle calls and retro_run must stay on one thread.
            // The worker initializes/loads the core before it starts its frame loop.
            loop.Start(() => core.LoadRom(romPath, romBytes));

            _currentRomPath = romPath;
            _saveDirectory = BuildSaveDirectory(romPath);
            Directory.CreateDirectory(_saveDirectory);

            _coreFaulted = false;
            _videoFrames = 0;
            _lastVideoFrames = 0;
            _lastMetricsAt = DateTime.UtcNow;
            _hasRunMetrics = false;

            _saveButton!.Enabled = true;
            _pauseButton!.Enabled = true;
            _pauseButton.Text = "Ⅱ  PAUSAR";
            _status.Text = $"Em execução: {Path.GetFileName(romPath)} · {core.TargetFPS:0.#} Hz";
            if (!string.IsNullOrWhiteSpace(core.AudioError))
                _status.Text += " · áudio indisponível";

            // Keep gameplay input focused on the video surface after loading.
            _frameSurface.Focus();
        }
        catch (Exception ex)
        {
            StopCurrentGame();
            string reportPath = string.Empty;
            try { reportPath = WriteCrashReport(ex); } catch { }
            string detail = string.IsNullOrWhiteSpace(reportPath)
                ? ex.ToString()
                : ex.Message + Environment.NewLine + Environment.NewLine + "Diagnóstico salvo em:" +
                  Environment.NewLine + reportPath;
            MessageBox.Show(this, detail, "Erro ao abrir jogo", MessageBoxButtons.OK, MessageBoxIcon.Error);
            _status.Text = "Não foi possível abrir a ROM.";
        }
    }

    private static string ImportRom(string sourcePath)
    {
        string extension = Path.GetExtension(sourcePath).ToLowerInvariant();
        string folder = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "N64 Emulator", "ROMs");
        Directory.CreateDirectory(folder);

        if (extension == ".zip")
        {
            using var archive = ZipFile.OpenRead(sourcePath);
            var entry = archive.Entries.FirstOrDefault(e =>
                !string.IsNullOrEmpty(e.Name) &&
                new[] { ".z64", ".n64", ".v64" }.Contains(Path.GetExtension(e.Name).ToLowerInvariant()));

            if (entry is null) throw new InvalidDataException("O ZIP não contém uma ROM .z64, .n64 ou .v64.");
            if (entry.Length <= 0 || entry.Length > 128L * 1024L * 1024L)
                throw new InvalidDataException("A ROM precisa ter até 128 MiB.");

            string target = Path.Combine(folder,
                SafeName(Path.GetFileNameWithoutExtension(entry.Name)) +
                Path.GetExtension(entry.Name).ToLowerInvariant());
            using var input = entry.Open();
            using var output = File.Create(target);
            input.CopyTo(output);
            return target;
        }

        if (!new[] { ".z64", ".n64", ".v64" }.Contains(extension))
            throw new InvalidDataException("Escolha uma ROM .z64, .n64, .v64 ou um ZIP com uma dessas ROMs.");

        var file = new FileInfo(sourcePath);
        if (file.Length <= 0 || file.Length > 128L * 1024L * 1024L)
            throw new InvalidDataException("A ROM precisa ter até 128 MiB.");

        string destination = Path.Combine(folder, SafeName(Path.GetFileNameWithoutExtension(sourcePath)) + extension);
        File.Copy(sourcePath, destination, true);
        return destination;
    }

    private static string SafeName(string name)
    {
        var invalid = Path.GetInvalidFileNameChars();
        var result = new StringBuilder(name.Length);
        foreach (char c in name)
            result.Append(invalid.Contains(c) ? '_' : c);
        return result.Length == 0 ? "Nintendo-64-Game" : result.ToString();
    }

    private static string BuildSaveDirectory(string romPath)
    {
        string root = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "N64 Emulator", "Save States");
        return Path.Combine(root, SafeName(Path.GetFileNameWithoutExtension(romPath)));
    }

    private void TogglePause()
    {
        if (_loop is null) return;
        _loop.SetPaused(!_loop.IsPaused);
        _pauseButton!.Text = _loop.IsPaused ? "▶  CONTINUAR" : "Ⅱ  PAUSAR";
        _status.Text = _loop.IsPaused ? "Jogo pausado." : "Jogo em execução.";

        // A mouse click on the pause button must not leave keyboard focus there.
        _frameSurface.Focus();
    }

    private void OpenSettings()
    {
        bool before = _settings.FastRenderer;
        using var form = new SettingsForm(_settings);
        if (form.ShowDialog(this) != DialogResult.OK) return;

        AppSettings updated = form.Result;
        _settings.ShowHUD = updated.ShowHUD;
        _settings.ShowFPS = updated.ShowFPS;
        _settings.ShowRAM = updated.ShowRAM;
        _settings.ShowCPU = updated.ShowCPU;
        _settings.ShowFrameTime = updated.ShowFrameTime;
        _settings.ShowAnalog = updated.ShowAnalog;
        _settings.FastRenderer = updated.FastRenderer;
        _settings.Save();
        _hud.Visible = _settings.ShowHUD;

        if (before != _settings.FastRenderer && _core is not null)
            MessageBox.Show(this, "O perfil gráfico novo será usado quando você abrir o próximo jogo.",
                "Perfil atualizado", MessageBoxButtons.OK, MessageBoxIcon.Information);
    }

    private void ShowControls()
    {
        const string message =
            "CONTROLES — SUPER MARIO 64\n\n" +
            "W A S D      Movimento analógico 360°\n" +
            "ESPAÇO       Pular (A)\n" +
            "CTRL         Soco/ataque (B)\n" +
            "Z            Agachar/segurar (Z)\n" +
            "I J K L      C-Buttons / câmera\n" +
            "Q / E        L / R\n" +
            "ENTER        START\n" +
            "SETAS        D-Pad\n\n" +
            "F1           Mostrar/ocultar HUD\n" +
            "F2           Esta tela";
        MessageBox.Show(this, message, "Teclas do emulador", MessageBoxButtons.OK, MessageBoxIcon.Information);
    }

    private void OpenSaveStates()
    {
        if (_loop is null || _core is null || _saveDirectory is null) return;

        bool wasPaused = _loop.IsPaused;
        _loop.SetPaused(true);
        using var form = new SaveStatesForm(_saveDirectory, SaveSlotAsync, LoadSlotAsync);
        form.ShowDialog(this);
        if (!wasPaused && _loop is not null)
            _loop.SetPaused(false);
    }

    private async Task SaveSlotAsync(int slot)
    {
        EmulationLoop? loop = _loop;
        RetroCore? core = _core;
        string? directory = _saveDirectory;
        if (loop is null || core is null || directory is null)
            throw new InvalidOperationException("Abra um jogo antes de salvar.");

        byte[] state = await loop.InvokeAsync(() => core.Serialize());
        Directory.CreateDirectory(directory);
        await File.WriteAllBytesAsync(Path.Combine(directory, $"Slot-{slot}.state"), state);

        using Bitmap? image = _frameSurface.CreateSnapshot();
        if (image is not null)
            image.Save(Path.Combine(directory, $"Slot-{slot}.png"), System.Drawing.Imaging.ImageFormat.Png);
    }

    private async Task LoadSlotAsync(int slot)
    {
        EmulationLoop? loop = _loop;
        RetroCore? core = _core;
        string? directory = _saveDirectory;
        if (loop is null || core is null || directory is null)
            throw new InvalidOperationException("Abra um jogo antes de carregar.");

        string path = Path.Combine(directory, $"Slot-{slot}.state");
        if (!File.Exists(path)) throw new FileNotFoundException("Este slot está vazio.");
        byte[] state = await File.ReadAllBytesAsync(path);
        await loop.InvokeAsync(() =>
        {
            core.Unserialize(state);
            return true;
        });
    }

    private void UpdatePerformanceHud()
    {
        if (_core is null || _loop is null || !_settings.ShowHUD || _coreFaulted) return;

        DateTime now = DateTime.UtcNow;
        double elapsed = Math.Max(0.1, (now - _lastMetricsAt).TotalSeconds);
        long frames = Interlocked.Read(ref _videoFrames);
        double fps = (frames - _lastVideoFrames) / elapsed;
        _lastVideoFrames = frames;
        _lastMetricsAt = now;

        _process.Refresh();
        TimeSpan cpuNow = _process.TotalProcessorTime;
        double cpu = _hasRunMetrics
            ? Math.Max(0, (cpuNow - _lastCpuTime).TotalSeconds / elapsed / Environment.ProcessorCount * 100.0)
            : 0;
        _lastCpuTime = cpuNow;
        _hasRunMetrics = true;

        double ramMB = _process.WorkingSet64 / 1048576.0;
        double peakMB = _process.PeakWorkingSet64 / 1048576.0;
        var memory = new MemoryStatusEx { Length = (uint)Marshal.SizeOf<MemoryStatusEx>() };
        double totalRamMB = GlobalMemoryStatusEx(ref memory) ? memory.TotalPhys / 1048576.0 : 0;
        var stick = _keyboard.LeftStick();

        var lines = new List<string>();
        if (_settings.ShowFPS) lines.Add($"FPS        {fps,6:0.0} / 60");
        if (_settings.ShowFrameTime) lines.Add($"FRAME      {_loop.FrameTimeMilliseconds,6:0.00} ms");
        if (_settings.ShowCPU) lines.Add($"CPU APP    {cpu,6:0}%");
        if (_settings.ShowRAM)
        {
            lines.Add($"RAM APP    {ramMB,6:0} MB");
            lines.Add($"PICO RAM   {peakMB,6:0} MB");
            if (totalRamMB > 0) lines.Add($"RAM PC     {totalRamMB,6:0} MB");
        }
        if (_settings.ShowAnalog) lines.Add($"STICK X/Y  {stick.X,6} / {stick.Y}");

        _hud.Text = string.Join(Environment.NewLine, lines);
        _status.Text = _loop.IsPaused
            ? "PAUSADO"
            : $"Em execução: {Path.GetFileName(_currentRomPath)}";
    }

    private static string WriteCrashReport(Exception exception)
    {
        string folder = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "N64 Emulator", "Logs");
        Directory.CreateDirectory(folder);
        string path = Path.Combine(folder, "emulator-error-" + DateTime.Now.ToString("yyyyMMdd-HHmmss") + ".txt");
        File.WriteAllText(path,
            "N64 Emulator diagnostic report\r\n" +
            "Date: " + DateTime.Now.ToString("O") + "\r\n" +
            "OS: " + Environment.OSVersion + "\r\n" +
            "64-bit process: " + Environment.Is64BitProcess + "\r\n\r\n" +
            exception);
        return path;
    }

    private void StopCurrentGame()
    {
        EmulationLoop? loop = _loop;
        RetroCore? core = _core;
        try
        {
            if (loop is not null)
            {
                loop.Stop(() => core?.Dispose());
                loop.Dispose();
            }
            else
            {
                core?.Dispose();
            }
        }
        catch { }

        _loop = null;
        _core = null;

        if (_saveButton is not null) _saveButton.Enabled = false;
        if (_pauseButton is not null)
        {
            _pauseButton.Enabled = false;
            _pauseButton.Text = "Ⅱ  PAUSAR";
        }
        _currentRomPath = null;
        _saveDirectory = null;
        _keyboard.Clear();
    }

    protected override void OnFormClosed(FormClosedEventArgs e)
    {
        _paintTimer.Stop();
        _metricsTimer.Stop();
        StopCurrentGame();
        _process.Dispose();
        base.OnFormClosed(e);
    }
}
