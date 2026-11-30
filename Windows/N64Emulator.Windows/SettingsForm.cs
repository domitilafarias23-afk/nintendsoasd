namespace N64Emulator.Windows;

internal sealed class SettingsForm : Form
{
    private readonly CheckBox _hud = new() { Text = "Mostrar HUD durante o jogo" };
    private readonly CheckBox _fps = new() { Text = "FPS" };
    private readonly CheckBox _ram = new() { Text = "RAM usada e pico" };
    private readonly CheckBox _cpu = new() { Text = "Uso de CPU" };
    private readonly CheckBox _frameTime = new() { Text = "Tempo por quadro" };
    private readonly CheckBox _analog = new() { Text = "Eixos do analógico (WASD)" };
    private readonly RadioButton _fast = new() { Text = "Máximo desempenho (sem filtro)" };
    private readonly RadioButton _filtered = new() { Text = "Imagem filtrada" };

    public AppSettings Result { get; }

    public SettingsForm(AppSettings current)
    {
        Result = current.Copy();
        Text = "Configurações do N64 Emulator";
        StartPosition = FormStartPosition.CenterParent;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        MinimizeBox = false;
        ClientSize = new Size(480, 430);
        BackColor = Color.FromArgb(22, 27, 38);
        ForeColor = Color.White;
        Font = new Font("Segoe UI", 10);

        Controls.Add(new Label
        {
            Text = "DESEMPENHO E MONITORAMENTO",
            Font = new Font("Segoe UI", 13, FontStyle.Bold),
            ForeColor = Color.FromArgb(90, 205, 255),
            AutoSize = true,
            Location = new Point(22, 18)
        });

        _hud.Checked = current.ShowHUD;
        _fps.Checked = current.ShowFPS;
        _ram.Checked = current.ShowRAM;
        _cpu.Checked = current.ShowCPU;
        _frameTime.Checked = current.ShowFrameTime;
        _analog.Checked = current.ShowAnalog;
        _fast.Checked = current.FastRenderer;
        _filtered.Checked = !current.FastRenderer;

        var perfGroup = new GroupBox
        {
            Text = "Indicadores que aparecem na tela",
            ForeColor = Color.White,
            Location = new Point(22, 62),
            Size = new Size(436, 190)
        };
        Controls.Add(perfGroup);

        AddCheck(perfGroup, _hud, 18, 26, true);
        AddCheck(perfGroup, _fps, 18, 62);
        AddCheck(perfGroup, _ram, 225, 62);
        AddCheck(perfGroup, _cpu, 18, 100);
        AddCheck(perfGroup, _frameTime, 225, 100);
        AddCheck(perfGroup, _analog, 18, 138);

        var graphicsGroup = new GroupBox
        {
            Text = "Perfil gráfico",
            ForeColor = Color.White,
            Location = new Point(22, 265),
            Size = new Size(436, 94)
        };
        Controls.Add(graphicsGroup);

        _fast.ForeColor = Color.White;
        _filtered.ForeColor = Color.White;
        _fast.Location = new Point(18, 27);
        _filtered.Location = new Point(18, 57);
        graphicsGroup.Controls.Add(_fast);
        graphicsGroup.Controls.Add(_filtered);

        Controls.Add(new Label
        {
            Text = "O perfil escolhido é aplicado quando um jogo é aberto novamente.",
            ForeColor = Color.Silver,
            AutoSize = true,
            Location = new Point(22, 368)
        });

        var ok = new Button
        {
            Text = "SALVAR",
            DialogResult = DialogResult.OK,
            BackColor = Color.FromArgb(0, 150, 210),
            ForeColor = Color.White,
            FlatStyle = FlatStyle.Flat,
            Location = new Point(340, 390),
            Size = new Size(118, 30)
        };
        ok.Click += (_, _) =>
        {
            Result.ShowHUD = _hud.Checked;
            Result.ShowFPS = _fps.Checked;
            Result.ShowRAM = _ram.Checked;
            Result.ShowCPU = _cpu.Checked;
            Result.ShowFrameTime = _frameTime.Checked;
            Result.ShowAnalog = _analog.Checked;
            Result.FastRenderer = _fast.Checked || !_filtered.Checked;
        };
        Controls.Add(ok);
        AcceptButton = ok;
    }

    private static void AddCheck(Control parent, CheckBox check, int x, int y, bool bold = false)
    {
        check.ForeColor = Color.White;
        check.BackColor = Color.Transparent;
        check.Location = new Point(x, y);
        check.AutoSize = true;
        if (bold) check.Font = new Font("Segoe UI", 10, FontStyle.Bold);
        parent.Controls.Add(check);
    }
}
