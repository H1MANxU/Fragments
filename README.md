# Fragments 3.0.4 for Mac

A native desktop and a separate Studio window. Requires macOS 14 or newer and Apple Command Line Tools with Swift 5.9 or later and the macOS 14 SDK or later. No package downloads or administrator privileges are required for the app itself.

## Existing installation

Keep your original project folder. Run the supplied in-place patch once, then use the F menu for later copied updates. Run `bash TestMac.command` in the project folder for diagnostics.

## Layout memory

- In the lower left of Studio choose **My layouts → Save layout as…**. Named copies keep the tiles, selected images, gallery order, slide position, timing, linked media paths, style and margin for that scene. They remain available after relaunch under **My layouts → Saved layouts**.
- The current scene and active tiles resume on launch. Daily rules wait until the next scheduled boundary. Reminders and timers remain shared and keep their current state when layouts change.
- **Load preset positions** preserves custom pictures on matching tiles. **Load imported board** opens the legacy layout if one exists. **Restore previous layout** undoes the last change. The 20 most recent checkpoints per scene are stored locally under **Recent layouts**. Restoring a named or recent layout also preserves the one it replaces.
- If an older app already lost your arrangement, choose a Photo or Gallery tile and click **Saved pictures…** to reuse any images still present in the local Images folder. Existing files cannot reconstruct unrecorded tile positions.
- Restoring an image selection in Studio does not change the Mac's system wallpaper until you apply it. Media linked in place still needs the original file.
- YouTube Music opens the player or library in your browser. Use the arrow beside Local music. The local player remains available.
- Reminders accept entries like `Gym in 20m` or `Call tomorrow at 6pm`. No conversational service or character is running.

## Start here

- **Show desktop** closes Studio. The F menu brings it back. Normal apps can cover the tiles. **Hide Tiles** reveals Finder items underneath. The primary display is supported, with an adjustable right margin for files. The preview shows Fragments content only.
- **Tile** adjusts size by dragging, plus corners, opacity, and media settings. Right-click a desktop tile to personalize it. Double-click also works outside text-entry tiles. Hover on a photo for controls or drop images on the desktop tile. Fit preserves the whole photo. Fill crops the edges. GIFs fit within the frame. Gallery supports up to 50 photos and an optional slideshow.
- **Style** sets the accent, clock and margin. Only **Apply static wallpaper** changes the Mac wallpaper. **Restore previous wallpaper** uses the earlier file if macOS supplied one. Dynamic or per-Space settings may need to be restored in System Settings. Optional muted video runs in a click-through window under desktop icons. Stop it in Style or quit. Some wallpaper providers or Spaces can obscure this window.
- **Focus and reminders** work across layouts. The timer uses a deadline so it can catch up after sleep. Notifications require permission. Click the circle next to a reminder to complete it. Running timers and reminders are shared across all layouts.
- **Music** plays only local files you choose. Click the title to replace the playlist. Video tiles loop silently. Use **Shortcuts** for local apps, folders or files. Linked files must stay in place. The System tile shows sampled CPU, estimated active, wired and compressed memory, and battery level when available.

## Data and access

Settings, notes, tasks and layouts use ~/Library/Application Support/Fragments/desktop-v3.sqlite. Imported pictures and GIFs are copied into Images. The app references video, audio and shortcuts in place. The F menu can open this folder. Avoid deleting wallpaper files while the system uses them.


Weather is optional. Connect a city in Style to send its name to [Open-Meteo](https://open-meteo.com/) geocoding and coordinates to the forecast API. It refreshes every 30 minutes, retrying after five minutes on failure. Disconnect to stop requests. Calendar is optional and uses EventKit locally for the next timed event. Fragments requests calendar access only when enabled and never writes events. No chatbot service or API key is used.

## Implementation and checks

- Desktop.swift and Wallpaper.swift own window placement, menus and wallpaper. Studio.swift and Preferences.swift provide the editor. Board.swift and Layout.swift define state and presets. The C target DeskCore handles geometry, time calculations and system sampling.
- Run `bash TestCore.command` for portable geometry and time tests. On a Mac, `bash TestMac.command` runs the Swift suite including migrations, reminders and SQLite. The included macOS workflow also builds and checks the app bundle.
- Linux checks covered C logic, layout geometry, SQL statements, Swift parsing, shell syntax and archive integrity. AppKit compilation, Finder layering, Spaces, media, permissions and native UI remain unverified on macOS. After building, try moving and resizing a photo, switching layouts twice, setting a short reminder, hiding tiles and relaunching. Confirm your tiles retain their positions and Finder handles clicks between them.
