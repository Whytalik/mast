# Troubleshooting

The log is in `~/Library/Logs/Mast.log`. Its last lines help in an issue. Look through them first: names of your listed apps may appear there.

## A closed site still opens

1. Reload the page. One that was already open may keep working until then.
2. Look at the group under **Blocks**: is it closed right now, or is it free time?
3. Is the address you see on the list? Mast adds the usual subdomains (`www`, `m`, `mobile`, `old`, `new`, `web`, `app`). In Chrome, Edge, Brave, Vivaldi, Chromium and Arc a policy covers all of them for groups without open hours; quit and reopen the browser after a change, because one that is already running may not notice it. Elsewhere add the others by hand.
4. Turn off your VPN or proxy and try again. Many bring their own DNS and never look at `/etc/hosts`.
5. An adult site? Only the 540 most visited are on the list. Add it under **Blocks**, below the switch.
6. Restart the browser. Firefox reads its policies only when it starts.

To see what the Mac itself thinks, run this in the terminal. A blocked site shows `0.0.0.0` or `::`:

```
dscacheutil -q host -a name youtube.com
```

## The browser says it is "managed by your organization"

That is Mast. A browser that resolves names over HTTPS would ignore the blocks, so Mast sets a policy that turns this off and lists the closed sites. In Chrome, `chrome://policy` shows what is set. Uninstalling Mast removes it.

## macOS says iCloud Private Relay is unavailable

Also Mast. With Private Relay on, Safari would go around the blocks. This follows Apple's instructions for networks, but has not been tried on an account with iCloud+. It can work again after uninstalling.

## A site stays closed after "Unblock"

Give Chrome and its relatives ten seconds, then reload the page. If they missed the change, they notice within 15 minutes, or at once after you quit and reopen them. Firefox always needs that for adult sites.

## The icon is not in the menu bar

macOS hides icons that do not fit beside the camera notch. Quit another menu bar app, or hold Command and drag the Mast icon to the right. Opening Mast from Applications always shows its window.

## An app is frozen or does not open

It is asleep: its group is closed, or it is night. A hint says until when. It wakes by itself with everything in it.

If an app stays frozen when its time has come, restart the service, which wakes whatever it had stopped:

```
sudo launchctl kickstart -k system/app.mast.blockd
```

## Breaks do not come

- During free time, at night and on days without breaks there are none. **Overview** shows the next one.
- A call is going on. A browser counts as in a call for 15 minutes after it last used the microphone, as long as it plays sound.
- You were away for as long as a break, so the countdown started again.

## Mast says its service is not running

Install it again. Settings stay:

```
mast-setup install
```

## I updated, but nothing changed

`brew upgrade mast` only builds the new version. `mast-setup install` puts it in place.

## I forgot the PIN

Choose **Forgot it?** on the PIN pad. The PIN is removed after 24 hours, and the limits stay until then. On a Mac set up for someone else, an administrator password is needed instead.

If a phone is paired, ask for the 6 digits its authenticator app shows for Mast, type them, and choose a new PIN. A code works once, and after 5 wrong ones you wait 15 minutes. If right codes are refused, compare the clocks: the Mac and the phone may differ by half a minute at most. If the phone is lost, use the administrator password.

## I removed the Homebrew package, but the sites are still closed

```
sudo bash "/Library/Application Support/Mast/uninstall.sh"
```
