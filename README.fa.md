# Muse Proxy (پروکسی اختصاصی Muse Agent)

[English README](README.md)

یک لانچر سبک برای ویندوز که **فقط** ترافیک نرم‌افزار **Muse Agent** (`Facebook.Muse`) را از طریق پروکسی لوکال سیستم شما (مثل پورت `7890` در `pattng`، Clash، v2rayN و غیره) عبور می‌دهد — بدون نیاز به فعال کردن پروکسی سراسری ویندوز یا حالت تانل (TUN).

## امکانات

- **پروکسی اختصاصی فقط برای یک برنامه:** تنظیمات پروکسی ویندوز دست‌نخورده باقی می‌ماند و فقط Muse از پروکسی استفاده می‌کند.
- **پشتیبانی از نسخه مایکروسافت استور و نسخه معمولی:** هم با نسخه‌ی نصب‌شده از Microsoft Store (`Facebook.Muse`) و هم با فایل `.exe` مستقل کار می‌کند.
- **تشخیص خودکار یا تنظیم دستی مسیر `.exe`:** مسیر `Muse.Root.exe` / `Muse.exe` را به‌صورت خودکار (از پروسه‌های در حال اجرا، مانیفست استور، پوشه‌های متداول و شورتکات‌های Start Menu) پیدا می‌کند، یا می‌توانید مسیر دلخواه خودتان را دستی بدهید.
- **تنظیم آسان پورت و پروتکل:** امکان تغییر هاست، پورت و پروتکل (`http` یا `socks5`) از طریق `configure.bat`، فایل `config.json`، پارامترهای خط فرمان یا متغیرهای محیطی.
- **ساخت شورتکات اختصاصی:** فایل `Muse with proxy.lnk` را با آیکون خود Muse می‌سازد (با امکان ساخت کپی روی دسکتاپ).
- **پشتیبانی از WebView2 و .NET:** هم متغیرهای استاندارد (`HTTP_PROXY`, `HTTPS_PROXY`, `ALL_PROXY`, `NO_PROXY`) و هم `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS` را ست می‌کند.

## شروع سریع

1. مطمئن شوید کلاینت پروکسی لوکال شما (مثلاً `pattng` روی پورت `7890`) روشن است.
2. فایل **`configure.bat`** را اجرا کنید (اگر از پورت پیش‌فرض `7890` و تشخیص خودکار استفاده می‌کنید اختیاری است) تا تنظیمات ذخیره و شورتکات **`Muse with proxy.lnk`** ساخته شود.
3. روی **`Muse with proxy.lnk`** (یا **`start.bat`**) کلیک کنید تا Muse با پروکسی باز شود.

## تنظیمات

تنظیمات در فایل `config.json` ذخیره می‌شوند:

```json
{
  "proxyHost": "127.0.0.1",
  "proxyPort": 7890,
  "proxyProtocol": "http",
  "noProxy": "localhost,127.0.0.1,::1",
  "exePath": ""
}
```

- اگر `"exePath": ""` باشد، برنامه مسیر `.exe` را **به‌صورت خودکار** پیدا می‌کند. برای تنظیم دستی، مسیر کامل فایل را وارد کنید.

### تنظیم تعاملی (ویزارد ساده)

فایل `configure.bat` را اجرا کنید یا دستور زیر را بزنید:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\muse-proxy.ps1 configure
```

### تنظیم از طریق خط فرمان

```powershell
# تغییر پورت به 10808 و پروتکل به socks5
.\muse-proxy.ps1 configure -Port 10808 -Protocol socks5

# تنظیم دستی مسیر .exe
.\muse-proxy.ps1 configure -ExePath "C:\Path\To\Muse.exe"

# بازگشت به حالت تشخیص خودکار
.\muse-proxy.ps1 configure -AutoDetectExe
```

### متغیرهای محیطی (اختیاری)

در صورت نیاز می‌توانید با متغیرهای زیر تنظیمات را موقتاً بازنویسی کنید:
- `MUSE_PROXY_HOST`
- `MUSE_PROXY_PORT`
- `MUSE_PROXY_PROTOCOL` (`http` یا `socks5`)
- `MUSE_HTTP_PROXY`
- `MUSE_ALL_PROXY`
- `MUSE_NO_PROXY`
- `MUSE_EXE`

## دستورات

```powershell
.\muse-proxy.ps1 start      # بستن پروسه‌های قبلی و اجرای Muse با پروکسی
.\muse-proxy.ps1 stop       # بستن Muse
.\muse-proxy.ps1 restart    # راه‌اندازی مجدد با پروکسی
.\muse-proxy.ps1 status     # نمایش مسیر exe، آدرس پروکسی و وضعیت اجرا
.\muse-proxy.ps1 log        # مشاهده زنده لاگ‌ها در %LOCALAPPDATA%\muse-proxy\Logs\muse-proxy.log
.\muse-proxy.ps1 configure  # تنظیم پورت و مسیر exe
.\muse-proxy.ps1 shortcut   # ساخت مجدد شورتکات Muse with proxy.lnk
```

## نحوه عملکرد

برنامه‌های مایکروسافت استور (`Appx` / `MSIX`) هنگام اجرا از طریق `shell:AppsFolder\...` متغیرهای محیطی خود را از Explorer می‌گیرند. اسکریپت `muse-proxy.ps1` به‌صورت لحظه‌ای متغیرهای پروکسی را در `HKCU:\Environment` قرار می‌دهد، پیام `WM_SETTINGCHANGE` را ارسال می‌کند، `Facebook.Muse` را اجرا می‌کند و بلافاصله بعد از بالا آمدن `Muse.Root.exe`، رجیستری کاربر را به حالت قبلی برمی‌گرداند.
