# Tequila Install Guide

- Tequila: an app for running Windows games on Apple Silicon Macs (uses Wine)
- App language: Korean if the Mac is set to Korean, English otherwise

## Requirements

- Apple Silicon Mac (M1 or later)
- **macOS 26 or later recommended**
  - DXVK 3.2 with KosmicKrisp, used for DirectX 11 games (Unity, Unreal and so on), needs macOS 26
  - macOS 14 and 15: the app opens, but DirectX 11 games may not run well
  - **May stop working on macOS 28**: Tequila needs Rosetta, and Apple plans to keep it only for certain older games from that version ([Apple Support](https://support.apple.com/en-us/102527))
- Internet connection (setup downloads several hundred MB for Wine and the renderer)
- 5 GB or more of free disk space, plus the size of the games

## Install

1. Download `Tequila-<version>-arm64.zip` from the [latest release](https://github.com/lxxexxbxx/tequila/releases/latest) and double-click to unzip it
2. Move `Tequila.app` to the **Applications** folder
3. Open the app

### If macOS blocks the first launch

- Reason: this app is not notarized by Apple, so macOS stops it the first time

1. Click **Done** (or Cancel) in the warning
2. Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to the message about Tequila
3. Click **Open Anyway** again in the next window and enter your Mac login password

- In Terminal instead (change the path to where you put the app):

```sh
xattr -dr com.apple.quarantine /Applications/Tequila.app
```

## First-time setup

- The **Set Up Tequila** window opens the first time you start the app
- Go through the steps from top to bottom
- To open it again: menu **File → Setup…**

1. **Install Rosetta 2**: needed by Wine, which is an Intel program. macOS asks for an administrator password
2. **Install wine-staging**: downloads the tested version of Wine
3. **Create Bottle**: a Windows environment to put games in. For Japanese games, turn on "For Japanese games"
4. **Install Command-Line Tool** (optional): only needed to use the `tequila` command in Terminal

## Adding games

- Drop the game's `.exe` or an archive (zip, 7z, rar) onto the Tequila window
- Or use the menu **File → Add Game…**
- Game files and saves: the `games` folder in your home folder (`~/games`)
- Saves: `~/games/saves/<bottle name>/` (include this folder in your backups)

### Games with tested settings

- Some Steam and STOVE games come with tested settings built into the app
- After you download one, its icon appears on the Tequila desktop and its page shows a **Recipe** section
- Full list: `tequila recipe list` in Terminal (needs the command-line tool)
- Needs macOS 26 or later
- Tested Macs are listed in the **Recipe** section. Results on other Macs may differ

1. Download the game in Steam on the Windows desktop
   - STOVE games: click **Install STOVE…** in the start menu first, then download the game in STOVE
2. When it is downloaded, **start it with the icon** that appears on the desktop
   - Some games do not start from Steam's own Play button
3. If something is missing, the app shows what it will download. Click **Prepare** to download it, apply it, and start the game

## Updating

- When a new version is out, a notice appears at the bottom right of the app
- To check yourself: menu **Tequila → Check for New Version…**

1. Click **Download** in the notice, then download the new zip from the page that opens and unzip it
2. Quit Tequila and replace `Tequila.app` in the Applications folder with the new one
3. If macOS blocks it again, repeat the **Open Anyway** steps above

- If STOVE windows are not shown, turn the screen recording permission on again
- Games, saves and logins are stored outside the app, so they are kept

## If something goes wrong

- Check **Diagnostics** in the menu **Tequila → Settings…**
- See the last run in **Run logs** on the game's page. Attach the log file when you report a problem
- Most online games with anti-cheat do not work

## Uninstall

1. Move `Tequila.app` to the Trash
2. To delete Wine and the bottles, move `~/Library/Application Support/tequila` to the Trash
3. Keep or delete your games and saves (`~/games`)
