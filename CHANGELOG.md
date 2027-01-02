# Changelog

Versions follow [Semantic Versioning](https://semver.org).

## 1.5.0 (2027-01-02)

- **Eye rest**, off until you switch it on in the settings: every 20 minutes a banner in the middle of the screen reminds you to look far away and close your eyes for a moment. It goes away after 20 seconds and does not stop you from working. It never comes during a call. Choose how often and for how long.

## 1.4.0 (2026-12-28)

- **Pair a phone** to reset a forgotten PIN. Someone you trust scans a QR code with an authenticator app such as Google Authenticator, and from then on only the 6 digits on their phone, or an administrator, reset the PIN; waiting 24 hours no longer does. One phone at a time, and it works without the internet.
- The settings lock again after 2 minutes without a click or a key. Changes that are not saved by then are dropped.
- With a PIN, "Unblock 1 h" and "Day off" are hidden until it is entered.
- A break covers an app in full screen also while the window of Mast is open. Before, the break ran but stayed out of sight.

## 1.3.0 (2026-12-26)

- "Disable blocking" is now **Unblock 1 h**, and there are three a day. Choose another number, 0 to 5, in the settings: once a day, and it counts from the next 04:00.
- **Block again** closes everything before the hour is over, without the PIN.
- **Day off** opens everything until 04:00, for holidays. There are five a year.
- An unblock no longer starts the work time from the beginning, so breaks come even on a day with several unblocks.
- An open Chrome opens and closes sites within seconds after a change. Before, a site could stay closed until the browser was restarted. Edge, Brave, Vivaldi and Arc get the same rules, but were not tried.
- No hint about a break while it waits for a call. A pause of a few seconds in the sound no longer counts as the end of the call, and a hint after a call names the time that is really left.

## 1.2.0 (2026-12-23)

- Add your own adult sites to the list, under Blocks. They close with the same switch, with their usual subdomains.
- The list of adult sites is shorter: the 540 most visited instead of about 80,000 names. Rarely visited ones are no longer on it. Some ordinary sites that were on it by mistake, such as kinopoisk.ru, open again.

## 1.1.0 (2026-12-23)

- **Disable blocking** opens every site and app for an hour, also at night, and no breaks come in that time. It needs the PIN if there is one, and can be used again once the hour is over.
- Mast answers the PIN, saved settings and other requests at once instead of after a second or more.
- The menu bar icon no longer disappears at night on a Mac with a camera notch: its text was too wide to fit. It now says "night", "free", "off" or "call", and the panel tells until when.

## 1.0.0 (2026-12-22)

The first release: breaks, blocked sites and apps, and a night time in one app, held in place by a system service.

### Breaks

- Work and break lengths of your own, 50 and 10 minutes to begin with, on the days you choose. Every break has a small exercise.
- Two postponements of 5 minutes, no close button. The break covers every display.
- Waits for calls, however long, and shows that it sees one, in the menu bar too. Counts time away from the Mac as a break. Pauses video and music.

### Blocked sites and apps

- Groups of sites and apps with an icon, days and open hours, and a daily free time.
- Sites are closed for the whole Mac through `/etc/hosts`, with their usual subdomains; for groups closed at all hours, a policy in Chrome, Edge, Brave, Vivaldi, Chromium and Arc covers all of them.
- About 80,000 adult sites behind one switch.
- DNS over HTTPS in these browsers and Firefox, and iCloud Private Relay, are turned off, because they would go around the blocks.
- Apps sleep instead of being closed: hidden, stopped, and woken with everything in them.

### Night

- Listed apps sleep during the hours you choose. A hint 5 minutes before, a ticket in the corner for the last minute, 5 more minutes twice. Off by default.

### PIN and setup

- A PIN locks the settings. A forgotten one resets after 24 hours, or with an administrator password on a Mac set up for someone else.
- Nothing is limited until a three-step setup is finished.
- After weeks of use, a small ticket may ask for a star or a donation, every three months at most. One click turns it off for good.
- Overview of the next 24 hours and of the breaks this week, and a panel in the menu bar.

### Known limits

- An administrator can undo everything. A VPN or an unlisted browser may get around the blocks.
- Homebrew builds Mast on your Mac; there is no notarized download.
- English only.
- The browser policy has been tried in Chrome and Firefox. Not tried yet: Edge, Brave, Vivaldi, Arc and Chromium, Safari on an account with iCloud+, and shutting the Mac down while an app sleeps.
