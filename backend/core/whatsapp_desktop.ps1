# Sends one PDF through WhatsApp Desktop on this PC: opens the chat with -Phone, pastes the file and
# presses Enter. Keys are only pressed while WhatsApp is the window in front; otherwise nothing is sent.
# When another window takes the front for a moment, WhatsApp is brought back and the send carries on.
# Exit codes: 0 sent, 2 WhatsApp did not come to the front, 3 another window kept the front.
param(
  [Parameter(Mandatory = $true)][string]$Pdf,
  [Parameter(Mandatory = $true)][string]$Phone
)
$ErrorActionPreference = 'Stop'

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class GeminiWindow {
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr window, out uint processId);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr window);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr window, int command);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr window);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr window);
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT point);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint flags, int dx, int dy, uint data, IntPtr extra);
  [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr window, int attribute, out RECT rect, int size);
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X; public int Y; }
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
}
"@
[void][GeminiWindow]::SetProcessDPIAware()  # window and cursor positions in real screen pixels

$shell = New-Object -ComObject WScript.Shell

function Test-WhatsAppInFront {
  $window = [GeminiWindow]::GetForegroundWindow()
  if ($window -eq [IntPtr]::Zero) { return $false }
  $processId = [uint32]0
  [void][GeminiWindow]::GetWindowThreadProcessId($window, [ref]$processId)
  try { return (Get-Process -Id $processId).ProcessName -like 'WhatsApp*' } catch { return $false }
}

function Show-WhatsApp {
  # By its process, so a browser tab titled "WhatsApp" is never picked instead.
  $app = Get-Process -Name 'WhatsApp*' -ErrorAction SilentlyContinue |
    Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1
  if (-not $app) { return }
  $window = $app.MainWindowHandle
  if ([GeminiWindow]::IsIconic($window)) { [void][GeminiWindow]::ShowWindow($window, 9) }  # SW_RESTORE
  try { [void]$shell.AppActivate($app.Id) } catch { }
  [void][GeminiWindow]::SetForegroundWindow($window)
}

function Wait-WhatsAppInFront([int]$Seconds) {
  # True once WhatsApp is the window in front; brings it back while waiting. False after $Seconds.
  if (Test-WhatsAppInFront) { return $true }
  $deadline = (Get-Date).AddSeconds($Seconds)
  while ((Get-Date) -lt $deadline) {
    Show-WhatsApp
    Start-Sleep -Milliseconds 400
    if (Test-WhatsAppInFront) {
      Start-Sleep -Milliseconds 600  # let the chat take the keyboard again
      return (Test-WhatsAppInFront)
    }
  }
  return $false
}

function Select-MessageBox {
  # Opening a chat from a whatsapp:// link does not put the keyboard in the message box, so a paste
  # would go nowhere. Click the box (bottom of the window, left of the mic button), then put the mouse back.
  $app = Get-Process -Name 'WhatsApp*' -ErrorAction SilentlyContinue |
    Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } | Select-Object -First 1
  if (-not $app) { return }
  $window = $app.MainWindowHandle
  $rect = New-Object GeminiWindow+RECT
  # The visible frame (a maximised window's own rectangle reaches past the screen edges).
  if ([GeminiWindow]::DwmGetWindowAttribute($window, 9, [ref]$rect, 16) -ne 0) { return }
  $scale = [GeminiWindow]::GetDpiForWindow($window) / 96.0
  if ($scale -le 0) { $scale = 1 }
  $x = [int]($rect.Right - 200 * $scale)
  $y = [int]($rect.Bottom - 42 * $scale)
  $before = New-Object GeminiWindow+POINT
  [void][GeminiWindow]::GetCursorPos([ref]$before)
  [void][GeminiWindow]::SetCursorPos($x, $y)
  [GeminiWindow]::mouse_event(0x0002, 0, 0, 0, [IntPtr]::Zero)  # left button down
  [GeminiWindow]::mouse_event(0x0004, 0, 0, 0, [IntPtr]::Zero)  # left button up
  Start-Sleep -Milliseconds 300
  [void][GeminiWindow]::SetCursorPos($before.X, $before.Y)
}

$wasRunning =[bool](Get-Process -Name 'WhatsApp*' -ErrorAction SilentlyContinue)
$previousText = $null
try { $previousText = Get-Clipboard -Raw -ErrorAction Stop } catch { }

try {
  Set-Clipboard -Path $Pdf
  Start-Process "whatsapp://send?phone=$Phone"

  if (-not (Wait-WhatsAppInFront 20)) { exit 2 }

  # Give the chat time to open (longer when WhatsApp had to start first).
  Start-Sleep -Milliseconds $(if ($wasRunning) { 3000 } else { 8000 })
  if (-not (Wait-WhatsAppInFront 10)) { exit 3 }
  Select-MessageBox
  if (-not (Wait-WhatsAppInFront 10)) { exit 3 }
  $shell.SendKeys('^v')

  # The PDF preview opens; Enter sends it.
  Start-Sleep -Milliseconds 3000
  if (-not (Wait-WhatsAppInFront 10)) { exit 3 }
  $shell.SendKeys('{ENTER}')
  Start-Sleep -Milliseconds 1500
  exit 0
}
finally {
  if ($previousText) { try { Set-Clipboard -Value $previousText } catch { } }
}
