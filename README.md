# Auntie Sounds

**BBC radio, made for the big screen.** Auntie Sounds is an unofficial Apple TV app for live BBC radio, shows and
podcasts: every national, nations and local station, six hours of rewind on live radio, and the whole BBC Sounds
catalogue to browse, all driven from the Siri Remote.

> Auntie Sounds is an independent project. It is **not produced, endorsed or supported by the BBC**. Streams and
> programme details come from the BBC's own public services, and are UK-only (World Service excepted), as with
> BBC Sounds.

## What it does

**Live radio**
- 61 BBC stations: Radio 1 to 6 Music, Radio 1 Dance and Anthems, Radio 3 Unwind, Asian Network, World Service,
  the nations' stations and BBC local radio (sorted by name). Each tile shows what's on air now.
- **Rewind up to six hours.** Pause and resume where you left off, go back 15 seconds or forward 30, jump to the
  start of the programme (press again for the one before) and back to live. The title, description and artwork
  follow what you're actually hearing, and music stations show the track playing now.
- **A draggable timeline:** select it, swipe on the remote's touch surface (or click left and right) to choose a
  moment, then press to jump there, or Menu to cancel.
- Step between neighbouring stations without leaving the player, and dip into a row of the station's own shows.

**Shows and podcasts**
- **Shows:** popular radio programmes overall, by station and by category.
- **Podcasts:** popular podcasts, BBC Sounds originals, BBC News and World Service podcasts, and podcasts by station
  and by category. Radio shows that are also released as podcasts appear in both.
- **Show pages** with every episode, "Play latest", and more from the same station. Episodes remember where you
  stopped.
- **Browse** BBC Sounds' music and speech categories as photo tiles, each with its popular shows and latest
  episodes.
- **Search** for any show or podcast.

**On Apple TV**
- Keeps playing in the background, and shows in the Apple TV's Now Playing.
- Back always steps back one page and lands where you were; from the tabs it leaves the app.

## Using the remote

| | |
|---|---|
| **Play/Pause** | Pause or resume, from anywhere in the player |
| **Swipe or click** | Move between tiles, buttons and the timeline |
| **Select** | Open a station, show or episode; on the timeline, jump to the chosen moment |
| **Menu / Back** | Close the open page, then go up to the tabs; on the timeline, cancel a scrub |
| **Up from the content** | Reach the tabs (Radio, Shows, Podcasts, Browse, Search) |

## Requirements

