# Butt Wipe Accounts

One account for every Definitive Edition game. Written 2026-12-22.

The player makes an account once, in any of the games, and logs in to it in the others. Each game keeps its own save, leaderboards and achievements in it. Nothing is mixed between games.

- Server: `https://msbuttwipe.pages.dev/v1`. Use this address in new and updated games.
- Its code is in `Source/Server` of Super Mario Bros Definitive Edition. There is only this one server. Don't make another one or copy its code into other games.
- Ready-made code for Windows C++ games: `ButtWipeAccounts.h` (its original is `Source/Server/clients/` there). It is tested as 32-bit and 64-bit.
- For Godot games in GDScript, copy from `AccountManager.gd` and `AccountMenu.gd` there. C# games can use `Rfc2898DeriveBytes.Pbkdf2` and `HttpClient`.

## In the game

- The menu entry is always **Account**, on the title screen (under Extras if the game has it). It never changes to the player's name.
- The screen it opens is titled **Butt Wipe Accounts**.
- Signed out: Log In, Create Account, Forgot Password, Back.
- Signed in: the player's name as the title, then Sync Now, Log Out, Delete Account, Back.
- After creating an account or using Forgot Password, show the recovery code with Copy Code and I Have Saved It. It is shown only once, and there is no email to fall back on.
- Delete Account asks for the password and a second press, and says that it deletes the account in **every** Definitive Edition game. Progress on the device stays.
- Everything works with mouse, keyboard and controller, so there is an on-screen keyboard too.
- The game must be fully playable signed out and offline. Never make the player wait for the server while playing.

## Names of the games

`smb` Super Mario Bros, `smw` Super Mario World, `smb2` Super Mario Bros 2, `smb3` Super Mario Bros 3, `sml` Super Mario Land, `sml2` Super Mario Land 2, `jungle` Rayman Jungle Run, `fiesta` Rayman Fiesta Run, `rayman2` Rayman 2, `adventures` Rayman Adventures, `mini` Rayman Mini, `ctr` `ctre` `ctrtt` the three Cut the Rope games.

Another game has to be added to `GAMES` in `Server/src/index.js` first.

## Rules

- Names have 3 to 16 letters, digits, `-` or `_`. Capitals don't matter when logging in.
- Passwords need at least 8 characters. The game checks this, because the server never sees the password.
- The password is never sent or stored. The game sends a key made from it:
  PBKDF2, HMAC-SHA256, 100000 rounds, 32 bytes, as 64 small hex letters. The salt is the text `smbde:` followed by the name in small letters.
  **Every game must use exactly this**, `smbde:` included, or the account won't work in the other games.
- After signing in, keep only the name and `token` with the game's own saves. A token lasts 180 days. Never put it in a log.
- Send it as the header `Authorization: Bearer <token>`.

## Calls

Everything is JSON. Errors look like `{"error": "wrong_login"}`.

| Call | Send | Get |
|---|---|---|
| `POST /signup` | `username`, `key` | `username`, `token`, `recovery_code` |
| `POST /login` | `username`, `key` | `username`, `token` |
| `POST /recover` | `username`, `recovery_code`, `new_key` | `username`, `token`, a new `recovery_code`. Signs out every device |
| `POST /logout` | | nothing |
| `POST /delete-account` | `key` | nothing |
| `GET /account` | | `username`, `games` with `game` and `updated_at` |
| `GET /games/<game>/save` | | `revision`, `data`, `updated_at`. Revision 0 means nothing is saved yet |
| `PUT /games/<game>/save` | `base_revision`, `data` | the new `revision` |
| `POST /games/<game>/scores` | `board`, `score`, `time_ms` | `best`: whether it beat the player's own best |
| `GET /games/<game>/scores?board=<board>` | | `scores`: the ten best, each with `username`, `score`, `time_ms` |
| `GET /games/<game>/import` | | `imported`, `drive_available`, `drive_linked`, `pair_key` |
| `POST /games/<game>/import` | | the same, after noting that the player has imported |
| `GET /drive` | | `available`, `linked` |
| `POST /drive/link` | | `url`, a page to open in the browser. It works once, for ten minutes |
| `POST /drive/token` | | `access_token` for Google Drive, `expires_in` seconds |
| `POST /drive/unlink` | | nothing |
| `POST /games/<game>/achievements` | `ids`, up to 100 numbers from 0 to 999 | `ids`: everything unlocked. Send an empty list to only ask |

Errors: `bad_username`, `username_taken`, `wrong_login`, `wrong_recovery`, `signed_out`, `newer_save`, `too_large`, `drive_unavailable`, `drive_not_linked`, `drive_offline`, `too_many_attempts` (with `retry_after` seconds), `bad_request`, `not_found`, `server_error`. A game adds `offline` when there is no answer.

## Saves

- `data` is one text of up to 1 MB per game. Pack the save files into one piece, compress it, and send it as base64. Only the game itself reads it.
- Keep the `revision` last seen on this device, and send it as `base_revision`. If another device saved in between, the answer is `newer_save` and nothing is changed.
- When both the device and the account have new progress, ask the player which one to keep. Never choose for them.
- Before replacing progress on the device, keep a backup of it. Only do it on the title screen, never during a level.
- Check names inside a downloaded save before writing files, so nothing can land outside the save folder.

## Bringing the import to another device

For games where players import their own copy of the original. **Never send game files to the account server.** It only keeps a note that the player has imported. The files travel in one of two ways, and if neither works, the game asks for the player's own copy again.

**Google Drive.** The player links it once, for all games. After that, signing in on a new device is enough.
- To link: call `POST /drive/link`, open the `url` in the browser, and ask `GET /drive` every few seconds until it is linked.
- To use it: call `POST /drive/token`, then talk to Google directly with the `access_token`. Never store that token or put it in a log.
- Upload with `appProperties` set to `{"game": "<game>"}`, and find it again with `appProperties has { key='game' and value='<game>' } and trashed=false`. Players may rename or move the file.
- Check a download like any other import before using it. It may be damaged, or replaced by the player.
- The server keeps Google's permission encrypted, and it only covers files that the games made themselves (`drive.file`). Always offer Unlink Google Drive.

**The same Wi-Fi/LAN.** `NearbyCopy.gd` here is ready to copy. The device with the import opens Other Devices, Send Over Wi-Fi/LAN, and the new one chooses Same Wi-Fi/LAN.
- `pair_key` is the same on every device of the account and different for each game. A new password changes it. Keep it with the sign-in, never in a log.
- Every message is encrypted and signed with it, so other people on the network can't read, fake or ask for anything.
- Only listen while that screen is open. Otherwise firewalls and phones ask the player questions at odd moments.
- Copy over UDP port 25566. Both sides ask every address of their own network, which works on phones too.

## Leaderboards and achievements

- A higher `score` wins. With the same score, the shorter `time_ms` wins. For boards that only count time, always send score 0.
- `board` is up to 32 letters, digits, `-` or `_`, such as `1-4`. Use the same names in every version of a game.
- Everyone with an account can see the names on the boards.
- Only send runs and achievements made while signed in to that account.
