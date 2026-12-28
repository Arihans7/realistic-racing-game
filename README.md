# Realistic Racing Game

A racing game for Windows, made with Godot 4.8. Four cars and two motorbikes with a rider, an island coast road with a tunnel, a test track, and four kinds of weather: sunset, sunny, rain and dust storm.

![The V12 Supercar at sunset](website/img/share.jpg)

## Play
Download `RealisticRacingGame-Windows.zip` from [Releases](../../releases/latest), unpack it and start `RealisticRacingGame.exe`. You need 64-bit Windows and a separate graphics card. It was measured on an RTX 3050 laptop at about 60 frames per second in 1080p.

## Run from the source
Open the folder with [Godot 4.8](https://godotengine.org). The first start imports the assets and takes a while.

The models of the GT, the rally car and the 6x6 are not in this repository, because their authors are not known. Neither are the two motorbikes: one may not be used commercially, the origin of the other is doubtful. Those five drive with simple stand-in bodies here. The download has the detailed ones.

## Folders
- `scripts`, `scenes`: the game, its car physics and its maps
- `ambient_occlusion`, `volumetric_clouds`, `wave_shader` and the like: one folder for each effect
- `tests`: run them with `bash tools/test.sh`
- `tools`: scripts that prepare the assets and build the release
- `website`: the download page

## Credits
Every asset with its author and licence is listed in [CREDITS.md](CREDITS.md). The game is not connected with any car or motorbike maker.
