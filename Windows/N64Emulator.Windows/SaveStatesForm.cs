namespace N64Emulator.Windows;

internal sealed class SaveStatesForm : Form
{
    private readonly string _directory;
    private readonly Func<int, Task> _save;
    private readonly Func<int, Task> _load;
    private readonly Label[] _labels = new Label[5];
    private readonly PictureBox[] _pictures = new PictureBox[5];
    private readonly Button[] _loadButtons = new Button[5];

    public SaveStatesForm(string directory, Func<int, Task> save, Func<int, Task> load)
    {
        _directory = directory;
        _save = save;
        _load = load;

        Text = "Save States — N64 Emulator";
        StartPosition = FormStartPosition.CenterParent;
        ClientSize = new Size(960, 360);
        MinimumSize = new Size(850, 340);
        BackColor = Color.FromArgb(18, 23, 33);
        ForeColor = Color.White;
        Font = new Font("Segoe UI", 9);

        Controls.Add(new Label
        {
            Text = "SAVE STATES  ·  5 SLOTS",
            Font = new Font("Segoe UI", 15, FontStyle.Bold),
            ForeColor = Color.FromArgb(90, 205, 255),
            AutoSize = true,
            Location = new Point(20, 15)
        });

        var grid = new TableLayoutPanel
        {
            Location = new Point(18, 56),
            Size = new Size(924, 245),
            ColumnCount = 5,
            RowCount = 1,
            BackColor = Color.Transparent
        };
        for (int i = 0; i < 5; i++)
        {
            grid.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 20));
            grid.Controls.Add(CreateSlotCard(i + 1), i, 0);
        }
        Controls.Add(grid);

        var close = new Button
        {
            Text = "FECHAR",
            BackColor = Color.FromArgb(48, 60, 78),
            ForeColor = Color.White,
            FlatStyle = FlatStyle.Flat,
            Location = new Point(820, 313),
            Size = new Size(122, 30)
        };
        close.Click += (_, _) => Close();
        Controls.Add(close);

        RefreshSlots();
    }

    private Control CreateSlotCard(int slot)
    {
        var card = new Panel
        {
            Dock = DockStyle.Fill,
            Margin = new Padding(5),
            BackColor = Color.FromArgb(31, 39, 54)
        };

        card.Controls.Add(new Label
        {
            Text = $"SLOT {slot}",
            ForeColor = Color.White,
            Font = new Font("Segoe UI", 10, FontStyle.Bold),
            Dock = DockStyle.Top,
            Height = 25,
            TextAlign = ContentAlignment.MiddleLeft,
            Padding = new Padding(7, 0, 0, 0)
        });

        var picture = new PictureBox
        {
            Dock = DockStyle.Top,
            Height = 105,
            BackColor = Color.FromArgb(12, 16, 24),
            SizeMode = PictureBoxSizeMode.Zoom
        };
        _pictures[slot - 1] = picture;
        card.Controls.Add(picture);

        var label = new Label
        {
            Text = "VAZIO",
            Dock = DockStyle.Top,
            Height = 29,
            ForeColor = Color.Silver,
            TextAlign = ContentAlignment.MiddleCenter,
            Font = new Font("Segoe UI", 8)
        };
        _labels[slot - 1] = label;
        card.Controls.Add(label);

        var buttons = new FlowLayoutPanel
        {
            Dock = DockStyle.Bottom,
            Height = 66,
            FlowDirection = FlowDirection.TopDown,
            WrapContents = false,
            Padding = new Padding(7, 0, 7, 0)
        };

        var saveButton = new Button
        {
            Text = "SALVAR",
            Width = 150,
            Height = 27,
            BackColor = Color.FromArgb(0, 145, 205),
            ForeColor = Color.White,
            FlatStyle = FlatStyle.Flat
        };
        saveButton.Click += async (_, _) =>
        {
            saveButton.Enabled = false;
            try
            {
                await _save(slot);
                RefreshSlots();
            }
            catch (Exception ex)
            {
                MessageBox.Show(this, ex.Message, "Não foi possível salvar", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
            finally { saveButton.Enabled = true; }
        };

        var loadButton = new Button
        {
            Text = "CARREGAR",
            Width = 150,
            Height = 27,
            BackColor = Color.FromArgb(48, 60, 78),
            ForeColor = Color.White,
            FlatStyle = FlatStyle.Flat
        };
        _loadButtons[slot - 1] = loadButton;
        loadButton.Click += async (_, _) =>
        {
            loadButton.Enabled = false;
            try { await _load(slot); }
            catch (Exception ex)
            {
                MessageBox.Show(this, ex.Message, "Não foi possível carregar", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
            finally { loadButton.Enabled = File.Exists(StatePath(slot)); }
        };

        buttons.Controls.Add(saveButton);
        buttons.Controls.Add(loadButton);
        card.Controls.Add(buttons);
        return card;
    }

    private string StatePath(int slot) => Path.Combine(_directory, $"Slot-{slot}.state");
    private string ImagePath(int slot) => Path.Combine(_directory, $"Slot-{slot}.png");

    private void RefreshSlots()
    {
        Directory.CreateDirectory(_directory);
        for (int slot = 1; slot <= 5; slot++)
        {
            string statePath = StatePath(slot);
            string imagePath = ImagePath(slot);
            _loadButtons[slot - 1].Enabled = File.Exists(statePath);

            _pictures[slot - 1].Image?.Dispose();
            _pictures[slot - 1].Image = null;

            if (File.Exists(statePath))
            {
                _labels[slot - 1].Text = File.GetLastWriteTime(statePath).ToString("dd/MM/yyyy  HH:mm");
                if (File.Exists(imagePath))
                {
                    using var source = Image.FromFile(imagePath);
                    _pictures[slot - 1].Image = new Bitmap(source);
                }
            }
            else
            {
                _labels[slot - 1].Text = "VAZIO";
            }
        }
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            foreach (var picture in _pictures)
                picture?.Image?.Dispose();
        }
        base.Dispose(disposing);
    }
}
