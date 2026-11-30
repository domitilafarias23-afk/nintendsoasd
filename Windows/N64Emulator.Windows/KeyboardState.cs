using System.Windows.Forms;

namespace N64Emulator.Windows;

internal sealed class KeyboardState
{
    private readonly object _gate = new();
    private readonly HashSet<Keys> _down = new();

    public void SetKey(Keys key, bool isDown)
    {
        lock (_gate)
        {
            if (isDown) _down.Add(key);
            else _down.Remove(key);
        }
    }

    public void Clear()
    {
        lock (_gate) _down.Clear();
    }

    private bool IsDownLocked(Keys key) => _down.Contains(key);

    public (short X, short Y) LeftStick()
    {
        lock (_gate)
        {
            int x = (IsDownLocked(Keys.D) ? 1 : 0) - (IsDownLocked(Keys.A) ? 1 : 0);
            int y = (IsDownLocked(Keys.S) ? 1 : 0) - (IsDownLocked(Keys.W) ? 1 : 0);
            double magnitude = Math.Sqrt(x * x + y * y);
            if (magnitude > 1.0)
            {
                x = (int)Math.Round(x / magnitude);
                y = (int)Math.Round(y / magnitude);
            }
            return ((short)(x * 32767), (short)(y * 32767));
        }
    }

    public (short X, short Y) CStick()
    {
        lock (_gate)
        {
            // Mupen's right-stick convention is inverted horizontally:
            // negative X generates C-Right and positive X generates C-Left.
            int x = (IsDownLocked(Keys.J) ? 1 : 0) - (IsDownLocked(Keys.L) ? 1 : 0);
            int y = (IsDownLocked(Keys.K) ? 1 : 0) - (IsDownLocked(Keys.I) ? 1 : 0);
            return ((short)(x * 32767), (short)(y * 32767));
        }
    }

    public bool JoypadButton(uint id)
    {
        lock (_gate)
        {
            return id switch
            {
                0 => IsDownLocked(Keys.Space),
                1 => IsDownLocked(Keys.ControlKey),
                2 => IsDownLocked(Keys.Q),
                3 => IsDownLocked(Keys.Enter),
                4 => IsDownLocked(Keys.Up) || IsDownLocked(Keys.W),
                5 => IsDownLocked(Keys.Down) || IsDownLocked(Keys.S),
                6 => IsDownLocked(Keys.Left) || IsDownLocked(Keys.A),
                7 => IsDownLocked(Keys.Right) || IsDownLocked(Keys.D),
                8 => IsDownLocked(Keys.K),
                9 => IsDownLocked(Keys.I),
                10 => IsDownLocked(Keys.J),
                11 => IsDownLocked(Keys.L),
                12 => IsDownLocked(Keys.Z),
                13 => IsDownLocked(Keys.E),
                _ => false
            };
        }
    }

    public short JoypadMask()
    {
        int mask = 0;
        for (uint id = 0; id <= 15; id++)
        {
            if (JoypadButton(id))
                mask |= 1 << (int)id;
        }
        return unchecked((short)mask);
    }
}
