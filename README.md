# Auntie Sounds

An unofficial Apple TV player for live BBC radio. **Not produced or endorsed by the BBC.**

- **Live radio:** 61 BBC stations (national, nations and local), each showing what's on air.
- **Rewind live radio** up to six hours: pause, back 15 s, forward 30 s, jump to the start of the programme (press
  again for the one before) and back to live. The programme details follow what you're hearing.
- **A timeline** for live radio and episodes: select it, swipe on the remote's touch surface (or click left and
  right) to choose a point, then press to jump there or Menu to cancel.
- **Shows:** radio programmes, popular overall, by station and by category; each show's episodes and more from the
  same station; and the station's own shows under its live player. Episodes remember where you stopped.
- **Podcasts:** popular podcasts, BBC Sounds originals, BBC News and World Service podcasts, and podcasts by station
  and by category. Radio shows that are also released as podcasts appear in both.
- **Browse** BBC Sounds' music and speech categories as photo tiles; each opens its popular shows and latest
  episodes.
- **Search** for shows and podcasts.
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
- **Rewind:** the same streams without `.norewind` keep a six-hour window, with clock times on every segment.
- **What's on, shows, episodes and search:** the BBC's public radio metadata service (`rms.api.bbc.co.uk`).
- **Episodes:** BBC Media Selector's HLS streams, as BBC Sounds uses.
- **Logos and programme images:** loaded from the BBC's own image servers at runtime; none are included here.

## Licence

GPL-3.0-or-later. See [LICENSE.txt](LICENSE.txt) and [NOTICE.md](NOTICE.md).