- A Mac with **Xcode 16 or later**, including tvOS platform support (Xcode › Settings › Components).
- An **Apple TV HD or 4K on tvOS 17 or later**, on the same network as the Mac.
- An **Apple account** added to Xcode. A free account works; its builds need renewing every 7 days (see
  [Keeping it signed](#keeping-it-signed)). A paid developer account signs for a year.

There is no ready-made download: you build Auntie Sounds and sign it with your own Apple account.

## Building

Get the code with **Code › Download ZIP** on GitHub, or:

```bash
git clone https://github.com/LewisB79/auntiesounds.git
```

Open `AuntieSounds.xcodeproj`. To try it straight away, choose the **AuntieSounds** scheme and an **Apple TV
simulator**, then press **⌘R**. (On a Mac with a keyboard, the arrow keys, Return and Escape act as the remote.)

To check it compiles from the command line:

```bash
xcodebuild -project AuntieSounds.xcodeproj -scheme AuntieSounds -destination 'generic/platform=tvOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

The Xcode project is generated from `project.yml`. If you change targets or settings there, regenerate it with
[XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`):

```bash
xcodegen generate
```

## Installing on your Apple TV

1. **Add your Apple account** in Xcode › Settings › Accounts.
2. **Set up signing.** Select the blue project icon, then the **AuntieSounds** target › **Signing & Capabilities**.
   Leave *Automatically manage signing* on and choose your **Team**. Then, in **Build Settings**, change
   `AUNTIE_APP_BUNDLE_IDENTIFIER` from `org.auntiesounds.AuntieSounds` to an identifier of your own, such as
   `com.yourname.auntiesounds`. Keep it the same from then on: a new identifier installs as a separate app.
3. **Pair the Apple TV.** On the Apple TV open **Settings › Remotes and Devices › Remote App and Devices**. In
   Xcode open **Window › Devices and Simulators** (or **Device Hub** in newer Xcode), pick the Apple TV and enter
   the code it shows.
4. **Run.** Choose your Apple TV as the destination and press **⌘R**. It installs as **Auntie Sounds** on the
   Home Screen.

Changing the identifier and team in Xcode edits `project.pbxproj`. If you plan to contribute changes back, don't
commit those two settings; the renewal script below passes them on the command line instead.

## Keeping it signed

With a free Apple account, apps you install yourself stop opening after **7 days**. Run the app from Xcode again
before then, or use the scripts in `tools/renew` to rebuild and reinstall on all your Apple TVs in one go. Your
saved places in episodes survive a reinstall.

### One-time setup

```bash
cd tools/renew
cp renew.conf.example renew.conf
cp devices.txt.example devices.txt
```

- In `renew.conf`, set `AUNTIE_BUNDLE_ID` to your identifier and `APPLE_TEAM_ID` to your team ID (the
  10-character code under the target's Signing & Capabilities, or on your Apple Developer account page).
- In `devices.txt`, list your Apple TVs, one per line: the identifier, then a name. Get the identifiers with:

```bash
xcrun devicectl list devices
```

Each Apple TV must have been paired with Xcode once (step 3 above). A free account can sign for up to 3 devices.

### Renewing

```bash
tools/renew/renew.sh
```

This builds once, signed with your account, and installs on every Apple TV in `devices.txt` (or only the ones you
name: `tools/renew/renew.sh <device id>`). A sleeping Apple TV is updated without its screen waking; one that
doesn't answer is skipped. It reports when each one's signature now expires.

### Renewing automatically

`renew-if-needed.sh` renews an Apple TV only when it has under 3 days left, and only those that answer. Run it
every 2 hours from a Mac that's usually on:

1. Keep the repository outside `~/Documents`, `~/Desktop` and `~/Downloads`, which macOS blocks background jobs
   from reading. `~/Developer` works well.
2. Install the job, from the repository folder:

```bash
sed "s#/PATH/TO/auntiesounds#$(pwd)#" tools/renew/com.example.auntiesounds-renew.plist.template > ~/Library/LaunchAgents/com.example.auntiesounds-renew.plist
```

```bash
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.example.auntiesounds-renew.plist
```

You'll get a Mac notification after each renewal, or if renewing keeps failing close to expiry. Details are in
`tools/renew/renew.log`. To stop it:

```bash
launchctl bootout gui/$(id -u)/com.example.auntiesounds-renew
```

`renew.conf`, `devices.txt`, the build folder, state and logs are all git-ignored.

## Updating

Get the latest code, then reinstall:

```bash
git pull
```

```bash
tools/renew/renew.sh
```

(Or press ⌘R in Xcode with your Apple TV selected.) Keep the same identifier and team so the update replaces the
installed app.

## Troubleshooting

- **"Unable to log in with account" (error -1001) from Xcode:** a temporary Apple sign-in timeout. Run again.
- **"Stale profile" from `renew.sh`:** Xcode reused an old signing profile, usually because your Apple account
  isn't signed in under Xcode › Settings › Accounts.
- **An Apple TV is "skipped: not reachable":** check it's on and on the same network, and still paired in
  Xcode's device window. The automatic job retries next time.
- **A station says it isn't available:** BBC streams are UK-only (except World Service). If lsn.lv is down, the
  app falls back to the last stream address that worked.
- **The app stopped opening:** its 7-day signature has run out. Renew it as above.

## How it works

- **Live streams:** the BBC's HLS radio streams. [lsn.lv](https://radiofeeds.co.uk) (from radiofeeds.co.uk) tracks
  which BBC server pool each station is in; the app accepts only BBC Akamai streams from it, upgrades them to
  HTTPS, and keeps the last good address in case lsn.lv is unreachable.
- **Rewind:** the same streams without `.norewind` keep a six-hour window, with clock times on every segment.
- **What's on, shows, podcasts, categories and search:** the BBC's public radio metadata service
  (`rms.api.bbc.co.uk`), as used by BBC Sounds.
- **Episodes:** BBC Media Selector's HLS streams.
- **Logos and programme images:** loaded from the BBC's own image servers at runtime; none are included here.

The code is SwiftUI, in `AuntieSounds/`: `Radio.swift` (stations, streams, schedules), `Catalogue.swift`
(shows, episodes, categories, search), `AudioPlayer.swift` (playback, rewind, resume) and the views.

## Licence

GPL-3.0-or-later. See [LICENSE.txt](LICENSE.txt) and [NOTICE.md](NOTICE.md). Parts of the look and the approach to
BBC playback come from [Beeb](https://github.com/usefulappmaker/Beeb-public), an unofficial BBC iPlayer app for
Apple TV.
