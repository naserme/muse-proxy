param(
  [ValidateSet("start", "stop", "restart", "status", "log", "configure", "shortcut")]
  [string]$Command = "start",
  [int]$Port = 0,
  [string]$ProxyHost = "",
  [ValidateSet("", "http", "socks5")]
  [string]$Protocol = "",
  [string]$ExePath = "",
  [switch]$AutoDetectExe
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$ProjectDir = $PSScriptRoot
$ConfigPath = Join-Path $ProjectDir "config.json"

function Get-ConfigEnvironmentValue {
  param([string]$Name)

  $processValue = [Environment]::GetEnvironmentVariable($Name, "Process")
  if (-not [string]::IsNullOrWhiteSpace($processValue)) {
    return $processValue
  }

  $userValue = [Environment]::GetEnvironmentVariable($Name, "User")
  if (-not [string]::IsNullOrWhiteSpace($userValue)) {
    return $userValue
  }

  return $null
}

function Read-ProxyConfig {
  $defaults = [pscustomobject]@{
    proxyHost     = "127.0.0.1"
    proxyPort     = 7890
    proxyProtocol = "http"
    noProxy       = "localhost,127.0.0.1,::1"
    exePath       = ""
  }

  if (Test-Path -LiteralPath $ConfigPath -PathType Leaf) {
    try {
      $raw = Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
      if ($raw.proxyHost) { $defaults.proxyHost = [string]$raw.proxyHost }
      if ($raw.proxyPort -and [int]$raw.proxyPort -gt 0) { $defaults.proxyPort = [int]$raw.proxyPort }
      if ($raw.proxyProtocol -in @("http", "socks5")) { $defaults.proxyProtocol = [string]$raw.proxyProtocol }
      if ($raw.noProxy) { $defaults.noProxy = [string]$raw.noProxy }
      if ($null -ne $raw.exePath) { $defaults.exePath = [string]$raw.exePath }
    } catch {
      Write-Warning "Failed to parse config.json, using defaults: $($_.Exception.Message)"
    }
  }

  return $defaults
}

function Save-ProxyConfig {
  param([pscustomobject]$Config)
  $json = $Config | ConvertTo-Json -Depth 4
  Set-Content -LiteralPath $ConfigPath -Value $json -Encoding UTF8
}

$Config = Read-ProxyConfig

$EnvPort = Get-ConfigEnvironmentValue -Name "MUSE_PROXY_PORT"
$EnvHost = Get-ConfigEnvironmentValue -Name "MUSE_PROXY_HOST"
$EnvProto = Get-ConfigEnvironmentValue -Name "MUSE_PROXY_PROTOCOL"
if ($EnvHost) { $Config.proxyHost = $EnvHost }
if ($EnvPort -and [int]$EnvPort -gt 0) { $Config.proxyPort = [int]$EnvPort }
if ($EnvProto -in @("http", "socks5")) { $Config.proxyProtocol = $EnvProto }

$DefaultProxyUrl = "{0}://{1}:{2}" -f $Config.proxyProtocol, $Config.proxyHost, $Config.proxyPort

$HttpProxyValue = Get-ConfigEnvironmentValue -Name "MUSE_HTTP_PROXY"
$AllProxyValue = Get-ConfigEnvironmentValue -Name "MUSE_ALL_PROXY"
$NoProxyValue = Get-ConfigEnvironmentValue -Name "MUSE_NO_PROXY"
$StateDirValue = Get-ConfigEnvironmentValue -Name "MUSE_PROXY_STATE_DIR"

$HttpProxy = if ($HttpProxyValue) { $HttpProxyValue } else { "http://$($Config.proxyHost):$($Config.proxyPort)" }
$AllProxy = if ($AllProxyValue) { $AllProxyValue } else { $DefaultProxyUrl }
$NoProxy = if ($NoProxyValue) { $NoProxyValue } else { $Config.noProxy }

$StateDir = if ($StateDirValue) {
  $StateDirValue
} else {
  Join-Path $env:LOCALAPPDATA "muse-proxy"
}
$LogDir = Join-Path $StateDir "Logs"
$LogFile = Join-Path $LogDir "muse-proxy.log"
$PidFile = Join-Path $StateDir "muse.pid"
$FirstRunMarker = Join-Path $StateDir ".desktop_shortcut_created"

New-Item -ItemType Directory -Force -Path $StateDir, $LogDir | Out-Null

function Write-Log {
  param([string]$Message)
  $line = "{0} {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message
  Add-Content -Path $LogFile -Value $line -Encoding UTF8
}

function Resolve-ShortcutTarget {
  param([string]$ShortcutPath)

  try {
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($ShortcutPath)
    if ($shortcut.TargetPath -and (Test-Path -LiteralPath $shortcut.TargetPath)) {
      return $shortcut.TargetPath
    }
  } catch {
    return $null
  }

  return $null
}

function Test-ProxyEndpoint {
  param([string]$ProxyUrl)

  try {
    $uri = [Uri]$ProxyUrl
    if (-not $uri.Host -or $uri.Port -le 0) {
      return $true
    }
    $client = New-Object System.Net.Sockets.TcpClient
    $async = $client.BeginConnect($uri.Host, $uri.Port, $null, $null)
    $connected = $async.AsyncWaitHandle.WaitOne(800, $false)
    if ($connected) {
      $client.EndConnect($async)
      $client.Close()
      return $true
    }
    $client.Close()
    return $false
  } catch {
    return $false
  }
}

function Send-EnvironmentChanged {
  try {
    if (-not ("NativeMethods" -as [type])) {
      Add-Type @"
using System;
using System.Runtime.InteropServices;

public static class NativeMethods {
  [DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)]
  public static extern IntPtr SendMessageTimeout(
    IntPtr hWnd,
    uint Msg,
    UIntPtr wParam,
    string lParam,
    uint fuFlags,
    uint uTimeout,
    out UIntPtr lpdwResult);
}
"@
    }

    $result = [UIntPtr]::Zero
    [NativeMethods]::SendMessageTimeout(
      [IntPtr]0xffff,
      0x001A,
      [UIntPtr]::Zero,
      "Environment",
      0x0002,
      5000,
      [ref]$result
    ) | Out-Null
  } catch {
    Write-Log "Send-EnvironmentChanged failed: $($_.Exception.Message)"
  }
}

