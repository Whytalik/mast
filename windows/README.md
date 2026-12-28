# Mast for Windows

A test version. It does what Mast on a Mac does, except for apps and night time, which are still to come:

- **Breaks:** 50 minutes of work, 10 of rest, on every display. A break waits until your call is over and can be postponed twice.
- **Blocked sites:** groups with their own days and hours, free time, and a list of adult sites you can add to.
- **A PIN** for the settings, "Unblock" for an hour, three times a day, and five days off a year. A forgotten PIN resets after 24 hours, or with a code from the phone of someone you trust.

It needs Windows 10 (2004 or later) or Windows 11, 64-bit, and an administrator password for the installation.

## Install

1. Download `Mast-Setup` from [Releases](https://github.com/Whytalik/mast/releases); versions for Windows are named `windows-v…`.
2. Open it. The file is not signed yet, so Windows says "Windows protected your PC". Choose **More info**, then **Run anyway**.
3. Finish the short setup. Nothing is limited before that.

Mast then sits beside the clock, perhaps behind the small arrow. To remove it, use **Settings → Apps → Installed apps**; the hosts file and the browser rules go back to how they were.

Not for a computer managed by an employer or a school: Mast adds rules to browsers, and they may have their own.

## What it changes

| Where | What |
|---|---|
| `C:\Program Files\Mast` | the app and its service, `MastService` |
| `C:\ProgramData\Mast` | your settings, the PIN as a PBKDF2 hash and the key of the paired phone; only administrators can open it |
| `C:\Windows\System32\drivers\etc\hosts` | a section between the `mast-blocks` markers |
| `HKLM\SOFTWARE\Policies` | rules for Chrome, Edge, Brave, Vivaldi, Chromium and Firefox: DNS over HTTPS off, sites closed at all hours blocked. The browser says it is "managed by your organization" |
| `%LOCALAPPDATA%\Mast` | the countdown, the breaks you took, and the log `Mast.log` |

Mast makes no network requests.

## When something goes wrong

- **A closed site still opens:** reload it, then restart the browser. A VPN goes around the blocks.
- **The antivirus complains about the hosts file:** Mast writes the closed sites there. Tell us which antivirus it was.
- Anything else: [open an issue](https://github.com/Whytalik/mast/issues) with the last lines of `%LOCALAPPDATA%\Mast\Mast.log`.

It is built with [Avalonia](https://avaloniaui.net), [QRCoder](https://github.com/codebude/QRCoder) and .NET. The licenses of everything inside are in `C:\Program Files\Mast\licenses`.

## Build

On Windows with the .NET 10 SDK and Inno Setup 6: `windows/build.ps1`. `Core` holds the rules, `Service` closes the sites, `App` is the window and the timer, `Render` draws every screen to a picture, `Tests` checks the rules and the service. The app talks to the service over the named pipe `mast`.
