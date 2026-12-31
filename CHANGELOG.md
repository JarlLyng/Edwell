# Changelog

All notable changes to Edwell are written down here.

## [Unreleased]

## [1.4] - in TestFlight

### Changed
- The app has the design system's icon (#50): the same playhead over a timeline, redrawn, with dark, clear and tinted versions that follow the Mac's icon style.

### Fixed
- "Fit" at the end of the bar above the timeline stays on one line in a narrower window (#67).

## [1.3] - 2026-11-29

### Changed
- Clips on the timeline are coloured by kind with the design system's categorical colours (#59): video blue, photos amber, audio teal, titles rose, in light and dark mode. A selected clip keeps its colour and shows the selection with its border, and the frames of a video or photo sit under the name, so the band behind it keeps the clip's colour. The media bin uses the same colour per kind.

## [1.2] - 2026-11-24

### Added
- Anonymous crash reports (#51). When Edwell crashes or hangs it sends a report to Sentry, stored in the EU, with the versions of Edwell and macOS, the Mac's model and where in the code it happened, plus whether each session ended in a crash and macOS's own hang and performance reports. Every Mac reports as the same anonymous user, with no installation or device ID, and file paths and names are taken out before a report leaves the Mac. Help › Send Anonymous Crash Reports turns them off. The privacy policy, the privacy manifest and the App Store label say the same: Data Not Linked to You, Diagnostics (Crash Data, Performance Data, Other Diagnostic Data).

## [1.1] - 2026-11-17

A quicker, quieter editor (#34).

### Added
- The first video or photo in a new project sets the format (16:9, 9:16, 1:1 or 4:5) to its own shape, until you pick one yourself, so a widescreen clip no longer lands cropped in a vertical frame.
- Import puts files straight on the timeline, and an empty timeline says where the first files go, with an Import button.
- Titles: four styles to start from (Big Center, Big Left, Lower Third, Caption), nine places in the frame one click each, and a short font list with every other font under All Fonts.
- A new title (G) goes where no other title shows at that moment, with its text selected, so you just type.
- Help › Keyboard Shortcuts (⌘/) is a window of its own.
- The preview shows where the playhead is and how long the video is.

### Changed
- Above the timeline there are only Split, Title, Transition and Delete, and zoom. The media bin is hidden at first and remembers how you left it.
- The timeline shows the first track of each kind and any track with a clip on it. Drag a clip past the last track to make a new one. A track's switches show when the pointer is on its name.
- Rarer settings for the project and for titles sit under More Settings.
- ⌘E opens the save panel straight away, with the file type and the in/out range below the name. The finished video has Show in Finder and Share….
- Plainer words in the inspector and the menus.
- In Danish, Split is "Opdel", so it no longer reads like Share ("Del…").
- The Ambient Session panel opens where the last recording was chosen, instead of at a folder written into the code.

### Fixed
- Escape or a click elsewhere ends typing in a title, so Space plays again instead of adding a space.

## [1.0] - 2026-11-11

The first release on the Mac App Store: a magnetic timeline with more tracks on demand, split and ripple trims, transitions, speed, size and position, static titles with Outfit built in, volume and fades, every format from vertical to widescreen, and MP4 export in H.264 or HEVC at 1080p. Free to try for 14 days, then one purchase to keep exporting.
