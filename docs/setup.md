# Setting up the Mac

This sets up a Mac to work on the Quick Look preview, mostly by having Claude do it. You install the Claude desktop app yourself; Claude can then install and check most of the rest, and tells you when a step needs you.

Written for a Mac mini M4 (Apple silicon). Any Apple silicon Mac on a current macOS works the same way.

## What you'll end up with

| What | Why | Who installs it |
|---|---|---|
| Claude desktop app | Does the work, in its Code tab | You |
| Xcode (free, from the App Store) | Builds and signs the extension, and has the Quick Look tools | You start the download; Claude does the rest |
| Xcode's command line tools | `git`, `swift`, `codesign`, `xcodebuild` | Claude (comes with Xcode) |
| Homebrew | Installs the tools below | Claude, with your password |
| Node.js 22 | Bundles the reading view (`@mdzip/editor`) into the preview | Claude, with Homebrew |
| GitHub CLI (`gh`) | Clones the repositories, watches CI, downloads test builds | Claude installs it; you sign in |
| The repositories | This one, plus Studio and the Windows preview for reference | Claude |

None of this needs a paid Apple Developer account. Xcode needs only an Apple ID, and only to download it from the App Store.

## 1. Install the Claude desktop app (you)

1. Download it from [claude.ai/download](https://claude.ai/download) and drag **Claude** to **Applications**.
2. Open it and sign in with the same account you use on Windows.
3. Open the **Code** tab.

The Code tab runs commands in Terminal for Claude, with your permission. For steps in other apps, such as Finder or System Settings, Claude can also use computer use if you allow it. macOS will then ask you to give Claude **Accessibility** and **Screen Recording** permission in **System Settings → Privacy & Security**. That's optional: Claude can instead tell you what to click.

## 2. Start the download of Xcode (you)

Xcode is large (10 GB or more) and only the App Store has it, so start it early:

1. Open the **App Store**, search for **Xcode** and click **Get**. Sign in with your Apple ID if asked.
2. Leave it downloading. Claude can do the next steps meanwhile.

## 3. Let Claude set up the rest

Make a folder for the code, for example `~/Code`, and open it in the Code tab. Then paste this:

> Set up this Mac to work on mdzip-mac-prev, following https://github.com/mdzip-project/mdzip-mac-prev/blob/main/docs/setup.md, section "What Claude does". Tell me when a step needs me.

### What Claude does

Each step checks first, so it's safe to repeat.

1. **Homebrew:** if `brew` isn't found, install it from [brew.sh](https://brew.sh). The installer asks for the Mac's password in Terminal, which only Kyle types. Afterwards, add it to the shell's `PATH` as the installer says.
2. **Node.js 22 and the GitHub CLI:** `brew install node@22 gh`, then put `node@22` on `PATH` as Homebrew says. Check with `node --version` and `gh --version`.
3. **GitHub sign-in:** `gh auth login --web`. Kyle finishes it in the browser. Then `gh auth setup-git`, so `git` uses the same sign-in.
4. **Git identity:** set `user.name` and `user.email` to the same ones used on Windows (`git config --global`), and ask Kyle for them if they aren't known.
5. **Clone the repositories** into the current folder: `mdzip-project/mdzip-mac-prev`, `mdzip-project/mdzip-studio`, `mdzip-project/mdzip-win-prev` and `mdzip-project/mdzip-core-swift`.
6. **Xcode, once it has downloaded:**
   1. Kyle opens Xcode once, accepts the license and lets it install its components. macOS is the only platform needed.
   2. `sudo xcode-select --switch /Applications/Xcode.app` (Kyle types the password).
   3. Check: `xcodebuild -version`, `swift --version`, `codesign --help`, `pluginkit --help`, `qlmanage -h`.
7. **A check that Swift works:** run `swift test` in `mdzip-core-swift`. Its tests should pass.
8. **MDZip Studio for Mac,** to compare before and after: download `MDZip-Studio-<version>-universal.dmg` from the latest Studio release, drag it to **Applications** and open it. macOS blocks the first launch, since Studio isn't notarized. Kyle allows it in **System Settings → Privacy & Security → Open Anyway**.
9. **Report:** list what's installed with versions, and anything that failed or still needs Kyle.

## 4. Start the work

In the Code tab, open the `mdzip-mac-prev` folder and paste:

> Read docs/brief.md and start milestone 1.

## Things only you can do

Claude asks for these when it gets to them:

- Sign in: the App Store, the Claude app, GitHub in the browser.
- Type the Mac's password for `sudo` and the Homebrew installer.
- Allow an app in **System Settings → Privacy & Security** (**Open Anyway**), and grant Claude permissions there.
- Switch a Quick Look extension on in **System Settings → General → Login Items & Extensions → Quick Look**, if macOS leaves it off.
- Say yes to pushing, opening pull requests and releasing, as on Windows.
