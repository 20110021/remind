# Starts the release build with a reminder due shortly, closes the app, and
# checks that Windows still delivers it. Overwrites local reminders: CI only.
if (-not $env:CI) { throw 'Run this in CI only' }
$ErrorActionPreference = 'Stop'
$id = 'Remind.Remind'
[void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
$manager = [Windows.UI.Notifications.ToastNotificationManager]

$dir = "$env:APPDATA\io.github.remind\remind"
New-Item -ItemType Directory -Force $dir | Out-Null
$at = (Get-Date).AddSeconds(25)
$json = ConvertTo-Json -Compress @(@{ id = 7; title = 'closed'; at = $at.ToString('yyyy-MM-ddTHH:mm:ss'); repeat = 'none'; done = $false })
if ($json[0] -ne '[') { $json = "[$json]" }
[IO.File]::WriteAllText("$dir\reminders.json", $json)

$app = Start-Process -PassThru build\windows\x64\runner\Release\remind.exe
Start-Sleep 12
[void]$app.CloseMainWindow()
if (-not $app.WaitForExit(5000)) { throw 'the app did not close' }
Start-Sleep ([math]::Ceiling(($at - (Get-Date)).TotalSeconds) + 4)

$tags = @($manager::History.GetHistory($id) | Where-Object { $_ } | ForEach-Object { $_.Tag })
"delivered while closed: $($tags -join ', ')"
if ("$tags" -ne "$(7 * 64)") { throw "expected only $(7 * 64)" }
