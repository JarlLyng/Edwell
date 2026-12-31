# Pictures of the app

How the pictures on the site and in the App Store are made, so the next set can be made the same way. For a quick look at a change, the snapshot hook is enough (`EDDIE_SNAPSHOT`, in [`development.md`](development.md) › Build and test).

```bash
scripts/capture/capture.sh [out dir]        # default build/capture
```

It builds a scratch copy of the app from this checkout, draws the media, and shoots the real window: a loop of a short edit (`hero-frames.mov`), stills (`window-*.png`) and one frame of the project in each format (`format-*.png`). It needs Xcode and macOS 15 or later. The first run takes a few minutes; the window is on the screen for about one of them, without taking the focus. The pictures end up in `build/capture/`, which git ignores. The scratch build and the media stay in `~/Library/Caches/edwell-capture`, so the next run is quicker; they take a few gigabytes and can be deleted at any time.

`EDDIE_W` and `EDDIE_H` set the window's size in points (1100 by 740 if left out; the App Store's 2880 by 1800 is `EDDIE_W=1440 EDDIE_H=900` on a 2x screen). `EDDIE_APPEARANCE=light` shoots in light mode. `EDDIE_SKIP_HERO=1` leaves the loop out. `CAPTURE_LANGUAGE=da` shoots in Danish.

| File in `scripts/capture/` | What it does |
|---|---|
| `capture.sh` | Copies the sources, puts the hook in, builds, signs and runs |
| `CaptureHook.swift` | Drives the editor through its own functions and takes the pictures. To show something else, change `hero` or `stills` here. It isn't part of the app |
| `media.swift` | Draws the clips, the still and the music of the "Slow Mornings" project. No people, no third-party footage and nobody's own media, so every picture may be published |
| `encode.swift` | Turns the loop into an MP4 for the site, and pulls single frames out of it |

The loop on the site was made with the last half second dissolving into the first frame:

```bash
swiftc -O scripts/capture/encode.swift -o build/capture/encode
build/capture/encode encode build/capture/hero-frames.mov hero-loop-2200.mp4 2200 2500000 0 10.53 0.5
build/capture/encode encode build/capture/hero-frames.mov hero-loop-1100.mp4 1100 1000000 0 10.53 0.5
build/capture/encode frames build/capture/hero-frames.mov poster 0 6.9
```

## Why it works this way

- **A scratch build without the sandbox, with its own bundle id.** The sandboxed app can read only what the user picked in a panel, and the shell can't put files in its container. The own bundle id (`com.iamjarl.edwell.capture`) keeps the settings of the Edwell you use out of it. The entitlement is changed with PlistBuddy, because `plutil` reads the dots in the key as a path.
- **The window is drawn as the front one, without being it.** Taking the focus would send whatever is being typed on the Mac into the editor. The hook makes `isKeyWindow`, `isMainWindow` and `isActive` answer yes, and then posts the notifications AppKit sends when a window becomes key. Without the second half the traffic lights often stay grey.
- **Started with `open -g -n -W --env`.** `-g` leaves the focus alone, `-n` starts a copy of its own, and `-W` waits until it's done.
- **Video is shot frame by frame.** macOS puts a purple "being recorded" pill where the traffic lights are during a live `SCStream` recording. Instead the hook changes one thing, waits for `previewReady()`, seeks with no tolerance and takes a window screenshot, once per frame.
- **Both `-AppleLanguages '(en)'` and `-AppleLocale en_US`.** With only the language, a Mac with a Danish region shows "1,9 sec" and "1.920×1.080" in an English window.
- **It works in `~/Library/Caches/edwell-capture`, not in the checkout.** If the checkout is in Downloads, Documents or on the Desktop, macOS asks whether the scratch app may read there. It asks again for every new build, and until somebody answers, the app stands still without a word.
- **`-firstRunHintDismissed YES`** hides the tip above the timeline without writing a setting.
- **No picture of the export panel or the purchase sheet.** Export opens macOS's own save panel, which stops the hook. A build signed on this Mac is unlocked; the sheets are drawn by `testDrawSheets` ([`development.md`](development.md) › Gotchas, *Trial and purchase*).

## Older pictures

Three sets are kept as tags, because pull requests link to them: `archive/edwell-screenshots` (the raw App Store shots of 1.0, with a note on what each one shows), `archive/28-buy-button-pictures` and `archive/waveform-fix-pictures`. `review/site/README.md` describes the pictures in `website/assets/edwell/`.
