# Making a release

1. Raise `EDITION_VERSION` in `Scripts/Classes/Singletons/Global.gd`, and the version numbers in `export_presets.cfg` (Android also needs a higher `version/code`).
2. Run `Tools/test.sh`, then `Tools/build.sh` and `Tools/build_standard.sh` for every platform, then `Tools/installers.sh`. `Tools/build.sh` also starts the finished Windows build and loads every script in it, because exporting rewrites the scripts for the mod loader (a function that returns `Dictionary[String, int]` works in the editor and breaks in a build).
3. Commit and push.
4. Run `Tools/release.sh`. It refuses builds that contain the ROM, makes the portable copies for Windows, Linux and macOS, and uploads the shareable files as release `v<version>`.
5. Start the "check installers" workflow. It installs and starts the Linux and Mac versions on real machines.

## The account server

It is separate from the releases. In `Server`: run the tests, then `npx wrangler d1 execute smb-definitive-accounts --remote --file schema.sql`, then `npx wrangler deploy`. Players reach it through `https://msbuttwipe.pages.dev`, a small Pages project in `Server/address` that passes everything on. It only needs `npx wrangler pages deploy --branch main` in that folder when its own files change. Other games use it too, so only ever add to what it can do.

Google Drive needs a Google Cloud project with the Drive API and a "Web application" client. Its redirect address is `https://msbuttwipe.pages.dev/v1/drive/callback`. The client ID goes in `wrangler.jsonc`, the secret in `wrangler secret put GOOGLE_CLIENT_SECRET`. Without them the games just don't offer Google Drive.

## How the updater finds it

`Scripts/Classes/Singletons/UpdateManager.gd` asks GitHub for the latest release and compares its tag with `EDITION_VERSION`. It picks the file by the end of its name:

| System | Name ends with | What happens |
|---|---|---|
| Windows | `Windows-Setup.exe` | installed over this copy, then the game opens again |
| Linux | `Linux.run` | the same |
| macOS | `macOS.dmg` | opened in Finder for the player to drag |
| Android | `Android.apk` | opened in the browser |
| iOS | `iOS-Xcode.zip` | the release's page is opened |

- The portable files end differently on purpose, so the updater never picks one. It updates a portable copy with the normal installer, which leaves `portable.txt` and `config` alone. On macOS the player replaces the app by hand.
- A download is only used when it matches the SHA-256 checksum that GitHub lists.
- **A private repository can't be seen by the game.** It then says that there are no public releases. Never put a GitHub token in the game to get around that.
- A copy with the ROM built in is never replaced on Windows or Linux: the update is installed next to it, after a question.
