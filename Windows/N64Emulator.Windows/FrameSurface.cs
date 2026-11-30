using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

namespace N64Emulator.Windows;

internal sealed class FrameSurface : Control
{
    private readonly object _frameGate = new();
    private byte[]? _latestPixels;
    private int _latestWidth;
    private int _latestHeight;
    private int _latestPitch;
    private long _frameVersion;
    private long _bitmapVersion = -1;
    private Bitmap? _bitmap;

    public FrameSurface()
    {
        SetStyle(ControlStyles.Selectable, true);
        TabStop = true;
        BackColor = Color.Black;
        Dock = DockStyle.Fill;
        DoubleBuffered = true;
        ResizeRedraw = true;
    }

    public void SubmitFrame(byte[] pixels, int width, int height, int pitch)
    {
        lock (_frameGate)
        {
            _latestPixels = pixels;
            _latestWidth = width;
            _latestHeight = height;
            _latestPitch = pitch;
            _frameVersion++;
        }
    }

    public Bitmap? CreateSnapshot() => _bitmap is null ? null : new Bitmap(_bitmap);

    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e);
        e.Graphics.Clear(Color.Black);

        byte[]? pixels;
        int width, height, pitch;
        long version;
        lock (_frameGate)
        {
            pixels = _latestPixels;
            width = _latestWidth;
            height = _latestHeight;
            pitch = _latestPitch;
            version = _frameVersion;
        }

        if (pixels is null || width <= 0 || height <= 0)
        {
            using var brush = new SolidBrush(Color.FromArgb(180, 190, 205));
            using var font = new Font("Segoe UI", 16, FontStyle.Bold);
            const string message = "Abra uma ROM N64 para começar";
            SizeF size = e.Graphics.MeasureString(message, font);
            e.Graphics.DrawString(message, font, brush,
                (ClientSize.Width - size.Width) / 2,
                (ClientSize.Height - size.Height) / 2);
            return;
        }

        if (_bitmap is null || _bitmap.Width != width || _bitmap.Height != height)
        {
            _bitmap?.Dispose();
            _bitmap = new Bitmap(width, height, PixelFormat.Format32bppRgb);
            _bitmapVersion = -1;
        }

        if (_bitmapVersion != version)
        {
            var rect = new Rectangle(0, 0, width, height);
            BitmapData bits = _bitmap.LockBits(rect, ImageLockMode.WriteOnly, PixelFormat.Format32bppRgb);
            try
            {
                byte[] row = new byte[width * 4];
                for (int y = 0; y < height; y++)
                {
                    Buffer.BlockCopy(pixels, y * pitch, row, 0, row.Length);
                    IntPtr destination = IntPtr.Add(bits.Scan0, y * bits.Stride);
                    Marshal.Copy(row, 0, destination, row.Length);
                }
            }
            finally { _bitmap.UnlockBits(bits); }
            _bitmapVersion = version;
        }

        float sourceAspect = width / (float)height;
        float targetAspect = ClientSize.Width / (float)Math.Max(1, ClientSize.Height);
        RectangleF destinationRect;

        if (targetAspect > sourceAspect)
        {
            float drawWidth = ClientSize.Height * sourceAspect;
            destinationRect = new RectangleF((ClientSize.Width - drawWidth) / 2, 0, drawWidth, ClientSize.Height);
        }
        else
        {
            float drawHeight = ClientSize.Width / sourceAspect;
            destinationRect = new RectangleF(0, (ClientSize.Height - drawHeight) / 2, ClientSize.Width, drawHeight);
        }

        e.Graphics.InterpolationMode = InterpolationMode.NearestNeighbor;
        e.Graphics.PixelOffsetMode = PixelOffsetMode.Half;
        e.Graphics.DrawImage(_bitmap, destinationRect);
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing) _bitmap?.Dispose();
        base.Dispose(disposing);
    }
}
