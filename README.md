# Luminate

An Android app that films you as your own VRM character. The character is drawn over you in
the live camera picture and copies your face, head, arms, hands and legs. Everything runs
on the phone: no account, and nothing is uploaded.

Made with [Godot](https://godotengine.org) 4.8 and MediaPipe. It is a personal project in an
early state, tried on one phone so far.

## What it does
- Follows your face, upper body, hands with fingers, and legs in full-body shots.
- Uses any `.vrm` character, added inside the app. A sample character is included.
- Records video with sound, and takes photos, to the phone's gallery.
- Countdown, automatic stop, and an optional hand sign (a V, held for 1.5 seconds) to start
  and stop from a distance.
- Front and back camera, tall or wide picture, and a page to watch, share or delete clips.

## Build it
You need Linux (or WSL), Godot 4.8 with its Android export templates, JDK 17, the Android
SDK, and a phone with Android 10 or newer (arm64). Godot's editor settings must point to the
JDK, the SDK and a debug keystore; Godot's guide
[Exporting for Android](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_android.html)
explains these. The scripts look for Godot at `~/.local/bin/godot`, or where `GODOT` points,
for the JDK at `~/.local/opt/jdk-17`, or where `JAVA_HOME` points, and for the SDK (with
platform 36) at `~/Android/Sdk`, or where `ANDROID_HOME` points.

```bash
./fetch_deps.sh                # once: tracking plugin and models
./build.sh                     # makes build/app.apk
./phone.sh connect IP:PORT     # from the phone's Wireless debugging screen
./phone.sh app                 # build, install, launch, show the log
```

## Test it
```bash
./fetch_test_files.sh          # once: photos and characters; needs ffmpeg
./test_all.sh                  # all desktop tests, on a hidden display if Xvfb is installed
```

How it works, and why, is in [NOTES.md](NOTES.md).

## Credits
| What | By | Licence |
|---|---|---|
| [godot-vrm](https://github.com/V-Sekai/godot-vrm) and its MToon shader, in `app/addons/` | V-Sekai and contributors | MIT, see their `LICENSE` files |
| [Low-Poly Godette](https://github.com/SirRichard94/low-poly-godette), the sample character | SirRichard94, VRM version by Lyuma | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) |
| [GDMP](https://github.com/j20001970/GDMP), downloaded by `fetch_deps.sh` | j20001970 | MIT |
| [MediaPipe](https://github.com/google-ai-edge/mediapipe) models, downloaded by `fetch_deps.sh` | Google | Apache 2.0 |

## Licence
Luminate's own code is under the [MIT licence](LICENSE): use and change it as you like, but keep
the copyright notice. Everything in the table above keeps its own licence.