function Get-UserEnvironmentValue {
  param([string]$Name)

  $key = "HKCU:\Environment"
  $property = Get-ItemProperty -Path $key -Name $Name -ErrorAction SilentlyContinue
  if ($null -eq $property) {
    return [pscustomobject]@{ Exists = $false; Value = $null }
  }

  [pscustomobject]@{ Exists = $true; Value = $property.$Name }
}

function Set-UserEnvironmentValue {
  param(
    [string]$Name,
    [AllowNull()][string]$Value,
    [bool]$Exists
  )

  $key = "HKCU:\Environment"
  if ($Exists) {
    Set-ItemProperty -Path $key -Name $Name -Value $Value
  } else {
    Remove-ItemProperty -Path $key -Name $Name -ErrorAction SilentlyContinue
  }
}

function Get-MuseAppxInfo {
  try {
    $package = Get-AppxPackage -Name "Facebook.Muse" -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $package) {
      return $null
    }

    $manifestPath = Join-Path $package.InstallLocation "AppxManifest.xml"
    if (-not (Test-Path -LiteralPath $manifestPath)) {
      return $null
    }

    [xml]$manifest = Get-Content -LiteralPath $manifestPath
    $application = $manifest.Package.Applications.Application |
      Where-Object { $_.Id -eq "App" } |
      Select-Object -First 1
    if (-not $application) {
      $application = $manifest.Package.Applications.Application | Select-Object -First 1
    }
    if (-not $application) {
      return $null
    }

    [pscustomobject]@{
      PackageFamilyName = $package.PackageFamilyName
      AppId = $application.Id
      InstallLocation = $package.InstallLocation
      Executable = (Join-Path $package.InstallLocation $application.Executable)
      ShellTarget = "shell:AppsFolder\$($package.PackageFamilyName)!$($application.Id)"
    }
  } catch {
    Write-Log "Get-MuseAppxInfo failed: $($_.Exception.Message)"
    return $null
  }
}

