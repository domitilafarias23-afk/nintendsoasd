using System.Buffers;
using System.ComponentModel;
using System.Reflection;
using System.Runtime.InteropServices;
using NAudio.Wave;

namespace N64Emulator.Windows;

internal sealed class RetroCore : IDisposable
{
    private const uint EnvironmentGetSystemDirectory = 9;
    private const uint EnvironmentSetPixelFormat = 10;
    private const uint EnvironmentSetInputDescriptors = 11;
    private const uint EnvironmentGetVariable = 15;
    private const uint EnvironmentGetVariableUpdate = 17;
    private const uint EnvironmentSetSupportNoGame = 18;
    private const uint EnvironmentGetLogInterface = 27;
    private const uint EnvironmentGetSaveDirectory = 31;
    private const uint EnvironmentSetControllerInfo = 35;
    private const uint EnvironmentGetLanguage = 39;
    private const uint EnvironmentGetInputBitmasks = 51;
    private const uint EnvironmentGetCoreOptionsVersion = 52;
    private const uint EnvironmentSetCoreOptions = 53;
    private const uint EnvironmentSetCoreOptionsIntl = 54;
    private const uint EnvironmentSetCoreOptionsV2 = 67;
    private const uint EnvironmentSetCoreOptionsV2Intl = 68;
    private const uint PixelFormatXRGB8888 = 1;
    private const uint LoadWithAlteredSearchPath = 0x00000008;

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr LoadLibraryEx(string fileName, IntPtr fileHandle, uint flags);

    private const uint DeviceJoypad = 1;
    private const uint DeviceAnalog = 5;
    private const uint JoypadMaskId = 256;
    private const uint AnalogLeft = 0;
    private const uint AnalogRight = 1;

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    private delegate bool EnvironmentCallback(uint command, IntPtr data);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate void VideoRefreshCallback(IntPtr data, uint width, uint height, UIntPtr pitch);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate void AudioSampleCallback(short left, short right);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate UIntPtr AudioSampleBatchCallback(IntPtr data, UIntPtr frames);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate void InputPollCallback();

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate short InputStateCallback(uint port, uint device, uint index, uint id);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate IntPtr GetNativeLogCallback();

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate uint InvokeNativeVoid(
        IntPtr function,
        out IntPtr exceptionAddress,
        IntPtr stackFrames,
        uint stackCapacity,
        out uint stackCount);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate uint InvokeNativeVoidArg(
        IntPtr function,
        IntPtr argument,
        out IntPtr exceptionAddress,
        IntPtr stackFrames,
        uint stackCapacity,
        out uint stackCount);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate uint InvokeNativeBoolArg(
        IntPtr function,
        IntPtr argument,
        out int result,
        out IntPtr exceptionAddress,
        IntPtr stackFrames,
        uint stackCapacity,
        out uint stackCount);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate void SetEnvironment(EnvironmentCallback callback);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate void SetVideoRefresh(VideoRefreshCallback callback);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate void SetAudioSample(AudioSampleCallback callback);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate void SetAudioSampleBatch(AudioSampleBatchCallback callback);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate void SetInputPoll(InputPollCallback callback);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate void SetInputState(InputStateCallback callback);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate void SetControllerPortDevice(uint port, uint device);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate UIntPtr SerializeSize();

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    private delegate bool RetroSerializeFn(IntPtr data, UIntPtr size);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    [return: MarshalAs(UnmanagedType.I1)]
    private delegate bool RetroUnserializeFn(IntPtr data, UIntPtr size);

