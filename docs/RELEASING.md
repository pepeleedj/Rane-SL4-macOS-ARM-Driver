# Releasing

How a maintainer cuts a release of the SL 4 driver: the version, the installers, the tag and the GitHub
release. Contributors don't need this: their pull requests leave the version and the committed installers
alone (AGENTS.md).

A release goes through a pull request like any other change. The PR carries the version bump and the
rebuilt installers, and is tested before it is merged; the tag and the GitHub release are made from the
merge commit afterwards.

## 1. Choose the version

`MAJOR.MINOR.PATCH`: the patch number for fixes only, the minor number when something is added (a tool,
an option, a status field), the major number for a change users must act on.

## 2. Bump it, and close the CHANGELOG section

`VERSION` is the one source of the version. The Makefile passes it to the driver, `SL4Api` and `sl4panel`
(`-DSL4_VERSION`), and `Installer/build-pkg.sh` and `tools/controlpanel/build-app.sh` read it; all of
them stop if it is missing. Two files still carry a copy, and must match:

| File | Why |
|---|---|
| `plugin/Device-Info.plist` | `CFBundleShortVersionString`, `CFBundleVersion`: `make install` (`tools/install-sl4.sh`) installs this file as it is. The package stamps the version itself. |
| `tools/controlpanel/Info.plist` | The same two keys. `build-app.sh` stamps them from `VERSION`, so this copy is only kept in step. |

```
echo X.Y.Z > VERSION
sed -i '' 's/OLD/X.Y.Z/g' plugin/Device-Info.plist tools/controlpanel/Info.plist
git grep -n 'OLD' -- ':!CHANGELOG.md' ':!docs'     # nothing should be left
```

In `CHANGELOG.md`, turn `## [Unreleased]` into `## [X.Y.Z] — YYYY-MM-DD`, and put a new, empty
`## [Unreleased]` above it. Commit this on its own ("Version X.Y.Z").

## 3. Build and check the installers

```
make package        # build/RaneSL4-macOS-Universal.pkg and build/Rane-SL4-Installer-Mac-M1-M2-M3-M4.zip
```

`build-pkg.sh` builds everything from source (the release driver, no debug code), fills the version into
the installer's pages, and draws the installer's background. `make package` then runs
`tools/check-package.sh`, which checks the package and the zip (checks 1-9, 11 and 12, in the list the SL
2, SL 3, SL 4 and Sixty-series drivers share: the payload against `Installer/package/payload.txt`, the
versions, every binary's architectures, macOS and signature, the stub kext's version, the scripts, the
tools and the zip, the installer's languages, `docs/LOCALISATION.md` section 6, hwtest's prompts and the
one-line CHANGELOG) and prints PASS or FAIL for each. If the payload changes on purpose, update
`payload.txt` in the same commit. Before committing the result, check it:

```
pkgutil --expand-full build/RaneSL4-macOS-Universal.pkg /tmp/pkgcheck
P=/tmp/pkgcheck/RaneSL4-Core.pkg/Payload
find "$P" -type f                                   # the driver, SL4Api, the kext Info.plist, the app and the tools
defaults read "$P/Library/Audio/Plug-Ins/HAL/SL4Device.driver/Contents/Info.plist" CFBundleShortVersionString
defaults read "$P/Applications/SL 4 Control Panel.app/Contents/Info.plist" CFBundleShortVersionString
"$P/usr/local/bin/sl4panel" --version
# Every binary: both architectures, and the macOS it needs (12.0; the app 13.0). A build host's SDK
# default would show here as a newer minos.
find "$P" -type f -exec sh -c 'file -b "$1" | grep -q Mach-O || exit 0; printf "%s: %s, minos %s\n" "${1#$2}" \
    "$(lipo -archs "$1")" "$(vtool -show-build "$1" | awk "/minos/{print \$2}" | sort -u | tr "\n" " ")"' _ {} "$P" \;
strings "$P/Library/Audio/Plug-Ins/HAL/SL4Device.driver/Contents/MacOS/SL4Device" | grep -c 'DBG '   # 0: a release build
grep -h 'class="sub"' /tmp/pkgcheck/Resources/*/Welcome.html                            # X.Y.Z in English and Spanish
unzip -l build/Rane-SL4-Installer-Mac-M1-M2-M3-M4.zip   # the Installer folder and tools/firmware only
```

The zip takes `tools/firmware` from the files git tracks, so no extracted firmware (Rane's) can get into
it. Then copy the results over the committed installers and commit them on their own:

```
cp build/RaneSL4-macOS-Universal.pkg Installer/
cp build/Rane-SL4-Installer-Mac-M1-M2-M3-M4.zip .
```

## 4. Test, and raise the pull request

Test the release on hardware as for any change (AGENTS.md, Testing): at least `make hwtest
ARGS="--loopback"` with the release's driver. The PR description says what was tested and what was not.
Merge it when it is ready.

## 5. Tag the merge commit and publish the release

After the merge, check the merge commit holds what was tested, then tag it. Tags are annotated and
signed, like the commits.

```
git fetch upstream
C=$(gh pr view N -R pepeleedj/Rane-SL4-macOS-ARM-Driver --json mergeCommit -q .mergeCommit.oid)
git diff --stat $C origin/<release branch>          # nothing: the merge holds the tested tree
git tag -s vX.Y.Z $C -m "Release X.Y.Z ..."          # a few lines on what the release brings
git tag -v vX.Y.Z
git push upstream vX.Y.Z
git push origin vX.Y.Z
```

The release's files come from the merge commit, so they are exactly what is committed. Its notes are an
install line, the version's CHANGELOG section and the files' SHA-256:

```
D=$(mktemp -d)
git show $C:Installer/RaneSL4-macOS-Universal.pkg > $D/RaneSL4-macOS-Universal.pkg
git show $C:Rane-SL4-Installer-Mac-M1-M2-M3-M4.zip > $D/Rane-SL4-Installer-Mac-M1-M2-M3-M4.zip
{ echo '**Install:** download `Rane-SL4-Installer-Mac-M1-M2-M3-M4.zip`, unzip it and run `Installer/Instalar-Rane-SL4.command`, or open `RaneSL4-macOS-Universal.pkg` directly. Universal (Apple Silicon and Intel).'
  echo
  git show $C:CHANGELOG.md | awk '/^## \[X\.Y\.Z\]/{f=1;next} /^## \[/{if(f)exit} f'
  echo; echo '**SHA-256**'; echo '```'
  (cd $D && shasum -a 256 RaneSL4-macOS-Universal.pkg Rane-SL4-Installer-Mac-M1-M2-M3-M4.zip)
  echo '```'; } > $D/notes.md
gh release create vX.Y.Z -R pepeleedj/Rane-SL4-macOS-ARM-Driver --verify-tag \
    --title "Rane SL 4 driver X.Y.Z" --notes-file $D/notes.md \
    $D/RaneSL4-macOS-Universal.pkg $D/Rane-SL4-Installer-Mac-M1-M2-M3-M4.zip
```

The README's download links point at the committed installers on `main` (`raw/main/<file>`), so they serve
the new release as soon as its PR is merged; the file names must stay the same.

## 6. Install it

Install the released package on a Mac with a box (`open Installer/RaneSL4-macOS-Universal.pkg`) and check
that it took: `pkgutil --pkg-info com.pepelee.ranesl4.driver` shows the version, the installed binaries are
the package's, and the log shows `SL4Device X.Y.Z (release) AudioServerPlugIn Initialized` with the box
connected.
