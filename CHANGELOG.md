# Changelog

## 1.1.1

- **macOS 27: the app now explains when macOS blocks it.** macOS 27 no longer asks
  whether an app may read another app's data; it just blocks it, and the app used to
  report that FANTASIAN had never saved. It now says what happened and shows how to
  turn on Full Disk Access, with a button that opens Privacy & Security.

## 1.1.0

- **Save editor.** A new *Edit* tab changes gil, each character's EXP and unspent
  skill points, and item counts, in a Neo Dimension save, an Apple Arcade save, or a
  file made by the old script. Only the values you change are touched; story items
  are locked. Save the result as a `root.json`, over the file you opened (with a
  backup), or, on a Mac, send it to the *Insert* tab.
- **Update check.** The app asks GitHub for the latest release when it starts, puts
  a dot on the *About* tab when there is a newer one, and links to the right download
  for your system.
- Paths in your home folder are shown as `~/…`.

## 1.0.0

- First release of the app: move saves between Apple Arcade and Neo Dimension in both
  directions, with the iCloud-safe guided insert on macOS, merging into an existing
  Steam save, and backups before every change.
- Helper builds for Windows and Linux / Steam Deck.
- The original `FantasianSGE.sh` script stays in the repository.