    [StructLayout(LayoutKind.Sequential)]
    private struct RetroVariable
    {
        public IntPtr Key;
        public IntPtr Value;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct RetroGameInfo
    {
        public IntPtr Path;
        public IntPtr Data;
        public UIntPtr Size;
        public IntPtr Meta;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct RetroGameGeometry
    {
        public uint BaseWidth;
        public uint BaseHeight;
        public uint MaxWidth;
        public uint MaxHeight;
        public float AspectRatio;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct RetroSystemTiming
    {
        public double FPS;
        public double SampleRate;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct RetroSystemAVInfo
    {
        public RetroGameGeometry Geometry;
        public RetroSystemTiming Timing;
    }

    private readonly KeyboardState _keyboard;
    private readonly bool _fastRenderer;
    private readonly Dictionary<string, IntPtr> _optionStrings = new(StringComparer.Ordinal);
    private readonly List<IntPtr> _ownedStrings = new();

    private readonly EnvironmentCallback _environmentCallback;
    private readonly VideoRefreshCallback _videoCallback;
    private readonly AudioSampleCallback _audioSampleCallback;
    private readonly AudioSampleBatchCallback _audioBatchCallback;
    private readonly InputPollCallback _inputPollCallback;
    private readonly InputStateCallback _inputStateCallback;

    private IntPtr _library;
    private IntPtr _logBridgeLibrary;
    private IntPtr _nativeLogCallback;
    private InvokeNativeVoid? _invokeNativeVoid;
    private InvokeNativeVoidArg? _invokeNativeVoidArg;
    private InvokeNativeBoolArg? _invokeNativeBoolArg;
    private IntPtr _runCorePointer;
    private IntPtr _initCorePointer;
    private IntPtr _deinitCorePointer;
    private IntPtr _loadGamePointer;
    private IntPtr _unloadGamePointer;
    private IntPtr _getSystemAVInfoPointer;
    private bool _nativeFaulted;
    private IntPtr _systemDirectory;
    private IntPtr _saveDirectory;
    private GCHandle _romPin;
    private bool _initialized;
    private bool _gameLoaded;
    private WaveOutEvent? _waveOut;
    private BufferedWaveProvider? _audioBuffer;
    private readonly byte[] _oneAudioSample = new byte[4];

    private SetEnvironment? _setEnvironment;
    private SetVideoRefresh? _setVideoRefresh;
    private SetAudioSample? _setAudioSample;
    private SetAudioSampleBatch? _setAudioSampleBatch;
    private SetInputPoll? _setInputPoll;
    private SetInputState? _setInputState;
    private SetControllerPortDevice? _setControllerPortDevice;
    private SerializeSize? _serializeSize;
    private RetroSerializeFn? _serialize;
    private RetroUnserializeFn? _unserialize;

    public event Action<byte[], int, int, int>? FrameAvailable;
    public double TargetFPS { get; private set; } = 60.0;
    public double SampleRate { get; private set; } = 44100.0;
    public string? AudioError { get; private set; }

    public RetroCore(KeyboardState keyboard, bool fastRenderer)
    {
        _keyboard = keyboard;
        _fastRenderer = fastRenderer;
        _environmentCallback = Environment;
        _videoCallback = VideoRefresh;
        _audioSampleCallback = AudioSample;
        _audioBatchCallback = AudioSampleBatch;
        _inputPollCallback = static () => { };
        _inputStateCallback = InputState;
    }

    public void LoadRom(string romPath, byte[] romBytes)
    {
        if (_gameLoaded)
            throw new InvalidOperationException("Já existe um jogo carregado.");

        LoadLibraryAndBind();
        PrepareDirectories();

        _setEnvironment!(_environmentCallback);
        _setVideoRefresh!(_videoCallback);
        _setAudioSample!(_audioSampleCallback);
        _setAudioSampleBatch!(_audioBatchCallback);
        _setInputPoll!(_inputPollCallback);
        _setInputState!(_inputStateCallback);

        InvokeNativeVoidChecked(_initCorePointer, "retro_init");
        _initialized = true;
        _setControllerPortDevice!(0, DeviceJoypad);

        IntPtr pathPointer = Marshal.StringToCoTaskMemUTF8(romPath);
        _ownedStrings.Add(pathPointer);
        _romPin = GCHandle.Alloc(romBytes, GCHandleType.Pinned);

        var info = new RetroGameInfo
        {
            Path = pathPointer,
            Data = _romPin.AddrOfPinnedObject(),
            Size = new UIntPtr((ulong)romBytes.LongLength),
            Meta = IntPtr.Zero
        };

        IntPtr infoPointer = Marshal.AllocHGlobal(Marshal.SizeOf<RetroGameInfo>());
        try
        {
            Marshal.StructureToPtr(info, infoPointer, false);
            if (!InvokeNativeBoolArgChecked(_loadGamePointer, infoPointer, "retro_load_game"))
                throw new InvalidOperationException("O Mupen64Plus-Next recusou a ROM. Verifique se o arquivo é uma ROM N64 válida e completa.");
            _gameLoaded = true;
        }
        catch
        {
            if (_romPin.IsAllocated) _romPin.Free();
            throw;
        }
        finally
        {
            Marshal.FreeHGlobal(infoPointer);
        }

        ReadTiming();
        StartAudio();
    }

    public void RunFrame() => InvokeNativeVoidChecked(_runCorePointer, "retro_run");

    private void InvokeNativeVoidChecked(IntPtr function, string operation, IntPtr argument = default)
    {
        if (function == IntPtr.Zero || _invokeNativeVoid is null || _invokeNativeVoidArg is null)
            throw new InvalidOperationException($"O núcleo não exportou a função necessária para {operation}.");

        const uint maxFrames = 24;
        IntPtr framesBuffer = Marshal.AllocHGlobal(checked((int)maxFrames * IntPtr.Size));
        try
        {
            IntPtr exceptionAddress;
            uint frameCount;
            uint code = argument == IntPtr.Zero
                ? _invokeNativeVoid(function, out exceptionAddress, framesBuffer, maxFrames, out frameCount)
                : _invokeNativeVoidArg(function, argument, out exceptionAddress, framesBuffer, maxFrames, out frameCount);

            if (code != 0)
                throw CreateNativeFault(operation, code, exceptionAddress, framesBuffer, frameCount, maxFrames);
        }
        finally
        {
            Marshal.FreeHGlobal(framesBuffer);
        }
    }

    private bool InvokeNativeBoolArgChecked(IntPtr function, IntPtr argument, string operation)
    {
        if (function == IntPtr.Zero || _invokeNativeBoolArg is null)
            throw new InvalidOperationException($"O núcleo não exportou a função necessária para {operation}.");

        const uint maxFrames = 24;
        IntPtr framesBuffer = Marshal.AllocHGlobal(checked((int)maxFrames * IntPtr.Size));
        try
        {
            uint code = _invokeNativeBoolArg(function, argument, out int result,
                out IntPtr exceptionAddress, framesBuffer, maxFrames, out uint frameCount);

            if (code != 0)
                throw CreateNativeFault(operation, code, exceptionAddress, framesBuffer, frameCount, maxFrames);

            return result != 0;
        }
        finally
        {
            Marshal.FreeHGlobal(framesBuffer);
        }
    }

    private InvalidOperationException CreateNativeFault(
        string operation, uint code, IntPtr exceptionAddress, IntPtr framesBuffer,
        uint frameCount, uint maxFrames)
    {
        _nativeFaulted = true;
        var frames = new List<string>();
        uint safeCount = Math.Min(frameCount, maxFrames);
        for (uint i = 0; i < safeCount; i++)
        {
            IntPtr address = Marshal.ReadIntPtr(framesBuffer, checked((int)i * IntPtr.Size));
            if (address != IntPtr.Zero)
                frames.Add($"0x{unchecked((ulong)address.ToInt64()):X16}");
        }

        string addressText = exceptionAddress == IntPtr.Zero
            ? "(indisponível)"
            : $"0x{unchecked((ulong)exceptionAddress.ToInt64()):X16}";
        string stack = frames.Count == 0 ? "(pilha indisponível)" : string.Join(" -> ", frames);
        return new InvalidOperationException(
            $"Falha nativa durante {operation}. Código: 0x{code:X8}; endereço: {addressText}; pilha: {stack}. " +
            "O núcleo foi interrompido para preservar o programa.");
    }

    public byte[] Serialize()
    {
        if (!_gameLoaded) throw new InvalidOperationException("Nenhum jogo está aberto.");
        ulong size = _serializeSize!().ToUInt64();
        if (size == 0 || size > 128UL * 1024UL * 1024UL)
            throw new InvalidOperationException("O núcleo retornou um tamanho de save state inválido.");

        IntPtr buffer = Marshal.AllocHGlobal(checked((int)size));
        try
        {
            if (!_serialize!(buffer, new UIntPtr(size)))
                throw new InvalidOperationException("O núcleo não conseguiu salvar o estado agora.");
            byte[] result = new byte[checked((int)size)];
            Marshal.Copy(buffer, result, 0, result.Length);
            return result;
        }
        finally
        {
            Marshal.FreeHGlobal(buffer);
        }
    }

    public void Unserialize(byte[] state)
    {
        if (!_gameLoaded) throw new InvalidOperationException("Nenhum jogo está aberto.");
        ulong expected = _serializeSize!().ToUInt64();
        if ((ulong)state.LongLength != expected)
            throw new InvalidDataException("Este save state não corresponde a este jogo ou versão do núcleo.");

        GCHandle pinned = GCHandle.Alloc(state, GCHandleType.Pinned);
        try
        {
            if (!_unserialize!(pinned.AddrOfPinnedObject(), new UIntPtr((ulong)state.LongLength)))
                throw new InvalidDataException("O núcleo recusou este save state.");
        }
        finally
        {
            pinned.Free();
        }
    }

    private void LoadLibraryAndBind()
    {
        string nativeRoot = Path.Combine(
            System.Environment.GetFolderPath(System.Environment.SpecialFolder.LocalApplicationData),
            "N64 Emulator", "Core");
        string nativeFolder = Path.Combine(nativeRoot,
            $"instance-{System.Environment.ProcessId}-{Guid.NewGuid():N}");
        Directory.CreateDirectory(nativeFolder);

        string bridgePath = ExtractEmbeddedDll(
            "N64Emulator.NativeLogBridge.dll", "retro_log_bridge.dll", nativeFolder);
        _logBridgeLibrary = NativeLibrary.Load(bridgePath);
        var getLogCallback = Marshal.GetDelegateForFunctionPointer<GetNativeLogCallback>(
            NativeLibrary.GetExport(_logBridgeLibrary, "retro_log_bridge_get_callback"));
        _nativeLogCallback = getLogCallback();
        if (_nativeLogCallback == IntPtr.Zero)
            throw new InvalidOperationException("A ponte nativa de log não forneceu um callback válido.");

        _invokeNativeVoid = Marshal.GetDelegateForFunctionPointer<InvokeNativeVoid>(
            NativeLibrary.GetExport(_logBridgeLibrary, "retro_log_bridge_invoke_void"));
        _invokeNativeVoidArg = Marshal.GetDelegateForFunctionPointer<InvokeNativeVoidArg>(
            NativeLibrary.GetExport(_logBridgeLibrary, "retro_log_bridge_invoke_void_arg"));
        _invokeNativeBoolArg = Marshal.GetDelegateForFunctionPointer<InvokeNativeBoolArg>(
            NativeLibrary.GetExport(_logBridgeLibrary, "retro_log_bridge_invoke_bool_arg"));

        string corePath = ExtractCoreDll(nativeFolder);
        _ = ExtractEmbeddedDll("N64Emulator.LibWinPThread.dll", "libwinpthread-1.dll", nativeFolder);
        _library = LoadLibraryEx(corePath, IntPtr.Zero, LoadWithAlteredSearchPath);
        if (_library == IntPtr.Zero)
        {
            int error = Marshal.GetLastWin32Error();
            throw new Win32Exception(error,
                $"Não foi possível carregar a DLL Mupen64Plus-Next ou uma dependência dela. " +
                $"Erro do Windows {error}. O runtime libwinpthread-1.dll foi extraído junto ao núcleo.");
        }

        _setEnvironment = Export<SetEnvironment>("retro_set_environment");
        _setVideoRefresh = Export<SetVideoRefresh>("retro_set_video_refresh");
        _setAudioSample = Export<SetAudioSample>("retro_set_audio_sample");
        _setAudioSampleBatch = Export<SetAudioSampleBatch>("retro_set_audio_sample_batch");
        _setInputPoll = Export<SetInputPoll>("retro_set_input_poll");
        _setInputState = Export<SetInputState>("retro_set_input_state");
        _initCorePointer = NativeLibrary.GetExport(_library, "retro_init");
        _deinitCorePointer = NativeLibrary.GetExport(_library, "retro_deinit");
        _runCorePointer = NativeLibrary.GetExport(_library, "retro_run");
        _loadGamePointer = NativeLibrary.GetExport(_library, "retro_load_game");
        _unloadGamePointer = NativeLibrary.GetExport(_library, "retro_unload_game");
        _setControllerPortDevice = Export<SetControllerPortDevice>("retro_set_controller_port_device");
        _serializeSize = Export<SerializeSize>("retro_serialize_size");
        _serialize = Export<RetroSerializeFn>("retro_serialize");
        _unserialize = Export<RetroUnserializeFn>("retro_unserialize");
        _getSystemAVInfoPointer = NativeLibrary.GetExport(_library, "retro_get_system_av_info");
    }

    private T Export<T>(string symbol) where T : Delegate =>
        Marshal.GetDelegateForFunctionPointer<T>(NativeLibrary.GetExport(_library, symbol));

    private static string ExtractCoreDll(string folder) =>
        ExtractEmbeddedDll("N64Emulator.Mupen64Plus.dll",
            $"mupen64plus_next_libretro-{System.Environment.ProcessId}-{Guid.NewGuid():N}.dll", folder);

    private static string ExtractEmbeddedDll(string resourceName, string fileName, string folder)
    {
        string path = Path.Combine(folder, fileName);

        using Stream? source = Assembly.GetExecutingAssembly().GetManifestResourceStream(resourceName);
        if (source is null)
            throw new FileNotFoundException($"O recurso nativo {resourceName} não foi incluído neste executável.");

        string temporaryPath = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            using (var target = new FileStream(temporaryPath, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                source.CopyTo(target);

            try
            {
                File.Move(temporaryPath, path, overwrite: false);
            }
            catch (IOException) when (File.Exists(path))
            {
                File.Delete(temporaryPath);
            }
        }
        finally
        {
            if (File.Exists(temporaryPath))
                File.Delete(temporaryPath);
        }

        return path;
    }

    private void PrepareDirectories()
    {
        string root = Path.Combine(
            System.Environment.GetFolderPath(System.Environment.SpecialFolder.LocalApplicationData),
            "N64 Emulator");
        string system = Path.Combine(root, "System");
        string save = Path.Combine(root, "Saves");
        Directory.CreateDirectory(system);
        Directory.CreateDirectory(save);

        _systemDirectory = Marshal.StringToCoTaskMemUTF8(system);
        _saveDirectory = Marshal.StringToCoTaskMemUTF8(save);
        _ownedStrings.Add(_systemDirectory);
        _ownedStrings.Add(_saveDirectory);
    }

    private void ReadTiming()
    {
        IntPtr buffer = Marshal.AllocHGlobal(Marshal.SizeOf<RetroSystemAVInfo>());
        try
        {
            InvokeNativeVoidChecked(_getSystemAVInfoPointer, "retro_get_system_av_info", buffer);
            var info = Marshal.PtrToStructure<RetroSystemAVInfo>(buffer);
            if (info.Timing.FPS > 1 && info.Timing.FPS < 121)
                TargetFPS = info.Timing.FPS;
            if (info.Timing.SampleRate > 8000 && info.Timing.SampleRate < 192001)
                SampleRate = info.Timing.SampleRate;
        }
        finally
        {
            Marshal.FreeHGlobal(buffer);
        }
    }

    private void StartAudio()
    {
        try
        {
            _audioBuffer = new BufferedWaveProvider(new WaveFormat((int)Math.Round(SampleRate), 16, 2))
            {
                BufferDuration = TimeSpan.FromMilliseconds(500),
                DiscardOnBufferOverflow = true
            };
            _waveOut = new WaveOutEvent { DesiredLatency = 80, NumberOfBuffers = 3 };
            _waveOut.Init(_audioBuffer);
            _waveOut.Play();
        }
        catch (Exception ex)
        {
            AudioError = ex.Message;
            _waveOut?.Dispose();
            _waveOut = null;
            _audioBuffer = null;
        }
    }

    private bool Environment(uint command, IntPtr data)
    {
        uint op = command & 0xFFFF;
        switch (op)
        {
            case EnvironmentGetSystemDirectory:
                if (data == IntPtr.Zero || _systemDirectory == IntPtr.Zero) return false;
                Marshal.WriteIntPtr(data, _systemDirectory);
                return true;

            case EnvironmentGetSaveDirectory:
                if (data == IntPtr.Zero || _saveDirectory == IntPtr.Zero) return false;
                Marshal.WriteIntPtr(data, _saveDirectory);
                return true;

            case EnvironmentSetPixelFormat:
                return data != IntPtr.Zero && Marshal.ReadInt32(data) == PixelFormatXRGB8888;

            case EnvironmentGetVariable:
                return GetVariable(data);

            case EnvironmentGetVariableUpdate:
                if (data != IntPtr.Zero) Marshal.WriteByte(data, 0);
                return data != IntPtr.Zero;

            case EnvironmentGetInputBitmasks:
                if (data != IntPtr.Zero) Marshal.WriteByte(data, 1);
                return data != IntPtr.Zero;

            case EnvironmentGetCoreOptionsVersion:
                if (data != IntPtr.Zero) Marshal.WriteInt32(data, 2);
                return data != IntPtr.Zero;

            case EnvironmentGetLanguage:
                if (data != IntPtr.Zero) Marshal.WriteInt32(data, 0);
                return data != IntPtr.Zero;

            // Libretro's printf-style callback is variadic. Supply a real native
            // C trampoline rather than exposing a fixed-signature managed delegate.
            case EnvironmentGetLogInterface:
                if (data == IntPtr.Zero || _nativeLogCallback == IntPtr.Zero) return false;
                Marshal.WriteIntPtr(data, _nativeLogCallback);
                return true;

            case EnvironmentSetInputDescriptors:
            case EnvironmentSetControllerInfo:
            case EnvironmentSetSupportNoGame:
            case EnvironmentSetCoreOptions:
            case EnvironmentSetCoreOptionsIntl:
            case EnvironmentSetCoreOptionsV2:
            case EnvironmentSetCoreOptionsV2Intl:
                return true;

            default:
                return false;
        }
    }

    private bool GetVariable(IntPtr data)
    {
        if (data == IntPtr.Zero) return false;
        var variable = Marshal.PtrToStructure<RetroVariable>(data);
        if (variable.Key == IntPtr.Zero) return false;

        string key = Marshal.PtrToStringUTF8(variable.Key) ?? string.Empty;
        string? value = OptionValue(key);
        if (value is null) return false;

        if (!_optionStrings.TryGetValue(value, out IntPtr valuePointer))
        {
            valuePointer = Marshal.StringToCoTaskMemUTF8(value);
            _optionStrings[value] = valuePointer;
            _ownedStrings.Add(valuePointer);
        }

        variable.Value = valuePointer;
        Marshal.StructureToPtr(variable, data, false);
        return true;
    }

    private string? OptionValue(string key)
    {
        if (key.EndsWith("-rdp-plugin", StringComparison.Ordinal)) return "angrylion";
        if (key.EndsWith("-rsp-plugin", StringComparison.Ordinal)) return "cxd4";
        if (key.EndsWith("-cpucore", StringComparison.Ordinal)) return "cached_interpreter";
        if (key.EndsWith("-astick-deadzone", StringComparison.Ordinal)) return "5";
        if (key.EndsWith("-astick-sensitivity", StringComparison.Ordinal)) return "100";
        if (key.EndsWith("-alt-map", StringComparison.Ordinal)) return "True";
        if (key.EndsWith("-r-cbutton", StringComparison.Ordinal)) return "C1";
        if (key.EndsWith("-l-cbutton", StringComparison.Ordinal)) return "C2";
        if (key.EndsWith("-d-cbutton", StringComparison.Ordinal)) return "C3";
        if (key.EndsWith("-u-cbutton", StringComparison.Ordinal)) return "C4";
        if (key.EndsWith("-pak1", StringComparison.Ordinal)) return "memory";
        if (key.EndsWith("-pak2", StringComparison.Ordinal) ||
            key.EndsWith("-pak3", StringComparison.Ordinal) ||
            key.EndsWith("-pak4", StringComparison.Ordinal)) return "none";
        if (key.EndsWith("-angrylion-multithread", StringComparison.Ordinal)) return "all threads";
        if (key.EndsWith("-angrylion-sync", StringComparison.Ordinal)) return "Low";
        if (key.EndsWith("-angrylion-vioverlay", StringComparison.Ordinal))
            return _fastRenderer ? "Unfiltered" : "Filtered";
        if (key.EndsWith("-angrylion-overscan", StringComparison.Ordinal)) return "disabled";
        return null;
    }

    private void VideoRefresh(IntPtr data, uint width, uint height, UIntPtr pitchValue)
    {
        if (data == IntPtr.Zero || width == 0 || height == 0 || width > 2048 || height > 2048)
            return;

        ulong pitch64 = pitchValue.ToUInt64();
        if (pitch64 < width * 4 || pitch64 > 16UL * 1024UL * 1024UL)
            return;

        int pitch = checked((int)pitch64);
        int length = checked(pitch * (int)height);
        byte[] pixels = new byte[length];
        Marshal.Copy(data, pixels, 0, length);
        FrameAvailable?.Invoke(pixels, (int)width, (int)height, pitch);
    }

    private void AudioSample(short left, short right)
    {
        if (_audioBuffer is null) return;
        BitConverter.TryWriteBytes(_oneAudioSample.AsSpan(0, 2), left);
        BitConverter.TryWriteBytes(_oneAudioSample.AsSpan(2, 2), right);
        _audioBuffer.AddSamples(_oneAudioSample, 0, 4);
    }

    private UIntPtr AudioSampleBatch(IntPtr data, UIntPtr frameCountValue)
    {
        ulong frameCount = frameCountValue.ToUInt64();
        if (_audioBuffer is null || data == IntPtr.Zero || frameCount == 0 || frameCount > 16384)
            return frameCountValue;

        int byteCount = checked((int)frameCount * 4);
        byte[] buffer = ArrayPool<byte>.Shared.Rent(byteCount);
        try
        {
            Marshal.Copy(data, buffer, 0, byteCount);
            _audioBuffer.AddSamples(buffer, 0, byteCount);
        }
        finally
        {
            ArrayPool<byte>.Shared.Return(buffer);
        }
        return frameCountValue;
    }

    private short InputState(uint port, uint device, uint index, uint id)
    {
        if (port != 0) return 0;

        if (device == DeviceAnalog)
        {
            var axes = index == AnalogLeft ? _keyboard.LeftStick() :
                       index == AnalogRight ? _keyboard.CStick() : ((short)0, (short)0);
            if (id == 0) return axes.Item1;
            if (id == 1) return axes.Item2;
            return 0;
        }

        if (device != DeviceJoypad || index != 0) return 0;
        if (id == JoypadMaskId) return _keyboard.JoypadMask();
        return _keyboard.JoypadButton(id) ? (short)1 : (short)0;
    }

    public void Dispose()
    {
        // After an access violation inside native retro_run, do not call back
        // into a potentially corrupted core during teardown. Let Windows reclaim
        // the remaining native resources when the frontend exits.
        if (_nativeFaulted)
            return;

        if (_gameLoaded)
        {
            try { InvokeNativeVoidChecked(_unloadGamePointer, "retro_unload_game"); }
            catch { _nativeFaulted = true; return; }
            _gameLoaded = false;
        }
        if (_initialized)
        {
            try { InvokeNativeVoidChecked(_deinitCorePointer, "retro_deinit"); }
            catch { _nativeFaulted = true; return; }
            _initialized = false;
        }

        _waveOut?.Stop();
        _waveOut?.Dispose();
        _waveOut = null;
        _audioBuffer = null;

        if (_romPin.IsAllocated) _romPin.Free();

        foreach (IntPtr pointer in _ownedStrings)
        {
            if (pointer != IntPtr.Zero)
                Marshal.FreeCoTaskMem(pointer);
        }
        _ownedStrings.Clear();
        _optionStrings.Clear();

        if (_library != IntPtr.Zero)
        {
            NativeLibrary.Free(_library);
            _library = IntPtr.Zero;
        }

        if (_logBridgeLibrary != IntPtr.Zero)
        {
            NativeLibrary.Free(_logBridgeLibrary);
            _logBridgeLibrary = IntPtr.Zero;
            _nativeLogCallback = IntPtr.Zero;
        }
    }
}