function Get-MuseExecutable {
  $candidates = New-Object System.Collections.Generic.List[string]

  $museExeEnv = Get-ConfigEnvironmentValue -Name "MUSE_EXE"
  if ($museExeEnv) {
    $candidates.Add($museExeEnv)
  }

  if (-not [string]::IsNullOrWhiteSpace($Config.exePath)) {
    if (Test-Path -LiteralPath $Config.exePath -PathType Leaf) {
      $candidates.Add($Config.exePath)
    } else {
      Write-Warning "Configured exePath not found: $($Config.exePath). Falling back to auto-detection."
    }
  }

  Get-CimInstance Win32_Process -Filter "Name = 'Muse.Root.exe' OR Name = 'Muse.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.ExecutablePath } |
    Select-Object -ExpandProperty ExecutablePath -First 5 |
    ForEach-Object { $candidates.Add($_) }

  $appx = Get-MuseAppxInfo
  if ($appx) {
    $candidates.Add($appx.Executable)
  }

  $knownDirs = @(
    (Join-Path $env:LOCALAPPDATA "Programs\Muse"),
    (Join-Path $env:LOCALAPPDATA "Muse"),
    (Join-Path $env:ProgramFiles "Muse")
  )
  if (${env:ProgramFiles(x86)}) {
    $knownDirs += (Join-Path ${env:ProgramFiles(x86)} "Muse")
  }

  foreach ($dir in $knownDirs) {
    $candidates.Add((Join-Path $dir "Muse.Root.exe"))
    $candidates.Add((Join-Path $dir "Muse.exe"))
  }

  $shortcutDirs = @(
    (Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"),
    (Join-Path $env:ProgramData "Microsoft\Windows\Start Menu\Programs")
  )

  foreach ($dir in $shortcutDirs) {
    if (Test-Path -LiteralPath $dir -PathType Container) {
      Get-ChildItem -LiteralPath $dir -Filter "Muse*.lnk" -Recurse -ErrorAction SilentlyContinue |
        Select-Object -First 10 |
        ForEach-Object {
          $target = Resolve-ShortcutTarget -ShortcutPath $_.FullName
          if ($target) {
            $candidates.Add($target)
          }
        }
    }
  }

  foreach ($candidate in ($candidates | Select-Object -Unique)) {
    if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
      return (Resolve-Path -LiteralPath $candidate).Path
    }
  }

  throw "Cannot find Muse executable. Run 'configure' or set MUSE_EXE / config.json exePath."
}

function Test-IsAppxExecutable {
  param([string]$Exe)

  $appx = Get-MuseAppxInfo
  if (-not $appx) {
    return $false
  }

  try {
    $resolvedExe = (Resolve-Path -LiteralPath $Exe).Path
    $resolvedAppxExe = (Resolve-Path -LiteralPath $appx.Executable).Path
    return $resolvedExe -eq $resolvedAppxExe
  } catch {
    return $false
  }
}

function Get-MuseProcesses {
  param([string]$Exe)

  $installDir = Split-Path -Parent $Exe
  $exeName = [System.IO.Path]::GetFileName($Exe)
  $names = @("Muse.Root.exe", "Muse.ChromeHost.exe", "Muse.FileWorker.exe", $exeName) | Select-Object -Unique

  Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
    Where-Object {
      ($_.Name -in $names) -or
      ($_.ExecutablePath -and $_.ExecutablePath.StartsWith($installDir, [System.StringComparison]::OrdinalIgnoreCase))
    } |
    ForEach-Object {
      [pscustomobject]@{
        Id = $_.ProcessId
        ProcessName = [System.IO.Path]::GetFileNameWithoutExtension($_.Name)
        Path = $_.ExecutablePath
        CommandLine = $_.CommandLine
        IsMain = ($_.Name -eq "Muse.Root.exe" -or $_.Name -eq $exeName)
      }
    }
}

