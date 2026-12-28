<div align="center">

# Muse Proxy (پروکسی اختصاصی Muse Agent)

**لانچر سبک برای عبور دادن ترافیک فقط نرم‌افزار Muse Agent از پروکسی لوکال ویندوز**  
بدون نیاز به فعال کردن پروکسی سراسری ویندوز یا حالت تانل (TUN)

[![Platform](https://img.shields.io/badge/Platform-Windows%2010%2F11-0078D6?style=for-the-badge&logo=windows)](https://github.com/naserme/muse-proxy)
[![Runtime](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE?style=for-the-badge&logo=powershell)](https://github.com/naserme/muse-proxy)
[![Target](https://img.shields.io/badge/Muse-Microsoft%20Store%20%26%20EXE-7C3AED?style=for-the-badge)](https://github.com/naserme/muse-proxy)
[![Proxy](https://img.shields.io/badge/Protocol-HTTP%20%7C%20SOCKS5-10B981?style=for-the-badge)](https://github.com/naserme/muse-proxy)

[English](README.md) · [فارسی (Persian)](README.fa.md)

</div>

---

## چرا Muse Proxy؟

بیشتر ابزارهای پروکسی یا **کل ترافیک ویندوز** را روی پروکسی می‌برند یا نیاز به **حالت TUN/VPN** دارند.  
**Muse Proxy** تنظیمات پروکسی را فقط برای **Muse Agent** (`Facebook.Muse`) — شامل بخش **.NET** و **WebView2** — اعمال می‌کند و بقیه‌ی برنامه‌های سیستم را دست‌نخورده باقی می‌گذارد.

## امکانات

| قابلیت | توضیح |
| :--- | :--- |
| **پروکسی اختصاصی یک برنامه** | فقط ترافیک Muse از پروکسی لوکال عبور می‌کند؛ پروکسی ویندوز خاموش می‌ماند. |
| **نسخه مایکروسافت استور و معمولی** | سازگار با نسخه‌ی Microsoft Store (`Facebook.Muse`) و فایل‌های `.exe` مستقل. |
| **تشخیص خودکار یا مسیر دستی `.exe`** | مسیر `Muse.Root.exe` / `Muse.exe` را خودکار پیدا می‌کند یا مسیر دلخواه شما را می‌گیرد. |
| **تنظیم پورت و پروتکل** | تغییر سریع هاست، پورت و پروتکل (`http` یا `socks5`) با ویزارد، JSON یا خط فرمان. |
| **شورتکات اختصاصی** | ساخت فایل **`Muse with proxy.lnk`** با آیکون رسمی Muse (و امکان کپی روی دسکتاپ). |
| **پشتیبانی از WebView2 و .NET** | ست کردن `HTTP_PROXY`, `HTTPS_PROXY`, `ALL_PROXY`, `NO_PROXY` و `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS`. |
| **بررسی پورت و ثبت لاگ** | در صورت خاموش بودن پورت پروکسی هشدار می‌دهد و لاگ‌ها را در `%LOCALAPPDATA%\muse-proxy\Logs` ذخیره می‌کند. |

---

## شروع سریع

1. **پروکسی لوکال خود را روشن کنید** (مثلاً `pattng`، Clash یا v2rayN روی پورت `7890`).
2. **تنظیمات (اختیاری):** فایل **`configure.bat`** را اجرا کنید تا پورت، پروتکل یا مسیر `.exe` را تنظیم کنید و شورتکات **`Muse with proxy.lnk`** ساخته شود.
3. **اجرا:** روی **`start.bat`** کلیک کنید (در اولین اجرا به‌صورت خودکار شورتکات **`Muse with proxy.lnk`** روی **دسکتاپ** شما ساخته می‌شود) یا مستقیماً از شورتکات دسکتاپ استفاده کنید.

> اگر Muse از قبل بدون پروکسی باز باشد، اسکریپت ابتدا پروسه‌های قبلی را می‌بندد و سپس نسخه‌ی پروکسی‌دار را اجرا می‌کند.

---

## نحوه عملکرد

```mermaid
flowchart LR
    A[Muse with proxy.lnk / start.bat] --> B[muse-proxy.ps1]
    B --> C{تشخیص فایل اجرایی}
    C -->|خودکار| D[پروسه فعال / Store Appx / مسیرهای متداول]
    C -->|دستی| E[config.json exePath / MUSE_EXE]
    D & E --> F[بستن پروسه‌های قبلی Muse]
    F --> G[ست کردن موقت HKCU Environment + WM_SETTINGCHANGE]
    G --> H[اجرای Muse.Root.exe + WebView2 با پروکسی]
    H --> I[بازگرداندن فوری HKCU Environment به حالت قبل]
```

برنامه‌های مایکروسافت استور (`Appx` / `MSIX`) هنگام اجرا از طریق `shell:AppsFolder\...` متغیرهای محیطی خود را از **Explorer** می‌گیرند. اسکریپت `muse-proxy.ps1` به‌صورت لحظه‌ای متغیرهای پروکسی را در `HKCU:\Environment` قرار می‌دهد، پیام `WM_SETTINGCHANGE` می‌فرستد، `Facebook.Muse` را اجرا می‌کند و بلافاصله بعد از بالا آمدن `Muse.Root.exe` رجیستری کاربر را به حالت قبلی برمی‌گرداند.

---

## تنظیمات

### ۱. فایل `config.json`

```json
{
  "proxyHost": "127.0.0.1",
  "proxyPort": 7890,
  "proxyProtocol": "http",
  "noProxy": "localhost,127.0.0.1,::1",
  "exePath": ""
}
```

- اگر `"exePath": ""` باشد، مسیر به‌صورت **خودکار** پیدا می‌شود؛ برای تنظیم دستی، مسیر کامل `.exe` را وارد کنید.

### ۲. ویزارد تعاملی

فایل **`configure.bat`** را اجرا کنید یا در پاورشل بزنید:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\muse-proxy.ps1 configure
```

### ۳. تنظیم سریع از خط فرمان

```powershell
# تغییر پورت به 10808 و پروتکل به socks5
.\muse-proxy.ps1 configure -Port 10808 -Protocol socks5

# تنظیم دستی مسیر .exe
.\muse-proxy.ps1 configure -ExePath "C:\Path\To\Muse.exe"

# بازگشت به حالت تشخیص خودکار
.\muse-proxy.ps1 configure -AutoDetectExe
```

### ۴. متغیرهای محیطی (اختیاری)

| متغیر | نمونه | کاربرد |
| :--- | :--- | :--- |
| `MUSE_PROXY_HOST` | `127.0.0.1` | تغییر هاست پروکسی |
| `MUSE_PROXY_PORT` | `7890` | تغییر پورت پروکسی |
| `MUSE_PROXY_PROTOCOL` | `http` / `socks5` | تغییر پروتکل پروکسی |
| `MUSE_HTTP_PROXY` | `http://127.0.0.1:7890` | آدرس کامل پروکسی HTTP/HTTPS |
| `MUSE_ALL_PROXY` | `socks5://127.0.0.1:7890` | آدرس کامل `ALL_PROXY` |
| `MUSE_NO_PROXY` | `localhost,127.0.0.1,::1` | لیست استثناها |
| `MUSE_EXE` | `C:\...\Muse.Root.exe` | مسیر دستی فایل اجرایی |

---

## دستورات خط فرمان

| دستور | عملکرد |
| :--- | :--- |
| `.\muse-proxy.ps1 start` | بستن پروسه‌های قبلی و اجرای Muse با پروکسی |
| `.\muse-proxy.ps1 stop` | بستن پروسه‌های در حال اجرای Muse |
| `.\muse-proxy.ps1 restart` | راه‌اندازی مجدد Muse با پروکسی |
| `.\muse-proxy.ps1 status` | نمایش آدرس پروکسی، مسیر `.exe` و PIDهای فعال |
| `.\muse-proxy.ps1 log` | نمایش زنده لاگ‌ها در `%LOCALAPPDATA%\muse-proxy\Logs\muse-proxy.log` |
| `.\muse-proxy.ps1 configure` | اجرای ویزارد تنظیمات یا اعمال پارامترهای خط فرمان |
| `.\muse-proxy.ps1 shortcut` | ساخت مجدد شورتکات `Muse with proxy.lnk` |

---

## عیب‌یابی سریع

- **هشدار `Local proxy ... does not appear to be listening`:**  
  مطمئن شوید برنامه‌ی پروکسی شما (`pattng`، Clash، v2rayN و...) روشن است و روی همان پورت گوش می‌دهد.
- **پیدا نشدن فایل اجرایی Muse:**  
  مطمئن شوید Muse از Microsoft Store نصب شده باشد، یا با `configure.bat` مسیر `.exe` را دستی بدهید.
- **بررسی لاگ‌ها:**  
  دستور `.\muse-proxy.ps1 log` را اجرا کنید.
