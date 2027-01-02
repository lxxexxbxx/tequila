# tequila

[한국어](README.md) | English

- Wine launcher for running Windows games on Apple Silicon Macs
- GUI app (`Tequila.app`) and CLI (`tequila`) sharing the same data
- One bottle (WINEPREFIX) per group of games, using Wine builds from [Gcenx/macOS_Wine_builds](https://github.com/Gcenx/macOS_Wine_builds)
- App and CLI language: Korean if the Mac is set to Korean, English otherwise
- This page is a summary. Full details: [Korean README](README.md) (Korean only)

![Windows-style desktop with the start menu open](docs/images/desktop.en.png)

![Game list and bottle settings](docs/images/manage.en.png)

- The games shown are samples

## Features

- Windows-style desktop in a single Mac window: taskbar, start menu, and the Steam and STOVE windows inside it (games open in their own Mac window)
- Built-in settings ("recipes") for games that have actually been tested
- Renderer choice per bottle: WineD3D, DXVK, D3DMetal
- Steam games through the Windows Steam client or `steamcmd`
- RPG Maker MV/MZ games on native NW.js, without Wine
- Japanese locale, font substitution and Shift-JIS archive extraction
- Saves kept outside the bottle, in `~/games/saves/<bottle>/`
- Import of games, saves and registry keys from a Windows PC

## Requirements

- Apple Silicon Mac
- macOS 26 or later recommended
  - DXVK 3.2 with the KosmicKrisp Vulkan driver, used for DirectX 11 games, needs macOS 26
  - macOS 14 and 15: the app opens, but DirectX 11 games may not run well
- 5 GB or more of free disk space, plus the size of the games
- Rosetta 2 (installed during setup)
  - **May stop working on macOS 28**: Apple plans to keep Rosetta only for certain older games from that version ([Apple Support](https://support.apple.com/en-us/102527))

## Install

1. Download `Tequila-<version>-arm64.zip` from the [latest release](https://github.com/lxxexxbxx/tequila/releases/latest) and unzip it
2. Move `Tequila.app` to the Applications folder and open it
3. If macOS blocks the first launch: **System Settings → Privacy & Security → Open Anyway** (the app is not notarized by Apple)
4. Follow the **Set Up Tequila** window from top to bottom: Rosetta 2, Wine, bottle, and optionally the CLI

- Updates: the app checks GitHub once a day at launch and shows a notice when a new version is out. Downloading and replacing the app is manual
- Manual check: menu **Tequila → Check for New Version…**
- Step-by-step guide: [Install Guide](docs/INSTALL-client.en.md)

### From source

- Needs macOS 14 or later and Swift 6 (Command Line Tools are enough)

```sh
git clone https://github.com/lxxexxbxx/tequila.git && cd tequila
./scripts/install.sh
```

- Installs the CLI to `~/.local/bin/tequila` and the app to `~/Applications/Tequila.app`
- Tests: `./scripts/test.sh`

## Tested games (recipes)

- Some Steam and STOVE games come with settings that have been tested on real Macs
- Full list with the tested chips and macOS versions: `tequila recipe list`
- Known limits of each game: **Recipe** section of the game's page in the app, or `tequila recipe show <id>`
- Current recipes need macOS 26 or later
- Results on other Macs may differ
- Most online games with anti-cheat do not work

How to use a recipe:

1. Download the game in Steam or STOVE inside the Tequila window (STOVE: start menu → **Install STOVE…**)
2. Double-click the icon that appears on the Tequila desktop (some games do not start from Steam's own Play button)
3. If something is missing, the app lists what it will download. Click **Prepare** to continue

## Add your own game

- Drop an `.exe` or an archive (zip, 7z, rar) onto the Tequila window
- Or menu **File → Add Game…**
- Or the CLI:

```sh
tequila doctor                              # check the environment
tequila create mygames                      # create a bottle (add --jp for Japanese games)
tequila renderer mygames dxvk               # for DirectX 10/11 games
tequila game add sample --bottle mygames --exe ~/games/sample/Game.exe --title "Sample"
tequila play sample
```

### Renderers

| Renderer | For | Notes |
| --- | --- | --- |
| `wined3d` | DirectX 9 and older, 2D games | Default |
| `dxvk` | DirectX 10/11 | `--dxvk-version 3.2` also installs KosmicKrisp (macOS 26 or later) |
| `d3dmetal` | DirectX 11/12 | Needs a separate bottle on the `gptk` runtime. Subject to Apple's Game Porting Toolkit license |

### Steam games without the Steam client

```sh
tequila steam install                       # install steamcmd
tequila steam login <account>               # password and Steam Guard are typed into steamcmd
tequila create steam && tequila renderer steam dxvk
tequila steam get <appid>                   # download the Windows build and register it
tequila play <id>
```

- Works only for games that keep running without the Steam client

## Commands

| Command | Purpose |
| --- | --- |
| `runtime available\|install\|list\|default\|remove` | Wine runtimes |
| `create`, `list`, `info`, `set`, `env`, `dll`, `reset`, `delete`, `open` | Bottles |
| `renderer`, `mesa`, `webview2`, `fonts` | Graphics, OpenGL through Mesa, WebView2, Japanese fonts |
| `game add\|list\|remove\|launcher\|recipe`, `play` | Game profiles |
| `recipe list\|show\|prepare` | Tested game settings |
| `client install stove` | STOVE client |
| `steam install\|login\|get\|status` | steamcmd downloads and Steam client state |
| `nwjs install\|list` | Native NW.js for RPG Maker MV/MZ |
| `run`, `tool`, `shell`, `kill` | Run an exe, Wine tools, a shell, stop a bottle |
| `import`, `extract`, `saves` | Transfer from Windows, archives, saves |
| `init`, `export`, `doctor` | Set up a Mac, save the setup, diagnostics |

- Options: `tequila help <command>`
- To force a language: `TEQUILA_LANG=en` or `TEQUILA_LANG=ko`
- Commands that delete bottles or runtimes move them to the Trash

## Files

- `~/games`: game files, `tequila-setup.json`, and saves in `saves/<bottle>/`
- `~/Library/Application Support/tequila`: Wine runtimes, bottles, settings, logs
- To back up or move to another Mac: copy `~/games`, then run `tequila init` there

## Uninstall

1. Move `Tequila.app` to the Trash
2. Move `~/Library/Application Support/tequila` to the Trash
3. Keep or delete `~/games` (games and saves)

- CLI, if installed: also remove `~/.local/bin/tequila`

## License

- Code in this repository: [MIT](LICENSE)
- Software the app downloads separately, such as Wine, DXVK, NW.js and Steam, is covered by its own license