function Stop-Muse {
  param([string]$Exe)

  Write-Host "Stopping Muse..."
  Write-Log "Stopping Muse"

  $processes = @(Get-MuseProcesses -Exe $Exe)
  foreach ($process in ($processes | Where-Object { $_.IsMain })) {
    try {
      $nativeProcess = Get-Process -Id $process.Id -ErrorAction Stop
      $nativeProcess.CloseMainWindow() | Out-Null
    } catch {
      Write-Log "CloseMainWindow failed for PID $($process.Id): $($_.Exception.Message)"
    }
  }

  if ($processes.Count -gt 0) {
    Start-Sleep -Seconds 1
  }

  $remaining = @(Get-MuseProcesses -Exe $Exe)
  foreach ($process in $remaining) {
    try {
      Stop-Process -Id $process.Id -Force
    } catch {
      Write-Log "Stop-Process failed for PID $($process.Id): $($_.Exception.Message)"
    }
  }

  Remove-Item -LiteralPath $PidFile -Force -ErrorAction SilentlyContinue
}

function Invoke-WithProxyEnvironment {
  param([scriptblock]$Script)

  $proxyNames = @(
    "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY",
    "http_proxy", "https_proxy", "all_proxy",
    "NO_PROXY", "no_proxy",
    "WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS"
  )

  $oldValues = @{}
  foreach ($name in $proxyNames) {
    $oldValues[$name] = [Environment]::GetEnvironmentVariable($name, "Process")
  }

  try {
    $env:HTTP_PROXY = $HttpProxy
    $env:HTTPS_PROXY = $HttpProxy
    $env:ALL_PROXY = $AllProxy
    $env:http_proxy = $HttpProxy
    $env:https_proxy = $HttpProxy
    $env:all_proxy = $AllProxy
    $env:NO_PROXY = $NoProxy
    $env:no_proxy = $NoProxy
    $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = "--proxy-server=$DefaultProxyUrl"

    & $Script
  } finally {
    foreach ($name in $proxyNames) {
      [Environment]::SetEnvironmentVariable($name, $oldValues[$name], "Process")
    }
  }
}

function Start-AppxMuse {
  param([string]$Exe)

  $appx = Get-MuseAppxInfo
  if (-not $appx) {
    throw "Cannot find Facebook.Muse Appx package metadata."
  }

  Write-Log "Launching Appx Muse through $($appx.ShellTarget)"

  $proxyValues = @(
    [pscustomobject]@{ Name = "HTTP_PROXY"; Value = $HttpProxy },
    [pscustomobject]@{ Name = "HTTPS_PROXY"; Value = $HttpProxy },
    [pscustomobject]@{ Name = "ALL_PROXY"; Value = $AllProxy },
    [pscustomobject]@{ Name = "NO_PROXY"; Value = $NoProxy },
    [pscustomobject]@{ Name = "WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS"; Value = "--proxy-server=$DefaultProxyUrl" }
  )

  $oldUserValues = @{}
  foreach ($proxyValue in $proxyValues) {
    $oldUserValues[$proxyValue.Name] = Get-UserEnvironmentValue -Name $proxyValue.Name
  }

  try {
    foreach ($proxyValue in $proxyValues) {
      Set-ItemProperty -Path "HKCU:\Environment" -Name $proxyValue.Name -Value $proxyValue.Value
    }
    Send-EnvironmentChanged

    Invoke-WithProxyEnvironment {
      Start-Process explorer.exe $appx.ShellTarget
    }

    $deadline = (Get-Date).AddSeconds(12)
    do {
      Start-Sleep -Milliseconds 500
      $running = @(Get-MuseProcesses -Exe $Exe | Where-Object { $_.IsMain })
    } while ($running.Count -eq 0 -and (Get-Date) -lt $deadline)

    if ($running.Count -gt 0) {
      Set-Content -Path $PidFile -Value $running[0].Id -Encoding ASCII
      Write-Log "Started Appx Muse PID: $($running[0].Id)"
    }
  } finally {
    foreach ($proxyValue in $proxyValues) {
      $oldValue = $oldUserValues[$proxyValue.Name]
      Set-UserEnvironmentValue -Name $proxyValue.Name -Value $oldValue.Value -Exists $oldValue.Exists
    }
    Send-EnvironmentChanged
  }
}

