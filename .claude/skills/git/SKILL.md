---
name: git
description: Git rules of Mast - when to commit, how to write the message, when to branch, push or open a pull request. Use before any commit, push, branch, tag or pull request in this repository.
---

## Commit: yes, when a piece of work is finished

- One commit is one change that makes sense alone. Fixes, looks and documents of the same change go together; unrelated ones do not.
- First the `check` skill, as far as the change calls for it. Do not commit something that fails; if a check could not run, say so in the message.
- Look at `git status` and `git diff --staged` before committing. Leave out files the user changed for something else.
- A change that a user of Mast would notice gets a line in `CHANGELOG.md`.
- Message: Conventional Commits, exactly as in the Commits section of `CONTRIBUTING.md`; read it before the first commit of a session. The `commit-msg` hook checks the form. Whether the type is right and the body says why is up to you.
- Work that grew into several changes is staged and committed in parts, each of which builds.
- Never bypass the hook with `--no-verify`.

## Push, tag, pull request: only when the user asks for it in this conversation

An earlier yes does not cover the next push. Before the first push to a public repository also search the whole history for personal data: `git log -p | grep -nF -e "$HOME" -e "$(git config --global user.email)"`.

- `develop` is where work comes together. `main` is always the last release, and what people see first on GitHub: nothing goes there between releases.
- Work on a short branch from `develop` (`fix-hidden-break`), open a pull request into `develop` (`gh pr create --base develop`), merge when CI is green.
- A release moves `main` forward to `develop` without a pull request, see the `release` skill. A pull request from `develop` would be squashed, so the two would drift apart, and GitHub would delete `develop` after the merge.
- An urgent fix of a release that cannot wait for what is on `develop`: branch from `main`, pull request into `main`, release it from there, then merge `main` into `develop` and push.
- After a merge delete the branch at once, without asking. GitHub deletes its own copy; the local one goes with `git branch -D`, but only if the pull request is merged and its last commit (`headRefOid`) is the tip of the local branch. If not, keep it and say so.
- The pull request title follows the same rules, because it becomes the commit when squashed.
- A release is a tag `vX.Y.Z` on `main`, equal to the version in `Resources/Info.plist`. The next version follows from the types since the last tag: `!` major, `feat` minor, otherwise patch.

## Never without a separate, explicit request

Force push, rewriting pushed commits, `reset --hard` or `clean` over uncommitted work, deleting tags or branches that are not merged, and ever deleting `main` or `develop`.
