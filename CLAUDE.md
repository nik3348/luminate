# Lumi

Android app (Godot 4.8, GDScript) that records the user with a VRM character
following their face. Progress, decisions and findings are in NOTES.md: read it
before starting, and update it when a milestone or decision changes.

## Commands
- `./fetch_deps.sh`: once per checkout, downloads the face tracking plugin and model.
- `./phone.sh app`: build, install, launch and show the log. Use this instead of
  raw adb. Also `connect IP:PORT`, `install app` and `logs app [SECONDS]`.
- `./build.sh app`: build only.
- `./test.sh NAME [arguments]`: desktop tests (listed in NOTES.md). Always use this:
  it keeps the window out of the way of other work.

## Pitfalls
- Put `timeout` on any direct adb call: it waits forever for a missing phone.
- Never run `dumpsys media.camera` on the phone: cut short by `head`, it crashed the
  camera service, and the running app lost its camera.
- "MediaPipePacket already has member 'get'" at startup is harmless.
- Desktop tests share `user://settings.cfg`; don't run `controls_test` twice at once.
- The shell is zsh: unquoted variables do not split into words. Use arrays.
- Keep Android-specific code in its own files, because iOS comes later.
- The user's model (`app/avatar/avatar.*`) must stay out of Git.
