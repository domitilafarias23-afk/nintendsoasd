using System.Text.Json;

namespace N64Emulator.Windows;

internal sealed class AppSettings
{
    public bool ShowHUD { get; set; } = true;
    public bool ShowFPS { get; set; } = true;
    public bool ShowRAM { get; set; } = true;
    public bool ShowCPU { get; set; } = true;
    public bool ShowFrameTime { get; set; } = true;
    public bool ShowAnalog { get; set; }
    public bool FastRenderer { get; set; } = true;

    private static string SettingsPath => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "N64 Emulator", "settings.json");

    public static AppSettings Load()
    {
        try
        {
            if (!File.Exists(SettingsPath)) return new AppSettings();
            return JsonSerializer.Deserialize<AppSettings>(File.ReadAllText(SettingsPath)) ?? new AppSettings();
        }
        catch
        {
            return new AppSettings();
        }
    }

    public void Save()
    {
        string? directory = Path.GetDirectoryName(SettingsPath);
        if (directory is not null) Directory.CreateDirectory(directory);
        File.WriteAllText(SettingsPath, JsonSerializer.Serialize(this, new JsonSerializerOptions { WriteIndented = true }));
    }

    public AppSettings Copy() => new()
    {
        ShowHUD = ShowHUD,
        ShowFPS = ShowFPS,
        ShowRAM = ShowRAM,
        ShowCPU = ShowCPU,
        ShowFrameTime = ShowFrameTime,
        ShowAnalog = ShowAnalog,
        FastRenderer = FastRenderer
    };
}
