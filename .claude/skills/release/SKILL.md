---
name: release
description: Releases a version of Mast - checks, version, changelog, tag, Homebrew formula, release notes.
disable-model-invocation: true
---

Steps 4 to 6 publish. Before each of them say what will be pushed and where, and wait for a yes. One yes covers one step.

1. **Clean start.** On `develop`, `git status` empty, level with `origin/develop`, `origin/main` contained in it (`git merge-base --is-ancestor origin/main develop`), CI green. Run the whole `check` skill, except what has already passed for the same code. Search the history for personal data as the `git` skill says.
2. **Version.** From the commits since the last tag: `!` major, `feat` minor, otherwise patch. Set `CFBundleShortVersionString` and raise `CFBundleVersion` in `Resources/Info.plist`.
3. **Changelog.** Turn the unreleased section of `CHANGELOG.md` into `## X.Y.Z (YYYY-MM-DD)`, written for the people who use Mast. Run `./scripts/readme-pictures.sh` if the interface changed. Commit as `chore: release X.Y.Z`.
4. **Push and tag.** Push `develop` and wait for CI. Then move `main` to the same commit, `git push origin develop:main`, never with force, and `git tag vX.Y.Z` and push the tag.
5. **Formula.** The checksum is that of the archive GitHub serves, not of a local one:
   `curl -sfL https://github.com/Whytalik/mast/archive/refs/tags/vX.Y.Z.tar.gz | shasum -a 256`
   Put `url` and `sha256` into `packaging/mast.rb`, copy it to `Formula/mast.rb` in `Whytalik/homebrew-tap`, commit both and push; in this repository on `develop`, so that `main` stays at the release.
6. **Release notes.** `gh release create vX.Y.Z --title "Mast X.Y.Z" --notes-file <file>`, the file holding the section of the changelog.
7. **An urgent fix** starts from `main` instead, see the `git` skill: the same steps on its branch, then `main` is merged into `develop`.
8. **Windows** has versions of its own: `windows/Directory.Build.props`, `windows/CHANGELOG.md`, tag `windows-vX.Y.Z` on `develop`. Take the installer from the green run of that commit, `gh run download <run> -n installer`, and publish it with `gh release create windows-vX.Y.Z --prerelease --latest=false`: "Latest" stays with the Mac version. Then put the new version into the download links of `README.md`, also on `main`: they name the file.
9. **Try it.** `brew update`, `brew install whytalik/tap/mast` (or `upgrade`), then `mast-setup install`, by someone who can use Homebrew on their Mac. If it fails, fix it with a new patch version; never move a published tag.
