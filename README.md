<div align="center">

# Muse Proxy

**Per-app local proxy launcher for Muse Agent on Windows**  
Route **only** Muse traffic through your local proxy (`127.0.0.1:7890`, Clash, v2rayN, pattng, etc.) without enabling a Windows system-wide proxy or TUN mode.

[![Platform](https://img.shields.io/badge/Platform-Windows%2010%2F11-0078D6?style=for-the-badge&logo=windows)](https://github.com/naserme/muse-proxy)
[![Runtime](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE?style=for-the-badge&logo=powershell)](https://github.com/naserme/muse-proxy)
[![Target](https://img.shields.io/badge/Muse-Microsoft%20Store%20%26%20EXE-7C3AED?style=for-the-badge)](https://github.com/naserme/muse-proxy)
[![Proxy](https://img.shields.io/badge/Protocol-HTTP%20%7C%20SOCKS5-10B981?style=for-the-badge)](https://github.com/naserme/muse-proxy)

[English](README.md) · [فارسی (Persian)](README.fa.md)

</div>

---

## Why Muse Proxy?

Most proxy clients either set a **system-wide Windows proxy** (affecting every app on your PC) or require **TUN/VPN mode**. **Muse Proxy** isolates the proxy configuration strictly to **Muse Agent** (`Facebook.Muse`) — including both its **.NET HTTP stack** and **WebView2** browser host — and leaves the rest of Windows untouched.

## Features

| Feature | Description |
| :--- | :--- |
| **Per-App Isolation** | Routes only Muse traffic through your local proxy; system proxy remains off. |
| **Store & Standalone Support** | Works seamlessly with Microsoft Store (`Facebook.Muse` MSIX/Appx) and standalone `.exe` builds. |
| **Auto-Detect or Manual `.exe`** | Finds `Muse.Root.exe` / `Muse.exe` automatically, or lets you pin a custom path. |
| **Flexible Port & Protocol** | Configure host, port, and protocol (`http` or `socks5`) via wizard, JSON, CLI, or env vars. |
| **One-Click Shortcut** | Generates **`Muse with proxy.lnk`** with the official Muse icon (and optional Desktop copy). |
| **WebView2 + .NET Ready** | Injects `HTTP_PROXY`, `HTTPS_PROXY`, `ALL_PROXY`, `NO_PROXY`, and `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS`. |
| **Live Port Check & Logs** | Warns if your local proxy port isn't listening and logs runs to `%LOCALAPPDATA%\muse-proxy\Logs`. |

---

## Quick Start

1. **Start your local proxy** (e.g. `pattng`, Clash, or v2rayN listening on `127.0.0.1:7890`).
2. **Configure (optional):** Double-click **`configure.bat`** to customize the port, protocol, or `.exe` path and generate **`Muse with proxy.lnk`**.
3. **Launch:** Double-click **`start.bat`** (on first run, it automatically creates **`Muse with proxy.lnk`** on your **Desktop**) or use the Desktop shortcut directly.

> If Muse is already running without a proxy, Muse Proxy cleanly stops the existing background processes first so the new proxied instance takes over.

---

## How It Works

```mermaid
flowchart LR
    A[Muse with proxy.lnk / start.bat] --> B[muse-proxy.ps1]
    B --> C{Resolve Executable}
    C -->|Auto| D[Running Process / Store Appx / Known Paths]
    C -->|Manual| E[config.json exePath / MUSE_EXE]
    D & E --> F[Stop stale Muse processes]
    F --> G[Set HKCU Environment + WM_SETTINGCHANGE]
    G --> H[Launch Muse.Root.exe + WebView2 via Proxy]
    H --> I[Restore HKCU Environment Immediately]
```

Because Microsoft Store (`Appx` / `MSIX`) apps launched through `shell:AppsFolder\...` inherit user environment variables from **Explorer** rather than the terminal, `muse-proxy.ps1` temporarily writes the proxy variables to `HKCU:\Environment`, broadcasts `WM_SETTINGCHANGE`, waits for `Muse.Root.exe` to start, and immediately restores `HKCU:\Environment` to its exact previous state.

---

## Configuration

### 1. `config.json`

```json
{
  "proxyHost": "127.0.0.1",
  "proxyPort": 7890,
  "proxyProtocol": "http",
  "noProxy": "localhost,127.0.0.1,::1",
  "exePath": ""
}
```

- Set `"exePath": ""` for **automatic detection**, or provide a full path such as `"C:\\Path\\To\\Muse.Root.exe"`.

### 2. Interactive Wizard

Double-click **`configure.bat`** or run:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\muse-proxy.ps1 configure
```

### 3. CLI Flags (Non-Interactive)

```powershell
# Change port to 10808 and protocol to socks5
.\muse-proxy.ps1 configure -Port 10808 -Protocol socks5

# Set a manual .exe path
.\muse-proxy.ps1 configure -ExePath "C:\Path\To\Muse.exe"

# Switch back to automatic .exe detection
.\muse-proxy.ps1 configure -AutoDetectExe
```

### 4. Environment Variable Overrides

| Variable | Example | Purpose |
| :--- | :--- | :--- |
| `MUSE_PROXY_HOST` | `127.0.0.1` | Override proxy host |
| `MUSE_PROXY_PORT` | `7890` | Override proxy port |
| `MUSE_PROXY_PROTOCOL` | `http` / `socks5` | Override proxy protocol |
| `MUSE_HTTP_PROXY` | `http://127.0.0.1:7890` | Full HTTP/HTTPS proxy URL |
| `MUSE_ALL_PROXY` | `socks5://127.0.0.1:7890` | Full `ALL_PROXY` URL |
| `MUSE_NO_PROXY` | `localhost,127.0.0.1,::1` | Bypass list |
| `MUSE_EXE` | `C:\...\Muse.Root.exe` | Override executable path |

---

## CLI Commands

| Command | Action |
| :--- | :--- |
| `.\muse-proxy.ps1 start` | Stop existing Muse processes and launch with proxy |
| `.\muse-proxy.ps1 stop` | Stop all running Muse processes |
| `.\muse-proxy.ps1 restart` | Restart Muse with proxy |
| `.\muse-proxy.ps1 status` | Show active proxy URL, resolved `.exe`, and running PIDs |
| `.\muse-proxy.ps1 log` | Stream `%LOCALAPPDATA%\muse-proxy\Logs\muse-proxy.log` |
| `.\muse-proxy.ps1 configure` | Run interactive setup or apply CLI config flags |
| `.\muse-proxy.ps1 shortcut` | Regenerate `Muse with proxy.lnk` |

---

## Troubleshooting

- **Warning: `Local proxy ... does not appear to be listening`**  
  Make sure your proxy app (`pattng`, Clash, v2rayN, etc.) is running and listening on the configured port.
- **Store app not found**  
  Ensure **Muse** is installed from Microsoft Store, or run `configure.bat` and paste the `.exe` path manually.
- **Check logs**  
  Run `.\muse-proxy.ps1 log` to inspect launch events and PIDs.