function New-MuseShortcut {
  param([switch]$AlsoDesktop)

  $startBat = Join-Path $ProjectDir "start.bat"
  $iconPath = Join-Path $ProjectDir "muse-icon.ico"
  $shortcutPath = Join-Path $ProjectDir "Muse with proxy.lnk"

  $ws = New-Object -ComObject WScript.Shell
  $lnk = $ws.CreateShortcut($shortcutPath)
  $lnk.TargetPath = $startBat
  $lnk.WorkingDirectory = $ProjectDir
  if (Test-Path -LiteralPath $iconPath -PathType Leaf) {
    $lnk.IconLocation = "$iconPath,0"
  }
  $lnk.WindowStyle = 7
  $lnk.Description = "Launch Muse Agent via local proxy ($($Config.proxyHost):$($Config.proxyPort))"
  $lnk.Save()

  Write-Host "Shortcut created: $shortcutPath"

  if ($AlsoDesktop) {
    $desktopPath = Join-Path ([Environment]::GetFolderPath("Desktop")) "Muse with proxy.lnk"
    Copy-Item -LiteralPath $shortcutPath -Destination $desktopPath -Force
    Write-Host "Desktop shortcut created: $desktopPath"
  }
}

function Invoke-Configure {
  $hasCliArgs = ($Port -gt 0) -or ($ProxyHost -ne "") -or ($Protocol -ne "") -or ($ExePath -ne "") -or $AutoDetectExe

  if ($hasCliArgs) {
    if ($Port -gt 0) { $Config.proxyPort = $Port }
    if ($ProxyHost -ne "") { $Config.proxyHost = $ProxyHost }
    if ($Protocol -ne "") { $Config.proxyProtocol = $Protocol }
    if ($AutoDetectExe) {
      $Config.exePath = ""
    } elseif ($ExePath -ne "") {
      if (-not (Test-Path -LiteralPath $ExePath -PathType Leaf)) {
        throw "Provided ExePath does not exist: $ExePath"
      }
      $Config.exePath = (Resolve-Path -LiteralPath $ExePath).Path
    }

    Save-ProxyConfig -Config $Config
    New-MuseShortcut
    Write-Host "Configuration saved to $ConfigPath"
    $Config | Format-List
    return
  }

  Write-Host "=== Muse Proxy Configuration ==="
  Write-Host "Press Enter to keep the current value in brackets."
  Write-Host ""

  $inHost = Read-Host "Proxy host [$($Config.proxyHost)]"
  if (-not [string]::IsNullOrWhiteSpace($inHost)) {
    $Config.proxyHost = $inHost.Trim()
  }

  $inPort = Read-Host "Proxy port [$($Config.proxyPort)]"
  if (-not [string]::IsNullOrWhiteSpace($inPort)) {
    $parsedPort = 0
    if (-not [int]::TryParse($inPort.Trim(), [ref]$parsedPort) -or $parsedPort -lt 1 -or $parsedPort -gt 65535) {
      throw "Invalid port number: $inPort"
    }
    $Config.proxyPort = $parsedPort
  }

  $inProto = Read-Host "Proxy protocol (http / socks5) [$($Config.proxyProtocol)]"
  if (-not [string]::IsNullOrWhiteSpace($inProto)) {
    $p = $inProto.Trim().ToLowerInvariant()
    if ($p -notin @("http", "socks5")) {
      throw "Protocol must be 'http' or 'socks5'."
    }
    $Config.proxyProtocol = $p
  }

  $exeModeLabel = if ([string]::IsNullOrWhiteSpace($Config.exePath)) { "auto" } else { $Config.exePath }
  Write-Host ""
  Write-Host "Muse .exe path (type 'auto' for automatic detection, or paste full path to .exe):"
  $inExe = Read-Host "Muse .exe path [$exeModeLabel]"
  if (-not [string]::IsNullOrWhiteSpace($inExe)) {
    $trimmedExe = $inExe.Trim().Trim('"')
    if ($trimmedExe -eq "auto") {
      $Config.exePath = ""
    } elseif (Test-Path -LiteralPath $trimmedExe -PathType Leaf) {
      $Config.exePath = (Resolve-Path -LiteralPath $trimmedExe).Path
    } else {
      throw "File not found: $trimmedExe"
    }
  }

  Save-ProxyConfig -Config $Config
  Write-Host ""
  Write-Host "Saved config.json:"
  $Config | Format-List

  try {
    $detected = Get-MuseExecutable
    Write-Host "Resolved Muse executable: $detected"
  } catch {
    Write-Warning $_.Exception.Message
  }

  $inDesktop = Read-Host "Create/update Desktop shortcut too? (y/N)"
  $alsoDesktop = ($inDesktop -match "^(y|yes)$")
  New-MuseShortcut -AlsoDesktop:$alsoDesktop
}

