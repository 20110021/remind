# Starts the release build in the tray with a reminder due shortly and checks
# that its own window rings, can be answered, and is not doubled by a toast.
# Then checks that a reminder missed while it was not running rings at start.
# Overwrites local reminders: CI only.
if (-not $env:CI) { throw 'Run this in CI only' }
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing, System.Windows.Forms
Add-Type @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public static class Win {
  public struct Rect { public int L, T, R, B; }
  delegate bool Each(IntPtr w, IntPtr p);
  [DllImport("user32.dll")] static extern bool EnumWindows(Each e, IntPtr p);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr w, out uint pid);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr w);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr w, out Rect r);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr w, uint m, IntPtr a, IntPtr b);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint x, uint y, uint d, IntPtr e);
  public static List<IntPtr> Visible(int pid) {
    var found = new List<IntPtr>();
    EnumWindows((w, p) => {
      uint owner; GetWindowThreadProcessId(w, out owner);
      if (owner == pid && IsWindowVisible(w)) found.Add(w);
      return true;
    }, IntPtr.Zero);
    return found;
  }
}
'@
[void][Win]::SetProcessDPIAware()
[void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
$history = [Windows.UI.Notifications.ToastNotificationManager]::History

function Screenshot($name) {
  New-Item -ItemType Directory -Force screens | Out-Null
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $image = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  [System.Drawing.Graphics]::FromImage($image).CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
  $image.Save("$PWD\screens\$name.png")
}
function Expect($what, $ok) {
  if (-not $ok) { Screenshot 'failed'; throw "failed: $what" }
  "ok: $what"
}
function Width($w) { $r = New-Object Win+Rect; [void][Win]::GetWindowRect($w, [ref]$r); $r.R - $r.L }
# The button at the lower right.
function ClickDone($w) {
  $r = New-Object Win+Rect
  [void][Win]::GetWindowRect($w, [ref]$r)
  $scale = ($r.R - $r.L) / 360
  [void][Win]::SetCursorPos($r.R - 45 * $scale, $r.B - 35 * $scale)
  Start-Sleep -Milliseconds 300
  [Win]::mouse_event(2, 0, 0, 0, [IntPtr]::Zero)
  [Win]::mouse_event(4, 0, 0, 0, [IntPtr]::Zero)
  Start-Sleep 2
}

$file = "$env:APPDATA\io.github.remind\remind\reminders.json"
$exe = 'build\windows\x64\runner\Release\remind.exe'
$title = -join [char[]](0x7ED9, 0x5988, 0x5988, 0x6253, 0x7535, 0x8BDD)
function Store($id, $at, $repeat) {
  $json = ConvertTo-Json -Compress @(@{ id = $id; title = $title; at = $at.ToString('yyyy-MM-ddTHH:mm:ss'); repeat = $repeat; done = $false })
  if ($json[0] -ne '[') { $json = "[$json]" }
  [IO.File]::WriteAllText($file, $json)
}
$at = (Get-Date).AddSeconds(15)
Store 8 $at 'none'

$name = (Get-Item $exe).VersionInfo.FileDescription
Expect "goes by its own name: $name" ($name -eq (-join [char[]](0x63D0, 0x9192)))
$app = Start-Process -PassThru $exe --hidden
Start-Sleep 8
Expect 'starts without a window' ([Win]::Visible($app.Id).Count -eq 0)

# A second start brings up the first instance.
$second = Start-Process -PassThru $exe
Expect 'the second instance leaves' ($second.WaitForExit(5000))
Start-Sleep 1
$main = [Win]::Visible($app.Id)
Expect 'the main window is up' ($main.Count -eq 1)
$r = New-Object Win+Rect
[void][Win]::GetWindowRect($main[0], [ref]$r)
$area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
Expect "it fits the screen: $($r.R)x$($r.B) in $($area.Right)x$($area.Bottom)" ($r.R -le $area.Right -and $r.B -le $area.Bottom)
Screenshot 'main'
[void][Win]::PostMessage($main[0], 0x10, [IntPtr]::Zero, [IntPtr]::Zero)
Start-Sleep 1
Expect 'closing hides it' (-not $app.HasExited -and [Win]::Visible($app.Id).Count -eq 0)

Start-Sleep ([math]::Max(0, ($at - (Get-Date)).TotalSeconds) + 3)
$alert = [Win]::Visible($app.Id)
Expect 'the reminder window is up' ($alert.Count -eq 1 -and (Width $alert[0]) -lt (Width $main[0]))
Screenshot 'alert'
$tags = @($history.GetHistory('Remind.Remind') | Where-Object { $_ } | ForEach-Object { $_.Tag })
Expect 'no toast doubles it' ("$(8 * 64)" -notin $tags)

ClickDone $alert[0]
Expect 'answering closes it' ([Win]::Visible($app.Id).Count -eq 0)
Expect 'the reminder is done' ((Get-Content -Raw -Encoding UTF8 $file | ConvertFrom-Json)[0].done)
Expect 'the app keeps running' (-not $app.HasExited)
$run = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run').Remind
Expect "starts at sign-in: $run" ($run -like '*remind.exe" --hidden')
Stop-Process -Id $app.Id -Force
$app.WaitForExit()

# Due while the app is not running, as if the computer had been off.
Store 9 (Get-Date) 'daily'
Start-Sleep 5
foreach ($missed in $true, $false) {
  $app = Start-Process -PassThru $exe --hidden
  Start-Sleep 8
  $alert = [Win]::Visible($app.Id)
  if ($missed) {
    Expect 'a missed reminder rings at start' ($alert.Count -eq 1)
    Screenshot 'missed'
    ClickDone $alert[0]
  } else {
    Expect 'an answered one does not ring again' ($alert.Count -eq 0)
  }
  Stop-Process -Id $app.Id -Force
  $app.WaitForExit()
}
