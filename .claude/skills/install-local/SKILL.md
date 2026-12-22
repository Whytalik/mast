---
name: install-local
description: Installs the current build of Mast on this Mac and checks that settings survived.
disable-model-invocation: true
---

1. If the code changed since the last check, do the `check` skill first. Stop if something fails.
2. Tell the user that the system password dialog is about to appear. They type the password; never ask for it.
3. Run `.claude/skills/install-local/install.sh` with a timeout of 10 minutes.
4. Every line of its report must start with `ok`. Otherwise say what failed, and look at `~/Library/Logs/Mast.log`.
5. Open the window with `open /Applications/Mast.app` and say in a few lines what is new.
