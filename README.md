# Auntie Sounds

An unofficial Apple TV player for live BBC radio. **Not produced or endorsed by the BBC.**

- 61 BBC stations: the national networks, the nations' stations and BBC local radio.
- Each station shows what's on air, and music stations show the track playing now.
- Left and Right on the remote change station; Play/Pause pauses and rejoins live.
- Keeps playing in the background, and shows in the Apple TV's Now Playing.

Streams are UK-only (World Service excepted), as with BBC Sounds.

## Building

Requires Xcode 16 or later and tvOS 17.

1. Open `AuntieSounds.xcodeproj`. If you change `project.yml`, regenerate it with `xcodegen generate`.
2. In the AuntieSounds target's **Signing & Capabilities**, choose your team and replace the template bundle
   identifier `org.auntiesounds.AuntieSounds` with your own.
3. Choose your Apple TV as the destination and run.

## How it works

- **Streams:** the BBC's live HLS radio streams. [lsn.lv](https://radiofeeds.co.uk) (from radiofeeds.co.uk) keeps
  track of which BBC server pool each station is in; the app accepts only BBC Akamai streams from it, upgrades them
  to HTTPS, and keeps the last good address in case lsn.lv is unreachable.
- **What's on:** the BBC's public schedule service (`rms.api.bbc.co.uk`), refreshed every 30 seconds while listening.
- **Logos and programme images:** loaded from the BBC's own image servers at runtime; none are included here.

## Licence

GPL-3.0-or-later. See [LICENSE.txt](LICENSE.txt) and [NOTICE.md](NOTICE.md).
