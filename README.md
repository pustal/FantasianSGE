<p align="center">
  <img src="assets/brand/app_icon.png" width="128" alt="FantasianSGE logo">
</p>

<h1 align="center">FantasianSGE</h1>

<p align="center">
  Move your <b>FANTASIAN</b> progress between the <b>Apple Arcade</b> release (Mac, iPhone, iPad)<br>
  and <b>FANTASIAN Neo Dimension</b> on Steam, in both directions. A Mac app, with optional<br>
  helpers for Windows and Steam Deck.
</p>

<p align="center">
  <a href="https://ko-fi.com/pustal"><img src="https://img.shields.io/badge/Support%20me%20on-Ko--fi-FF5E5B?logo=ko-fi&logoColor=white" alt="Support me on Ko-fi"></a>
  <a href="https://github.com/pustal/FantasianSGE/releases"><img src="https://img.shields.io/github/v/release/pustal/FantasianSGE?label=Download" alt="Download"></a>
</p>

<p align="center">
  <img src="docs/screenshots/extract_dark.png" width="48%" alt="Extracting an Apple Arcade save">
  <img src="docs/screenshots/insert_guided_loaded_light.png" width="48%" alt="Inserting a Steam save back on a Mac">
</p>

---

## Contents

- [App or script?](#app-or-script)
- [Before you start: back up](#before-you-start-back-up)
- [Installing the app](#installing-the-app)
- [Apple Arcade to Steam](#apple-arcade-to-steam)
- [Steam to Apple Arcade](#steam-to-apple-arcade)
- [Editing a save](#editing-a-save)
- [Where the saves are](#where-the-saves-are)
- [Using the original script](#using-the-original-script)
- [Troubleshooting](#troubleshooting)
- [Support the project](#support-the-project)

## App or script?

| | The app (recommended) | The script (`FantasianSGE.sh`) |
|---|---|---|
| Apple Arcade → Steam | ✅ | ✅ |
| Steam → Apple Arcade | ✅ (on a Mac) | ❌ |
| Runs on | macOS, plus [optional helpers](#optional-helpers-windows-and-steam-deck) for Windows and Linux / Steam Deck | macOS (Terminal) |
| Pick which slots to move | ✅ | ❌ (all of them) |
| Keep your existing Steam slots | ✅ (merge) | ❌ (replaces the file) |
| Writes the format current Neo Dimension expects | ✅ (encrypted) | ⚠️ older, unencrypted format |
| Edit gil, EXP, skill points and items | ✅ | ❌ |
| Backs up before changing anything | ✅ | ❌ |

The script is the original version of this project, kept for anyone who prefers the
Terminal. Neo Dimension has since moved to encrypted saves, so a file made by the
script may not load in the current game. If that happens, open the script's
`root.json` in the app's **Extract** tab and save it again: the app converts it.

## Before you start: back up

The app backs up every save it changes, but a copy of your own costs nothing:

- **Apple Arcade (Mac):** copy the whole `FANTASIAN` save folder (see
  [Where the saves are](#where-the-saves-are)) somewhere safe.
- **Neo Dimension:** copy `root.json`.

Always quit the game before moving saves, unless the app tells you to start it.

## Installing the app

FantasianSGE is a **Mac app**. Apple Arcade keeps FANTASIAN's save on your Mac (and
syncs it between Apple devices through iCloud), so the Mac is where the save can be
read, and the only place a save can be put back. The Mac app does the whole job on its
own: the only thing left for you is copying `root.json` to or from the PC or Steam Deck.

Download it from the **[Releases page](https://github.com/pustal/FantasianSGE/releases)**.

### macOS

1. Download the macOS zip, unzip it and drag **FantasianSGE.app** into
   *Applications*.
2. If the build is not notarized, macOS refuses to open it the first time ("damaged"
   or "cannot be opened"; nothing is damaged). Either run this once in Terminal:
   ```sh
   xattr -dr com.apple.quarantine /Applications/FantasianSGE.app
   ```
   or try to open it, then go to *System Settings > Privacy & Security* and click
   **Open Anyway**.
3. **Let it read FANTASIAN's save.** FANTASIAN keeps its save inside its own app
   folder, which macOS protects:
   - **macOS 14 to 26:** the first time the app reads your save, macOS asks whether
     FantasianSGE may access data from other apps. Click **Allow**.
   - **macOS 27 and later:** macOS no longer asks; it just blocks the app. FantasianSGE
     then shows how to fix it: click **Open Privacy & Security**, go to **Full Disk
     Access**, turn on **FantasianSGE** (or add it with **+**), and let macOS quit and
     reopen it.

   Builds without a developer certificate may need this again after an update,
   because macOS recognises them by their exact build.

On an older Intel Mac where the app's icon bounces but no window appears, use the
zip whose name ends in `-skia` instead.

**Updates:** each time it starts, the app asks GitHub whether a newer version exists
(nothing about you or your saves is sent). When there is one, the **About** tab gets a
dot and a button to download it.

### Optional helpers: Windows and Steam Deck

You don't need these. They save you copying `root.json` by hand on the machine where
you play Neo Dimension: the helper finds the game's save by itself and installs the
converted one there, keeping a backup of the old file. It can also convert a
`FANTASIAN` folder (or zip) you copied from the Mac. A helper cannot reach the Apple
Arcade save, and putting a save back into Apple Arcade always needs the Mac app.

**Windows**

1. Download the Windows zip. If Windows marked it as downloaded, right-click it >
   *Properties* > tick **Unblock**. Then extract it **with all its files** (the `.exe`
   needs the DLLs and the `data` folder next to it).
2. Run **FantasianSGE.exe**. If SmartScreen says "Windows protected your PC", click
   **More info > Run anyway**.

**Linux and Steam Deck**

1. On the Steam Deck, switch to **Desktop Mode** first.
2. Download the Linux `.tar.gz`, extract it, and run `fantasian_sge` inside the
   extracted folder (double-click it, or run it from a terminal).
3. Optional: right-click it and **Add to Steam** to launch it from Game Mode.

Run Neo Dimension and save once before using a helper, so its save folder exists.

### iPhone and iPad

iOS does not let any app read another app's files, so no app can reach FANTASIAN's
save on an iPhone. You don't need it to, though: FANTASIAN syncs its saves through
iCloud, and your Apple Arcade subscription includes the **Mac** version. Install
FANTASIAN on a Mac signed in to the same Apple Account, open it once so your save
downloads, and use FantasianSGE on the Mac. Anything you insert there reaches your
iPhone through iCloud the same way.

## Apple Arcade to Steam

<p align="center">
  <img src="docs/screenshots/extract_merge_light.png" width="70%" alt="The Extract tab, merging into an existing Steam save">
</p>

### 1. Get your Apple Arcade save into the app

Open the **Extract** tab.

- **On the Mac where you play:** click **Use this Mac's save**.
- **In a Windows or Steam Deck helper:** copy the whole `FANTASIAN` folder from the Mac
  (or a zip of it), then click **Choose folder…** or **Choose files or zip…**. Copy the
  whole folder, not just `SaveDataEntity.sqlite`: your latest progress lives in the
  `SaveDataEntity.sqlite-wal` file beside it.

Your slots appear with their date, play time, gil and location. Untick any you don't
want to bring across.

### 2. Keep your Steam progress (optional)

If you already play Neo Dimension and want to keep slots you made there, switch on
**Merge into an existing Neo Dimension save** and click **Choose root.json…** (copy it
from the PC or Steam Deck first). The Windows and Steam Deck helpers find it by
themselves. Slots that will be
overwritten are marked **replaced**; every other Steam slot stays as it is.

Without merging, the app makes a new save holding only your Apple Arcade slots.

### 3. Create the Steam save

- **Save root.json…** saves the new file wherever you choose. Close Neo Dimension,
  back up the `root.json` already in its save folder, and put the new one in its
  place (see [Where the saves are](#where-the-saves-are)).
- **Install into Neo Dimension** (in the Windows and Steam Deck helpers, when merging
  into the save they found) does that for you and keeps a backup next to it as
  `root.json.backup_<date>`.

Start Neo Dimension and load your slot. If the game has never saved on this PC, start
a new game and save once first, so its save folder exists.

## Steam to Apple Arcade

This direction needs a **Mac** with FANTASIAN installed, and the game must have saved
on that Mac at least once. Get your `root.json` from the PC or Steam Deck (see
[Where the saves are](#where-the-saves-are)) onto the Mac first.

1. Open the **Insert** tab, click **Choose root.json…** and tick the slots to bring
   across. Slots marked **replaces Mac slot** will overwrite the Mac's slot with the
   same number.
2. Choose how to put it in:

### Guided (recommended)

FANTASIAN syncs through iCloud, and iCloud only keeps saves the game itself made. A
save copied into place from outside gets replaced by the cloud copy. So the guided
method lets the game load your Steam slot and then has *you* save it in the game.
The app tells you what to do at each step:

| | You do | Then click |
|---|---|---|
| 1 | Quit FANTASIAN. | **Quit FANTASIAN, then start** (the app backs up your save) |
| 2 | Start FANTASIAN and stay on the main menu. | **Game is on the main menu** |
| 3 | Open **Load**, pick your Steam slot and let it load. Don't quit. | **Slot is loaded** |
| 4 | Save at a save point, in an empty slot if you have one. If the Load screen looks empty or old, ignore it. | **I saved in game** |

<p align="center">
  <img src="docs/screenshots/insert_done_light.png" width="70%" alt="The guided insert, finished">
</p>

Then quit and reopen FANTASIAN to check. If it asks **Confirm Save Data**, pick the
newest copy. Your iPhone and iPad get the save through iCloud.

Changed your mind halfway? **Stop and put my files back** restores the Mac's own save
files at any step.

### Direct write

Writes the slots straight into the Mac's save, in one click (**Quit FANTASIAN, then
write**). Only use it when iCloud is off for FANTASIAN or the Mac is offline; otherwise
iCloud may replace it with the cloud copy the next time the game starts.

Both methods back up the Mac's save folder to `~/Documents/FantasianSGE Backups` first.

## Editing a save

The **Edit** tab changes a few values in any save the app can open: a Neo Dimension
`root.json`, an Apple Arcade save, or a `root.json` made by the old script.

<p align="center">
  <img src="docs/screenshots/editor_dark.png" width="70%" alt="The save editor">
</p>

1. **Open a save** (*Use this Mac's save*, *Use this PC's save* in the helpers, or
   choose a file or folder).
2. **Pick a slot.** You can edit several slots before saving; each edited one is
   marked *edited*.
3. **Edit:**
   - **Gil.**
   - **Party:** each character's **EXP** (the game works out the level from it) and
     unspent **skill points** for the skill board. Characters show as `PC001 · Sword`
     and so on, since the save names them only by ID; ★ marks the active party.
   - **Items:** pick a category, then change counts. *Add an item from another slot*
     adds an item this slot doesn't have yet, if another slot of the same save has it.
     **Key items** are shown but locked, because changing them can break quests.
   Each changed field shows what it was, with an undo button.
4. **Save:**
   - **Save edited root.json…** writes a Neo Dimension save wherever you choose.
   - **Save over root.json (keeps a backup)** replaces the file you opened and keeps
     the old one beside it as `root.json.backup_<date>`.
   - **Put into Apple Arcade…** (Mac only) sends the edited save to the **Insert** tab,
     to go into the game with the guided method.

Everything you don't change stays exactly as the game wrote it, down to the byte.
FANTASIAN's own limits (maximum gil, stack sizes, the EXP table) aren't documented, so
the editor only stops numbers the game can't store at all; very large amounts get a
caution. Keep amounts believable, close the game before replacing its save, and load
the slot to check it before playing on.

## Where the saves are

| Game | Save location |
|---|---|
| Apple Arcade, Mac | `~/Library/Containers/com.mistwalkercorp.fantasian/Data/Library/Application Support/FANTASIAN/` |
| Neo Dimension, Windows | `Documents\My Games\FANTASIAN Neo Dimension\Steam\<steam id>\_data\root.json` |
| Neo Dimension, Steam Deck / Linux | `~/.local/share/Steam/steamapps/compatdata/2844850/pfx/drive_c/users/steamuser/Documents/My Games/FANTASIAN Neo Dimension/Steam/<steam id>/_data/root.json` |

`<steam id>` is a long number, one folder per Steam account that played.

To open the Mac folder in Finder: *Go > Go to Folder…* (⇧⌘G) and paste the path.

Slot names: `GameData0` is the **autosave** and `GameData1` to `GameData10` are
**Slots 1 to 10**, as on the game's Load screen.

## Using the original script

`FantasianSGE.sh` reads the Apple Arcade save on your Mac and writes a `root.json` for
Neo Dimension. It takes every slot and replaces the whole Steam save. See
[App or script?](#app-or-script) for what it does not do.

1. Quit FANTASIAN.
2. Open **Terminal** and install Apple's command-line tools, which provide `python3`
   (if they are already installed, it says so):
   ```sh
   xcode-select --install
   ```
3. Go to the folder with the script, make it executable and run it:
   ```sh
   cd ~/Downloads
   chmod +x FantasianSGE.sh
   ./FantasianSGE.sh
   ```
4. It writes `root.json` in that folder. Close Neo Dimension, back up its current
   `root.json`, and copy the new one over it (see
   [Where the saves are](#where-the-saves-are)). If the game has never saved on that PC,
   start a new game and save once first.

If the script cannot find your save, copy the script into the `FANTASIAN` save folder,
open the script in a text editor and change the `DATABASE_PATH=` line to
`DATABASE_PATH="./SaveDataEntity.sqlite"`, then run it from there.

If Neo Dimension does not load the file, open it in the app's **Extract** tab and
save it again: the app writes the format the current game expects.

## Troubleshooting

**"There is no FANTASIAN save in this database… its -wal file was not next to it."**
You copied only `SaveDataEntity.sqlite`. Copy the whole `FANTASIAN` folder (or zip it),
or pick the `.sqlite` together with its `-wal` and `-shm` files.

**"macOS is not letting FantasianSGE read FANTASIAN's save."** Give it Full Disk
Access (see [Installing the app](#installing-the-app), step 3), then quit and reopen it.
If you turned it on before an update, check it's still on.

**"There is no FANTASIAN save on this Mac yet."** Start FANTASIAN on this Mac, save once,
quit, and try again. The game needs a save of its own before it can receive one.

**"Quit FANTASIAN first" / "FANTASIAN is not running."** The app checks the game at each
step. Do what the message says and click the same button again; nothing was changed.

**The Mac's slot came back after I used Direct write.** iCloud replaced it with the
cloud copy. Use the Guided method.

**A file or folder dialog doesn't open.** The app shows the reason in a red box.
Please [open an issue](https://github.com/pustal/FantasianSGE/issues) with that text.

**An edited value looks wrong in the game.** Restore the backup (below), or open the
save in the Edit tab again and put the value back.

**I want my old save back.**
- *Mac:* quit FANTASIAN, open `~/Documents/FantasianSGE Backups`, and copy the
  `SaveDataEntity.sqlite` files from the backup you want into the `FANTASIAN` save
  folder, replacing the ones there.
- *Neo Dimension:* rename `root.json.backup_<date>` back to `root.json`.

Before playing many hours on a moved save, load it and check it in the game.

## Support the project

If FantasianSGE saved your progress, please consider
**[buying me a Ko-fi](https://ko-fi.com/pustal)** ☕. Bug reports and ideas are
welcome in [Issues](https://github.com/pustal/FantasianSGE/issues).

<p align="center">
  <img src="docs/screenshots/about_phone_dark.png" width="240" alt="FantasianSGE on a phone">
</p>

## For developers

Building, tests and the save formats: [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).
Release binaries (signing, notarization, packaging): [docs/RELEASING.md](docs/RELEASING.md).

## Thanks

- uior, Xsonicdragon and Square_Ad1583 on Reddit, for providing data and helping debug
  the original script.
- [mathcodergamer/FantasianND-Save-Editor](https://github.com/mathcodergamer/FantasianND-Save-Editor),
  which worked out the Neo Dimension format and its encryption.
- [RobThePCGuy/Fantasian-Save-Transfer](https://github.com/RobThePCGuy/Fantasian-Save-Transfer),
  whose research into iCloud, the slot layout and the guided insert this app follows.

## License

GPL-3.0, see [LICENSE](LICENSE). FantasianSGE is a fan project, not affiliated with
Mistwalker, Square Enix or Apple.
