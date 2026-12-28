# Muse Proxy

[فارسی (Persian README)](README.fa.md)

A lightweight Windows launcher that routes **only** **Muse Agent** (`Facebook.Muse`) traffic through your local proxy (such as `127.0.0.1:7890` from `pattng`, Clash, v2rayN, etc.) — without enabling a system-wide Windows proxy or full TUN mode.

## Features

- **Per-App Proxy Only:** Keeps Windows system proxy untouched; only Muse receives the proxy settings.
- **Microsoft Store & Standalone Support:** Works with the Microsoft Store version (`Facebook.Muse`) as well as standalone `.exe` installations.
- **Auto-Detect or Manual `.exe`:** Automatically detects `Muse.Root.exe` / `Muse.exe` (from running processes, Store Appx manifest, common install folders, or Start Menu shortcuts), or lets you specify a custom `.exe` path.
- **Configurable Port & Protocol:** Easily change the proxy host, port, and protocol (`http` or `socks5`) via `configure.bat`, `config.json`, CLI flags, or environment variables.
- **Dedicated Shortcut:** Generates `Muse with proxy.lnk` with the Muse icon (optionally on your Desktop as well).
- **WebView2 + .NET Support:** Passes both standard proxy environment variables (`HTTP_PROXY`, `HTTPS_PROXY`, `ALL_PROXY`, `NO_PROXY`) and `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS`.

## Quick Start

1. Make sure your local proxy client (e.g. `pattng` on port `7890`) is running.
2. Double-click **`configure.bat`** (optional if you use the default `http://127.0.0.1:7890` and auto-detect) to set your port/path and generate **`Muse with proxy.lnk`**.
3. Double-click **`Muse with proxy.lnk`** (or **`start.bat`**) to launch Muse through your local proxy.

## Configuration

Settings are stored in `config.json`:

```json
{
  "proxyHost": "127.0.0.1",
  "proxyPort": 7890,
  "proxyProtocol": "http",
  "noProxy": "localhost,127.0.0.1,::1",
  "exePath": ""
}
```

- Leave `"exePath": ""` for **automatic detection**, or set it to a full path like `"C:\\Path\\To\\Muse.Root.exe"`.

### Interactive Setup

Run `configure.bat` or:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\muse-proxy.ps1 configure
```

### Non-Interactive CLI Configuration

```powershell
# Change port to 10808 and protocol to socks5
.\muse-proxy.ps1 configure -Port 10808 -Protocol socks5

# Set a manual .exe path
.\muse-proxy.ps1 configure -ExePath "C:\Path\To\Muse.exe"

# Reset back to auto-detection
.\muse-proxy.ps1 configure -AutoDetectExe
```

### Environment Variable Overrides

You can also override settings per session:
- `MUSE_PROXY_HOST`
- `MUSE_PROXY_PORT`
- `MUSE_PROXY_PROTOCOL` (`http` or `socks5`)
- `MUSE_HTTP_PROXY`
- `MUSE_ALL_PROXY`
- `MUSE_NO_PROXY`
- `MUSE_EXE`

## Commands

```powershell
.\muse-proxy.ps1 start      # Stop existing Muse processes and launch via proxy
.\muse-proxy.ps1 stop       # Stop running Muse processes
.\muse-proxy.ps1 restart    # Restart Muse via proxy
.\muse-proxy.ps1 status     # Show resolved exe, proxy URL, and running PIDs
.\muse-proxy.ps1 log        # Tail %LOCALAPPDATA%\muse-proxy\Logs\muse-proxy.log
.\muse-proxy.ps1 configure  # Interactive or CLI configuration
.\muse-proxy.ps1 shortcut   # Regenerate "Muse with proxy.lnk"
```

## How It Works

For Microsoft Store (`Appx` / `MSIX`) apps launched via `shell:AppsFolder\...`, child processes inherit user environment variables from Explorer rather than the calling terminal. `muse-proxy.ps1` temporarily sets the proxy variables in `HKCU:\Environment`, broadcasts `WM_SETTINGCHANGE`, launches `Facebook.Muse`, waits for `Muse.Root.exe` to start, and immediately restores `HKCU:\Environment` to its previous state.
