using System.Runtime.InteropServices;
using FlaUI.Core;
using FlaUI.Core.Definitions;
using FlaUI.UIA3;

namespace GlobalCaret;

internal sealed record CaretPosition(double X, double Y, double Height);

internal sealed class CaretLocator : IDisposable
{
    private readonly UIA3Automation _automation = new()
    {
        ConnectionTimeout = TimeSpan.FromMilliseconds(500),
        TransactionTimeout = TimeSpan.FromMilliseconds(500)
    };

    public CaretPosition? Locate()
    {
        // A failed focus/password query must never fall through to a native caret.
        try
        {
            var info = new GuiThreadInfo { cbSize = Marshal.SizeOf<GuiThreadInfo>() };
            if (!GetGUIThreadInfo(0, ref info) || info.hwndFocus == IntPtr.Zero) return null;
            var focused = _automation.FocusedElement();
            if (focused == null || focused.Properties.IsPassword.Value) return null;

            // Chromium publishes the painted insertion point through OBJID_CARET,
            // even for web editors that have no Win32 hwndCaret.
            var className = new char[128];
            int length = GetClassName(info.hwndFocus, className, className.Length);
            if (length == 0) return null;
            var focusClass = new string(className, 0, length);
            if (focusClass.StartsWith("Chrome_", StringComparison.Ordinal) &&
                TryBrowserCaret(info.hwndFocus, out var browserCaret))
                return browserCaret;

            if (focused.Patterns.Text2.TryGetPattern(out var text2))
            {
                var range = text2.GetCaretRange(out bool active);
                if (active && FirstCaretRectangle(range) is { } position) return position;
            }

            if (focused.Patterns.Text.TryGetPattern(out var text))
            {
                var selection = text.GetSelection();
                if (selection.Length == 1 &&
                    selection[0].CompareEndpoints(TextPatternRangeEndpoint.Start, selection[0], TextPatternRangeEndpoint.End) == 0 &&
                    FirstCaretRectangle(selection[0]) is { } position)
                    return position;
            }

            // Only use Win32 after UIA has positively identified the focused control.
            return LocateNative(info, focusClass);
        }
        catch (Exception ex) when (ex is COMException or InvalidOperationException or NotSupportedException)
        {
            return null;
        }
    }

    private static bool TryBrowserCaret(IntPtr window, out CaretPosition? position)
    {
        position = null;
        var iid = typeof(Accessibility.IAccessible).GUID;
        if (AccessibleObjectFromWindow(window, 0xfffffff8, ref iid, out var caret) != 0 || caret == null)
            return false;
        try
        {
            const int hidden = 0x8000 | 0x10000; // STATE_SYSTEM_INVISIBLE | OFFSCREEN
            if ((Convert.ToInt32(caret.get_accState(0)) & hidden) != 0)
                return true;
            caret.accLocation(out int x, out int y, out int width, out int height, 0);
            if (height is <= 3 or >= 200 || width is < 0 or > 12) return false;
            position = new CaretPosition(x, y, height);
            return true;
        }
        catch (COMException)
        {
            return false;
        }
        finally
        {
            Marshal.ReleaseComObject(caret);
        }
    }

    private static CaretPosition? FirstCaretRectangle(ITextRange range)
    {
        foreach (var rect in range.GetBoundingRectangles())
        {
            if (rect.Height is > 3 and < 200 && rect.Width is >= 0 and <= 12 &&
                double.IsFinite(rect.Left) && double.IsFinite(rect.Top))
                return new CaretPosition(rect.Left, rect.Top, rect.Height);
        }
        return null;
    }

    private static CaretPosition? LocateNative(GuiThreadInfo info, string focusClass)
    {
        if (info.hwndCaret == IntPtr.Zero) return null;

        // ES_PASSWORD catches native edits even if a UIA provider misreports them.
        if ((focusClass.Equals("Edit", StringComparison.OrdinalIgnoreCase) ||
             focusClass.StartsWith("WindowsForms10.Edit.", StringComparison.OrdinalIgnoreCase)) &&
            (GetWindowLongPtr(info.hwndFocus, -16).ToInt64() & 0x20) != 0)
            return null;

        var point = new NativePoint { X = info.rcCaret.Left, Y = info.rcCaret.Top };
        if (!ClientToScreen(info.hwndCaret, ref point)) return null;
        double height = info.rcCaret.Bottom - info.rcCaret.Top;
        return height is > 3 and < 200 ? new CaretPosition(point.X, point.Y, height) : null;
    }

    public void Dispose() => _automation.Dispose();

    [StructLayout(LayoutKind.Sequential)]
    private struct NativeRect { public int Left, Top, Right, Bottom; }

    [StructLayout(LayoutKind.Sequential)]
    private struct NativePoint { public int X, Y; }

    [StructLayout(LayoutKind.Sequential)]
    private struct GuiThreadInfo
    {
        public int cbSize;
        public int flags;
        public IntPtr hwndActive;
        public IntPtr hwndFocus;
        public IntPtr hwndCapture;
        public IntPtr hwndMenuOwner;
        public IntPtr hwndMoveSize;
        public IntPtr hwndCaret;
        public NativeRect rcCaret;
    }

    [DllImport("user32.dll")]
    private static extern bool GetGUIThreadInfo(uint idThread, ref GuiThreadInfo info);

    [DllImport("oleacc.dll")]
    private static extern int AccessibleObjectFromWindow(IntPtr window, uint objectId, ref Guid iid,
        [MarshalAs(UnmanagedType.Interface)] out Accessibility.IAccessible? caret);

    [DllImport("user32.dll")]
    private static extern bool ClientToScreen(IntPtr hwnd, ref NativePoint point);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetClassName(IntPtr hwnd, [Out] char[] className, int maxCount);

    [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")]
    private static extern nint GetWindowLongPtr(IntPtr window, int index);
}
