<p align="center">
  <img src="Labbay/Resources/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="128" height="128" alt="Labbay icon">
</p>

<h1 align="center">Labbay</h1>

<p align="center">
  Dictation for macOS in Uzbek, English and Russian, even in one sentence.<br>
  Hold a key, speak, release: the text is typed where your cursor is. It all runs on your Mac.
</p>

<p align="center">
  <a href="https://github.com/shakhzod-designer/labbay/actions/workflows/ci.yml"><img src="https://github.com/shakhzod-designer/labbay/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-000000?logo=apple" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Apple%20Silicon-arm64-555555" alt="Apple Silicon">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue" alt="GPL-3.0-or-later"></a>
</p>

<p align="center">
  <b>English</b> · <a href="README.uz.md">O'zbekcha</a>
</p>

<p align="center">
  <img src="docs/capsule.png" width="720" alt="The Labbay capsule while listening, while recognizing, and when the text has been typed">
</p>

*Labbay* is what you answer in Uzbek when someone calls you: "yes, I'm listening".

Labbay is built on [Gapir](https://github.com/dilkhushvakhabov/gapir) by dilkhushvakhabov, whose
commits are in this repository's history. It is a separate project: please report its problems
here, not there.

## What it adds to Gapir

- **Tells the language by itself.** Speak Uzbek, English or Russian with the same key.
- **Mixed speech.** English and Russian words said inside an Uzbek sentence are kept. English
  works well, Russian is still weak: [the numbers](#how-it-is-put-together).
- **Old Latin spelling.** Uzbek comes out as `o' g' sh ch`, or as `ö ğ ş ç` if you prefer.
- **Music keeps its quality.** With Bluetooth headphones it records from the Mac's own
  microphone, so the headphones do not drop to call quality.
- **A new interface**, with five colour themes.
- **Builds without Xcode.**

<p align="center">
  <img src="docs/settings.png" width="640" alt="Settings: Dictation">
</p>

## Install

There is no ready-made download yet, so build it yourself. You need a Mac with Apple Silicon,
macOS 14 or later, Apple's Command Line Tools and [Rust](https://rustup.rs).

```sh
xcode-select --install          # if the Command Line Tools are not installed
git clone --recurse-submodules https://github.com/shakhzod-designer/labbay.git
cd labbay
scripts/build-clt.sh
cp -R dist/Labbay.app /Applications/
open /Applications/Labbay.app
```

The first launch walks through the permissions and downloads the Uzbek model. The
English-Russian model and the language detector follow in the background: about 80 MB in all.

## Using it

1. Hold **Right Option**. A capsule appears at the bottom of the screen. The microphone is only
   ever open while the key is down.
2. Speak. The capsule shows the text as it is recognized.
3. Release. The whole recording is recognized once more, and that text is typed into the
   focused app.

Esc while holding cancels. Pressing any other key, or clicking before anything was recognized,
cancels silently, so Option+letter and Option-click keep working as usual. Holds shorter than
0.3 s are ignored; a recording stops by itself after 120 s.

The key, the capsule's place, the languages, the spelling and the colour are in Settings, which
opens from the menu bar icon.

## Permissions and privacy

| Permission | Why | Without it |
| --- | --- | --- |
| Microphone | Recording while the key is held | The capsule says so; nothing is recorded |
| Accessibility | Typing the text, and listening for the hotkey | The hotkey is not seen. If only typing fails, the text is left on the clipboard |
| Input Monitoring | Only if the hotkey is still not seen with Accessibility granted | - |

Onboarding walks through them on first launch, and Settings › Permissions shows their state
live. A permission granted while Labbay runs takes effect at once, without a restart.

What Labbay keeps: your settings, and the downloaded models in
`~/Library/Application Support/Labbay/models/`. Recordings exist only in memory, and so does the
last transcript, until you quit. There is no analytics.

Once a day Labbay asks GitHub for the number of the latest release, and downloads that release
when it is newer. The requests say nothing about you or your Mac. Nothing is installed without
asking, and Settings › App turns all of it off.

A downloaded version is installed only if macOS confirms that it is Labbay, unchanged, signed
with the same Developer ID as the copy that is running. If the installed copy cannot replace
itself (it was built from source, or sits in a folder you may not write to), it only tells you
about the new version and opens its page.

## Building with Xcode

For development. Requirements: Xcode 26 or later,
[XcodeGen](https://github.com/yonaskolb/XcodeGen), and Rust with the Apple Silicon target.

```sh
brew install xcodegen
rustup target add aarch64-apple-darwin
scripts/setup-signing.sh        # optional, see below
xcodegen generate
open Labbay.xcodeproj           # then Run
```

The Xcode project is generated from `project.yml` and is not committed. Its `TinyASR` target
runs `scripts/build-tinyasr.sh`, which builds tinyasr and tinylid into one static library for
Swift.

macOS ties permission grants to the app's code signature. An ad-hoc signed build gets a new
signature every time and loses them: run `scripts/setup-signing.sh` once to sign development
builds with your own Apple Development certificate instead.

### Models

Models are not in this repository. On first run Labbay downloads the selected one and the
Silero VAD from the tinyasr repository, at the revision the submodule is pinned to, checks
their SHA-256 and unpacks them to `~/Library/Application Support/Labbay/models/`.
The language detector comes from the tinylid repository in the same way.
Settings › Languages can download another model or use a `.tzf` / `.tzf.gz` file of your own.

### Checking that it works

```sh
# Unit tests (hotkey state machine, text processing, transcript strip, versions, gzip, tinyasr JSON, catalog)
xcodebuild -project Labbay.xcodeproj -scheme Labbay -derivedDataPath build test

# Every string in the code has an English translation (run after a build)
scripts/check-strings.py

# The tinyasr binding alone, on audio files
xcodebuild -project Labbay.xcodeproj -scheme labbay-cli -derivedDataPath build build
M="$HOME/Library/Application Support/Labbay/models"
build/Build/Products/Debug/labbay-cli --model "$M/uz.tzf" --vad "$M/silero_vad.onnx" --lang uz-Latn recording.wav
```

Debug builds of the app also take these launch arguments (run the binary inside the bundle,
`build/Build/Products/Debug/Labbay.app/Contents/MacOS/Labbay`):

| Argument | What it does |
| --- | --- |
| `--selftest recording.wav` | Runs the file through the real pipeline (model download and load, live recognition, final pass, capsule) with no microphone, hotkey or typing; prints the text, the release-to-text time, memory and idle CPU |
| `--demo-capsule` | Plays every capsule state with a made-up voice and prints where keyboard focus is. Add `--demo-hold listening\|processing\|done\|nospeech\|cancelled\|error`, `--demo-top`, `--demo-appearance light\|dark` |
| `--snapshots folder` | Draws every window to PNG files, light and dark, and quits |
| `--show-settings`, `--settings-tab 0…4`, `--onboarding-step 0…5`, `--no-onboarding` | Open or skip windows at launch |
| `--check-update` | Asks GitHub for the latest release once, prints the answer and quits. `--pretend-version 0.0.1` sets the version it compares against |
| `--self-update` | Lets this development build update itself and checks at launch, to try the updater out: run it on a **copy** of the app, with `--pretend-version`. `--install-update` installs without asking, `--update-from file.dmg` takes the update from a file, `--verify-update Some.app` only says whether that app would be accepted |

Typing into other apps has to be tried by hand: hold the key in TextEdit, Notes, Safari,
Chrome, VS Code, Telegram and Terminal.

### Releasing

```sh
scripts/release.sh --local   # Release build and DMG, signed as in development, not notarized
scripts/release.sh           # Developer ID signing, DMG, notarization, stapling
```

The full release needs a Developer ID Application certificate and a `notarytool` keychain
profile; the top of the script says how to create one. The app is not sandboxed (event taps and
posting keystrokes do not work in the sandbox) and uses the Hardened Runtime with the
audio-input entitlement.

`scripts/build-clt.sh` makes an ad-hoc signed app without Xcode; other Macs warn about it, and it
cannot update itself.

To publish a version: raise `MARKETING_VERSION` in `project.yml`, add it to `CHANGELOG.md`,
run `scripts/release.sh`, then

```sh
gh release create v0.2.0 dist/Labbay-0.2.0.dmg --title "Labbay 0.2.0" --notes "…"
```

The tag must be `v` and the version, and the disk image must keep the name the script gave it
(`Labbay-0.2.0.dmg`): installed copies find the release by the tag and download exactly that
file. They look at the repository named by `LabbayRepository` in `project.yml`; a fork puts its
own there, and its copies then accept only updates signed by the fork's own team.

## How it is put together

```
Labbay/
  App/          LabbayApp, AppDelegate, AppState (state machine), AppSettings, DictationController
  Hotkey/       HotkeyStateMachine (pure logic), HotkeyMonitor (listen-only CGEventTap)
  Audio/        AudioRecorder (→ 16 kHz mono Float32), InputDevice (the Mac's own microphone when
                the input is a Bluetooth headset), LevelMeter
  ASR/          ASREngine (tinyasr wrapper), TranscriptionService (actor), ModelManager,
                ModelCatalog, Gzip, LanguageDetector (tinylid), MixedSpeech
  Output/       TextInjector (keystrokes or paste), TextPostProcessor, TextChunker
  Permissions/  PermissionsManager
  Updates/      UpdateChecker (daily look at GitHub releases), UpdateInstaller, UpdatePackage
                (download, check, replace), CodeSignature, ReleaseVersion
  UI/           CapsulePanel, CapsuleView, WaveformView, TranscriptTicker, MenuBarController,
                SettingsView, OnboardingView, UpdateView, Theme
  Resources/    Localizable.xcstrings, InfoPlist.xcstrings, Assets
Tools/labbay-cli/  command-line check of the binding
Tests/LabbayTests/
Vendor/tinyasr    (submodule), Vendor/tinylid (a copy), Vendor/speech (both in one library),
                  Vendor/tinyasr-build (generated)
scripts/          build-tinyasr.sh, setup-signing.sh, release.sh, build-clt.sh, check-strings.py, make-icon.swift
```

`AppState` moves through `idle → arming → listening → processing → done / noSpeech /
cancelled / error → idle`. Audio and recognition never run on the main thread: tinyasr lives
in an actor on its own serial queue.

Where tinyasr differs from what one might expect:

- Its results are JSON events (`commit`, `partial`, `language`, `eou`), decoded in `ASREngine`.
- The streaming session shows text while you speak; the final text comes from its separate
  file API, which sees the whole recording at once.
- Models ship gzip-compressed, and a Silero VAD file is needed next to the recognizer.
- The `uz` model also lists `en`, which it was not trained for; Labbay hides it.
- The recognizer needs a little silence before the first word, so every recording starts
  with 200 ms of it.

How several languages work:

- **Which language.** tinylid listens to the recording and picks the Uzbek model or the
  English-Russian one.
- **Mixed speech.** The Uzbek model leaves out words of other languages. `MixedSpeech` looks for
  stretches of 0.7 s or more that have sound but no words, and gives them to the other model.
  On 40 test clips spliced from FLEURS recordings (about 80 % Uzbek, 15 % English, 5 % Russian)
  this raised the share of recognized words from 5 % to 75 % for English and from 0 % to 25 % for
  Russian, with Uzbek at 92 % (93 % before). On 40 clips of pure Uzbek it added a wrong word to
  one. These are spliced clips, not people switching languages mid-sentence; short single words
  can still be missed.

## Contributing

Bug reports and pull requests are welcome: see [CONTRIBUTING.md](CONTRIBUTING.md). What changed
between versions is in [CHANGELOG.md](CHANGELOG.md).

## License

Copyright © 2026 dilkhushvakhabov (Gapir).<br>
Copyright © 2026 shakhzod-designer (changes made in Labbay, from December 2026).

Labbay is free software under the **GNU General Public License, version 3 or later**
(GPL-3.0-or-later), like Gapir; see [LICENSE](LICENSE). It comes with no warranty.

Speech recognition is [tinyasr](https://github.com/dkaraush/tinyasr) and language detection is
[tinylid](https://github.com/dkaraush/tinylid), both by dkaraush. The Uzbek model was trained in
collaboration with [kotib.ai](https://kotib.ai/). Voice activity detection is
[Silero VAD](https://github.com/snakers4/silero-vad) (MIT). The models were trained mostly on
[YODAS v3](https://huggingface.co/datasets/espnet/yodas3) (CC BY 3.0).
