# Mast probe for Windows

There is no Mast for Windows yet. This small program checks whether the hard parts can work: putting apps to sleep, blocking sites, and noticing calls. Thank you for trying it. It takes about 20 minutes.

## Before you start

- You need Windows 10 or 11 on an ordinary (x64) computer.
- Use your own computer, not one managed by an employer or a school.
- **Save your work.** Apps are put to sleep during the first check. They should wake as they were, and finding out whether they do is the point.

## Run it

1. Unpack the zip into a folder and open `mast-probe.exe`.
2. Windows may say "Windows protected your PC", because the program is not signed. If you got the file directly from the author of Mast, choose **More info**, then **Run anyway**.
3. Go through the checks 1 to 5. Do number 1 three times: with a browser, with a chat app, and with Word or Notepad. Numbers 2 to 4 need administrator rights and open a second window.
4. Read `mast-probe-report.txt`, which appears next to the program, and send it back.

If the antivirus objects, do not switch it off. Tell us what it said: that is a result too.

## What it changes

| Check | What | For how long |
|---|---|---|
| 1. Sleep | hides and stops one app you choose | about 30 seconds, never more than a minute |
| 2. One site | `example.com` in the hosts file of Windows | about a minute |
| 3. Long list | 80,000 made-up names and `example.com` in the hosts file | about a minute |
| 4. Browser rules | Chrome and Edge block `example.org` and use the DNS of Windows | until you have answered |
| 5. Call | nothing, it only looks | |

Every check puts back what it changed, also when you press Ctrl+C or close the window. After a power cut, start the program again, or run this in a terminal opened as administrator:

```
mast-probe undo
```

To remove it, finish the program, then delete its folder and `%LOCALAPPDATA%\MastProbe`.

## What is in the report

Version of Windows, name of the antivirus, names of the apps you chose, names of programs that used the microphone, camera or speakers during check 5, measurements, and your answers. No window titles, file names, user name or paths. The program sends nothing anywhere; it only looks up addresses under `example.com` and `example.net`.
