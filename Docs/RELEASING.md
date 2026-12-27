# Making a release

1. Raise `EDITION_VERSION` in `Scripts/Classes/Singletons/Global.gd`, `config/version` in `project.godot`, and the version numbers in `export_presets.cfg` (Android also needs a higher `version/code`).
2. Run `Tools/test.sh`, then `Tools/build.sh` and `Tools/build_standard.sh` for every platform, then `Tools/installers.sh`. `Tools/build.sh` also starts the finished Windows build and loads every script in it, because exporting rewrites the scripts for the mod loader (a function that returns `Dictionary[String, int]` works in the editor and breaks in a build).
3. Commit and push.
4. Run `Tools/release.sh`. It refuses builds that contain the ROM, makes the portable copies for Windows, Linux and macOS, and uploads the shareable files as release `v<version>`.
5. Start the "check installers" workflow. It installs and starts the Linux and Mac versions on real machines.

## The account server

It is separate from the releases. In `Server`: run the tests, then `npx wrangler d1 execute smb-definitive-accounts --remote --file schema.sql`, then `npx wrangler deploy`. Players reach it through `https://msbuttwipe.pages.dev`, a small Pages project in `Server/address` that passes everything on. It only needs `npx wrangler pages deploy --branch main` in that folder when its own files change. Other games use it too, so only ever add to what it can do.

Google Drive needs a Google Cloud project with the Drive API and a "Web application" client. Its redirect address is `https://msbuttwipe.pages.dev/v1/drive/callback`. The client ID goes in `wrangler.jsonc`, the secret in `wrangler secret put GOOGLE_CLIENT_SECRET`. Without them the games just don't offer Google Drive.

## Online rooms

`Scripts/Classes/OnlineRoom.gd` has the address and public key of a free Supabase project and the login of a free relay (ExpressTURN). Both are made for being readable in a public game. Supabase only carries the few messages that bring players together. Never put a secret key, the service role or a database password in the game. The game reads the small `keepalive` table when someone hosts, so that the free project doesn't pause. `Tools/rooms_test.sh real` checks all of it.

## The browser version

`Tools/build_standard.sh "Web"` puts it in `Exports/Web`. It needs no special headers, so any place for static files works. Opening `index.html` as a file cannot work, because browsers block it. On Windows, `Play in Browser.cmd` in the same folder starts it from this computer. It never contains the ROM. Accounts and LevelShareSquare only work in it once a server with the headers for browsers and `passLevels` (`Server/src/index.js`) is deployed. LevelShareSquare lets no other page read its levels, so that server passes them on. When `Play in Browser.cmd` runs the game, it does that itself.

## How the updater finds it

`Scripts/Classes/Singletons/UpdateManager.gd` asks GitHub for the latest release and compares its tag with `EDITION_VERSION`. It picks the file by the end of its name:

| System | Name ends with | What happens |
|---|---|---|
| Windows | `Windows-Setup.exe` | installed over this copy, then the game opens again |
| Linux | `Linux.run` | the same |
| every system | `Update-from-<version>.zip` | the small update, see below |
| macOS | `macOS.dmg` | opened in Finder for the player to drag |
| Android | `Android.apk` | downloaded by the game, then Android asks to install it |
| iOS | `iOS-Xcode.zip` | the release's page is opened |

### The small update

`Tools/release.sh` compares the new game files with the earlier versions in `Tools/release/bases` and adds one `.zip` with only what changed. The number in its name is the oldest version it works on. It is the same for every system, because the game files are. The game downloads it, keeps it in the `patch` folder of its data, and `addons/game_patch` loads it over the installed files at the next start. The installed game itself never changes, so a copy with the ROM keeps its ROM.

- **Some changes need the whole game again:** another Godot version, a new or changed autoload or anything else in `project.godot`, the theme and its font settings, new native libraries, and `addons/game_patch` itself. `make_patch.py` says so and makes no patch for older versions, except for a new Godot version or native library: then empty `Tools/release/bases` first.
- A patch that doesn't reach the title screen or the ROM screen twice in a row isn't used anymore, and the game offers the whole download instead.
- Versions up to 1.1.1 can't use patches.

### Good to know

- The portable files end differently on purpose, so the updater never picks one. It updates a portable copy with the normal installer, which leaves `portable.txt` and `config` alone. On macOS the player replaces the app by hand.
- A download is only used when it matches the SHA-256 checksum that GitHub lists.
- **A private repository can't be seen by the game.** It then says that there are no public releases. Never put a GitHub token in the game to get around that.
- A copy with the ROM built in is never replaced on Windows or Linux: the update is installed next to it, after a question.