function Ensure-FirstRunDesktopShortcut {
  if (Test-Path -LiteralPath $FirstRunMarker -PathType Leaf) {
    return
  }

  try {
    New-MuseShortcut -AlsoDesktop
    Set-Content -LiteralPath $FirstRunMarker -Value (Get-Date -Format "o") -Encoding ASCII
    Write-Log "Created first-run Desktop shortcut."
  } catch {
    Write-Warning "Failed to create Desktop shortcut on first run: $($_.Exception.Message)"
    Write-Log "First-run Desktop shortcut failed: $($_.Exception.Message)"
  }
}

function Start-Muse {
  Ensure-FirstRunDesktopShortcut
  $exe = Get-MuseExecutable

  Write-Host "Starting Muse with proxy..."
  Write-Host "Executable: $exe"
  Write-Host "HTTP_PROXY: $HttpProxy"
  Write-Host "ALL_PROXY: $AllProxy"
  Write-Host "Log: $LogFile"

  if (-not (Test-ProxyEndpoint -ProxyUrl $DefaultProxyUrl)) {
    Write-Warning "Local proxy $DefaultProxyUrl does not appear to be listening. Make sure your proxy client (e.g. pattng) is running."
    Write-Log "Warning: Proxy $DefaultProxyUrl not reachable before launch"
  }

  Write-Log "Starting Muse with proxy"
  Write-Log "Executable: $exe"
  Write-Log "HTTP_PROXY: $HttpProxy"
  Write-Log "ALL_PROXY: $AllProxy"

  Stop-Muse -Exe $exe

  if (Test-IsAppxExecutable -Exe $exe) {
    Start-AppxMuse -Exe $exe
  } else {
    Invoke-WithProxyEnvironment {
      $process = Start-Process -FilePath $exe -WorkingDirectory (Split-Path -Parent $exe) -PassThru
      Set-Content -Path $PidFile -Value $process.Id -Encoding ASCII
      Write-Log "Started standalone Muse PID: $($process.Id)"
    }
  }

  Start-Sleep -Seconds 1

  $running = @(Get-MuseProcesses -Exe $exe)
  if ($running.Count -gt 0) {
    Write-Host "Muse started."
    $running | Select-Object Id, ProcessName, Path | Format-Table -AutoSize
  } else {
    Write-Host "Muse may not have started. Check log: $LogFile"
    exit 1
  }
}

function Show-Status {
  $exe = Get-MuseExecutable
  $running = @(Get-MuseProcesses -Exe $exe)

  Write-Host "Proxy: $DefaultProxyUrl"
  Write-Host "Executable: $exe"

  if ($running.Count -gt 0) {
    Write-Host "Muse is running."
    $running | Select-Object Id, ProcessName, Path | Format-Table -AutoSize
  } else {
    Write-Host "Muse is not running."
  }
}

function Show-Log {
  if (!(Test-Path -LiteralPath $LogFile)) {
    New-Item -ItemType File -Force -Path $LogFile | Out-Null
  }

  Get-Content -Path $LogFile -Tail 100 -Wait
}

switch ($Command) {
  "start"     { Start-Muse }
  "stop"      { Stop-Muse -Exe (Get-MuseExecutable) }
  "restart"   {
    $exe = Get-MuseExecutable
    Stop-Muse -Exe $exe
    Start-Muse
  }
  "status"    { Show-Status }
  "log"       { Show-Log }
  "configure" { Invoke-Configure }
  "shortcut"  { New-MuseShortcut }
}
