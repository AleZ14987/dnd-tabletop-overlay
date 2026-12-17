using Godot;
using System;
using System.Runtime.InteropServices;

public partial class ClickThrough : Node
{
	[DllImport("user32.dll", EntryPoint = "GetWindowLongPtr")]
	private static extern IntPtr GetWindowLongPtr64(IntPtr hWnd, int nIndex);
	[DllImport("user32.dll", EntryPoint = "SetWindowLongPtr")]
	private static extern IntPtr SetWindowLongPtr64(IntPtr hWnd, int nIndex, IntPtr dwNewLong);
	[DllImport("user32.dll", EntryPoint = "GetWindowLong")]
	private static extern IntPtr GetWindowLong32(IntPtr hWnd, int nIndex);
	[DllImport("user32.dll", EntryPoint = "SetWindowLong")]
	private static extern IntPtr SetWindowLong32(IntPtr hWnd, int nIndex, IntPtr dwNewLong);

	[DllImport("user32.dll")]
	private static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);

	private const uint SWP_NOMOVE = 0x0002;
	private const uint SWP_NOSIZE = 0x0001;
	private const uint SWP_NOZORDER = 0x0004;
	private const uint SWP_NOACTIVATE = 0x0010;
	private const uint SWP_FRAMECHANGED = 0x0020;

	private const int GWL_EXSTYLE = -20;
	private const long WS_EX_TRANSPARENT = 0x00000020L;
	private const long WS_EX_LAYERED = 0x00080000L;

	private IntPtr _hwnd;

	public override void _Ready()
	{
		RefreshHwnd();
		GD.Print("C# скрипт: HWND окна = ", _hwnd);
	}

	private void RefreshHwnd()
	{
		_hwnd = (IntPtr)DisplayServer.WindowGetNativeHandle(DisplayServer.HandleType.WindowHandle, GetWindow().GetWindowId());
	}

	public void SetClickThrough(bool enabled)
	{
		RefreshHwnd();
		if (_hwnd == IntPtr.Zero) return;

		IntPtr exStyle = IntPtr.Size == 8
			? GetWindowLongPtr64(_hwnd, GWL_EXSTYLE)
			: GetWindowLong32(_hwnd, GWL_EXSTYLE);

		long style = exStyle.ToInt64();

		if (enabled)
		{
			style |= WS_EX_LAYERED | WS_EX_TRANSPARENT;
		}
		else
		{
			style &= ~WS_EX_TRANSPARENT;
			style |= WS_EX_LAYERED;
		}

		if (IntPtr.Size == 8)
			SetWindowLongPtr64(_hwnd, GWL_EXSTYLE, new IntPtr(style));
		else
			SetWindowLong32(_hwnd, GWL_EXSTYLE, new IntPtr(unchecked((int)style)));

		SetWindowPos(_hwnd, IntPtr.Zero, 0, 0, 0, 0,
			SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);

		GD.Print($"C# скрипт: Сквозные клики {(enabled ? "ВКЛЮЧЕНЫ" : "ВЫКЛЮЧЕНЫ")}");
	}
}
