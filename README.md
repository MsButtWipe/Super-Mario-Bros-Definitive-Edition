# Super Mario Bros. Definitive Edition

A fan-made edition of [Super Mario Bros. Remastered](https://github.com/JHDev2006/Super-Mario-Bros.-Remastered-Public) by JHDev2006 and its contributors, with more ways to play it. Definitive Edition is made by MsButtWipe.

**You need your own original SMB1 NES ROM to play.** No ROM is included here or in the releases. This is not a replacement for the original games, and it isn't connected to Nintendo or to the Remastered team. Please don't report problems with this edition to them.

## What it adds to Remastered

- Player profiles, each with its own three save slots, settings, mods and optional account, which syncs the saves, your achievements and your list of mods
- Your import on your other devices, through your own Google Drive or the same Wi-Fi/LAN
- A recreation of Super Mario Bros. 35 as its own game: 35 players, the last one standing wins. Alone, or with others over a code or Wi-Fi/LAN, and the computer plays for everyone who is missing, with small previews of the others. The levels come from Super Mario Bros., the Lost Levels, Special or all of them, and online that is drawn for every round
- All Night Nippon has a story, challenges, marathon and races like the other games, next to its levels for a rank
- Portal Mario, a game of its own with a portal gun: Super Mario Bros., the Lost Levels and Special with the gun always on and saves of their own, challenges, marathons and races with it, and the nine portal levels of the original with their cubes, lasers, light bridges, gels and faith plates. Portals follow the rules of the original. Aim with the mouse, the second stick or a second stick on the touch screen. The levels, the logo and the portals come from [mari0](https://github.com/Stabyourself/mari0) by Maurice Guégan (Stabyourself), under the MIT License
- Races through any level of the four games, You VS. Boo included: up to 8 players and computer players, with the level picked by the host, by a vote, or by everyone
- Solo, Local and Online right behind Play
- Local multiplayer for up to 8 players: taking turns, co-op and VS, in Custom Levels and All Night Nippon too, with a shared screen or a split one
- Online play by hosting a game and sharing a short code, without any router settings, and Wi-Fi/LAN play, where the game shows up on the other devices by itself
- GameBanana inside the game: characters, resource packs, levels, level packs, music and more, also downloading in the background
- Modifiers in the pause menu once you finish a game: infinite lives, endless star, game speed, flipped levels and more
- Another character at any time, and more or fewer players, from the pause menu
- Full mouse control, next to keyboard, controller and touch, with settings for each
- Moves from other games, if you want them: Spin Jump, Air Twirl, Ground Pound, Wall Jump, Dive and a portal gun, with sprites for every character, and Jump Buffer and Coyote Time as helpers, all on their own Moveset page
- Joining during a level, and skipping cutscenes
- Updates inside the game
- Versions for Windows, Linux, macOS, Android, iOS and browsers

## Playing in a browser

The game also runs [straight from the browser](https://msbuttwipe.github.io/Super-Mario-Bros-Definitive-Edition/), with nothing to install. The first start downloads the game, and then it asks for your ROM, which stays in your browser. Saves stay in that browser too, unless you sign in to an account.

## Installing

Files are on the [Releases](https://github.com/MsButtWipe/Super-Mario-Bros-Definitive-Edition/releases) page.

| System | File | How |
|---|---|---|
| Windows | `Windows-Setup.exe` | Open it. Windows may warn about an unknown publisher: More info, Run anyway |
| Linux (x86_64) | `Linux.run` | Run `sh` followed by the file's name in a terminal, or mark it as executable and open it |
| macOS | `macOS.dmg` | Open it and drag the game to Applications. The app isn't notarized by Apple, so the first time you may have to allow it in System Settings, Privacy & Security |
| Android | `Android.apk` | Open it and allow installing from your browser |
| iOS | `iOS-Xcode.zip` | An Xcode project. Making an app out of it needs a Mac; see the note inside |

Later versions can be installed from Extras, Updates in the game.

Windows, Linux and macOS also have a portable version: `Windows-Portable.zip`, `Linux-Portable.tar.gz` and `macOS-Portable.zip`. Unpack it anywhere and open the game from that folder. Saves stay in the folder too. On a Mac, do the step in its `READ ME.txt` first.

## Editing it

Open the project with Godot 4.6.2 (the .NET edition). Notes are in [Docs](Docs), and the tests are in [Tests](Tests).

## License

GPL-3.0, like Remastered. See [LICENSE](LICENSE) and [credits.txt](credits.txt).
