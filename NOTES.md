# Luminate: technical notes

An Android app that records video of the user with their VRM character
over their head, following their face. No accounts, uploads or character shop.

## Layout
- `app/`: the real app. `camera/` = camera layer, `avatar/` = character layer,
  `tracking/` = face tracking, `recording/` = video recording, `characters/` =
  loading, storing and choosing characters.
- `app/look.gd`: the app's colours, icons (`icons/`, 24-unit line drawings) and button styles.
  Yellow marks what is on or chosen; red is only for recording and deleting. Pages are lists
  of `list_row.gd`. Deleting always takes two taps.
- `recorder_plugin/`: Java source of the Android recorder add-on. `build.sh`
  compiles it (no Gradle project of its own) into `app/addons/luminate_recorder/`.
- Characters are added through the app and copied to `user://characters/`. The CC BY sample in `app/sample/` is always available.
  A character's name is its file name, so renaming it renames the file. "No character" (`CharacterStore.NONE`)
  shows only the camera; hands are then tracked only for the hand sign and Show tracking.

## Build and run
    ./fetch_deps.sh                # once per checkout: GDMP and the tracking models
    ./phone.sh connect IP:PORT     # port from the Wireless debugging screen
    ./phone.sh app                 # build, install, launch, show the log
    ./phone.sh logs 10             # log of the running app, plus 10 s more
    ./phone.sh clip                # copy the newest recording to build/clips/
    ./check_clip.sh FILE           # its format, frame rate, gaps and sound timing

While working, run only the tests that touch the change. Before each install, all of them:
    ./phone.sh update              # test and build at once; installs, without opening
                                   # the app, only if both succeed
    ./test_all.sh [AT_ONCE]        # all desktop tests, 3 at a time unless told otherwise
`test_all.sh` writes logs and pictures to `build/test/` and reads its photos and
characters from `build/test_files/` (not in Git). `./fetch_test_files.sh` downloads them.

Desktop render check with a fake camera (writes a screenshot):
    ./test.sh synthetic /absolute/out.png [photo] [jawOpen=1 ...]
The character leaves when nobody is in the picture:
    ./test.sh nobody_test /absolute/photos /absolute/picture_without_people.jpg

Tracking loses and refinds a face:
    ./test.sh recover /absolute/photo.jpg

Arm poses (checks where the bones point, and writes a picture of each pose):
    ./test.sh arms_test /absolute/out.png [/absolute/a.vrm ...]

Hands behind the back, from the front, the side, behind and turned:
    ./test.sh behind_test /absolute/out.png [/absolute/a.vrm ...]

Eyebrows, wide eyes and a frown (scores as measured on photos, and a picture of each):
    ./test.sh faces_test /absolute/out.png [/absolute/a.vrm ...]

Leg poses, in the same way:
    ./test.sh legs_test /absolute/out.png [/absolute/a.vrm ...]

Recorder: its frame timing, and its shaders on a picture stored like Godot's:
    ./recorder_plugin/test.sh
Filming, photos, hand sign and clips, with a fake add-on:
    ./test.sh filming_test /absolute/out.png
Whether the hands are drawn over the user's (red marks in the picture):
    ./test.sh landing_test /absolute/out.png [/absolute/a.vrm ...]
Hand signs (needs fist, thumb_up, victory and pointing_up .jpg from
https://storage.googleapis.com/mediapipe-assets/ in one folder):
    ./test.sh hands_test /absolute/out.png /absolute/photos [/absolute/a.vrm ...]

The room's light on the character (writes a photo in four kinds of light):
    ./test.sh light_test /absolute/out.png /absolute/photo.png
How far the character's hand and head are from the user's on the shown picture, with
simulated tracking:
    ./test.sh delay_test

Eye direction, on each character and through both cameras (woman_hands.jpg is one of
MediaPipe's test photos):
    ./test.sh gaze_test /absolute/out.png /absolute/woman_hands.jpg [/absolute/a.vrm ...]

Shrugging, on photos whose shoulders are moved up, and on each character:
    ./test.sh shrug_test /absolute/out.png /absolute/photos [/absolute/a.vrm ...]

What tracking finds, drawn on photos (one picture each, out_0.png and so on):
    ./test.sh overlay_test /absolute/out.png /absolute/photo.jpg [more photos]

Arms that the body model cannot have right:
    ./test.sh arm_check_test

Controls (simulated touches, fake cameras):
    ./test.sh controls_test /absolute/out.png
A camera that goes silent, is slow, or gets stuck:
    ./test.sh camera_test

Characters (add, switch, rename, remove, none, unusable files):
    ./test.sh characters_test /absolute/out.png /absolute/a.vrm /absolute/b.vrm

## Setup
- Tried on one phone: Nothing Phone (2), Android 16, arm64.
- Godot 4.8 in `~/.local/opt/godot-4.8`, JDK 17 in `~/.local/opt/jdk-17`,
  Android SDK in `~/Android/Sdk`. Renderer: Compatibility (OpenGL).
- Also works on ARM Linux (arm64, Ubuntu 24.04): Godot and GDMP have ARM versions. Google's
  build tools are x86 only and run through qemu (`qemu-user-static`). On 4 cores without a
  graphics chip, 3 tests at a time hit their time limit; `./test_all.sh 1` passes in 290 s.

## Decisions and findings
- godot-vrm (MIT), copied from commit e15199f. Characters load at
  run time. Two workarounds in `vrm_loader.gd` make them match the build-time
  import: its extensions must be registered ahead of Godot's own (otherwise VRM
  1.0 models come out broken), and a bone reset for its issue 157.
- Loading runs on a thread. The first time a character is shown, the app still
  pauses (2.7 s measured with Seed-san), later about 0.5 s.
- `avatar/loading` in the settings is set while a character loads. If it is still
  set at launch, that character crashed the app, and the sample is used.
- On the phone, one press of the back button reaches `_notification` twice in the
  same frame. `main.gd` ignores the repeat.
- Godot opens and closes cameras by blocking, 0.5-0.7 s per flip, so
  `camera_view.gd` does it on a thread. Slowest frame during a flip is now 33 ms.
  Godot's own pause handling also touches the cameras, so a running switch is
  finished when the app loses focus and none starts until it has resumed.
- Reading the picture back for tracking with `get_image()` made the whole app wait
  for the graphics chip: about 30 ms, and 22 fps, once the phone had lowered its
  clock speeds. `image_reader.gd` uses the add-on's `TextureReader.java` (a pixel
  buffer and a fence) instead: 53-60 fps in the same state, identical pixels.
  Other platforms still use `get_image()`.
- The camera picture is shown whole, above the controls where there is room, with
  black around it (`picture_frame.gd`). Filling the screen instead would cut a
  fifth off its width, and arms and hands with it. The black also hides the parts
  of the character that a recording would not contain.
- The camera films at 1920x1080, or 1440x1080 in Wide, so its picture has as many pixels
  across as the screen and the video. It was 1280x720, enlarged by half. If the app draws
  fewer than 38 pictures a second for 8 seconds, `CameraView.judge()` asks for the old
  size until the app is closed, but never during a recording. How fast a phone is with the
  larger size has not been measured; the size and speed are in the log every second.
- `room_light.gd` measures the room's light twice a second from the tracking copy, 0.14 ms
  on the computer: brightness from the lighter fifth of the picture without glare, colour
  from the average without colourful things, both copied in part. Not from the face: that
  would darken the character for dark skin. `avatar_view.gd` tints the drawn layer with it,
  because some materials ignore Godot's lights. It can be switched off in More.
- Tracking still gets a copy of 640 pixels high. `camera.gdshader` averages for it, because
  a third of the size with plain filtering skips pixels, which is noise to the models.
- The Wide button asks for the whole 4:3 sensor in place of 16:9: a
  third more at the sides, nothing more above or below, and 1080x1440 videos. It is
  the widest possible: both cameras report a smallest zoom of 1.0, and Android does
  not offer the ultra-wide lens to the app. An open camera refuses a new format, so
  `_swap()` closes it first. Speed and a recording in wide are not checked yet.
- The statistics are no longer on screen, but still in the log every second:
  `./phone.sh logs 10`.
- Android does not know the .vrm type, so its picker shows all files and the app
  checks the chosen one itself.
- The character is drawn in a transparent SubViewport above the camera.
- Godot's Android camera gives separate, unrotated Y and CbCr planes; the
  shader converts, rotates and mirrors them.
- Godot names its temporary APK by the second, so parallel exports collide.
  `build.sh` takes a lock.
- The desktop render check once saved its picture but did not exit (1 run in 5,
  cause unknown). Run it under `timeout`.
- GDMP v0.6 (MIT) works with Godot 4.8 on Linux and on the phone. It logs one
  harmless error at startup ("MediaPipePacket already has member 'get'").
- GDMP's issue 78 reports crashes with live camera use on Pixels. We use the
  blocking `detect_video` on our own thread, not its async callback. No crash
  in a run of about a minute, though mostly with no face in view.
- Tracking gets the picture as shown (mirrored for the front camera), so
  MediaPipe's "left" is the character's left and positions match the screen.
- The avatar camera moves, not the character, to put its eyes over the user's.
  Up close it is drawn as tall as a person (`HEIGHT_CM`, eyes to ankles), or smaller
  if its eyes would be more than `EYE_GAP_CM` apart, as with big-headed characters.
  Going by the eyes alone drew a character whose eyes are 3.1 cm apart 2.3 times too
  large. Its measurements are in the log when it loads.
- The sample character has no real smile or raised-eyebrow shapes, so those two
  can only be judged with another model.
- The nudge is stored in centimetres at the user's face, so the character keeps
  its place on them at any distance. Nudge, size and camera are saved in
  `user://settings.cfg`.
- Full-body shots have a nudge of their own (`nudge_whole`), because a small drag from
  far away is many centimetres. The character's eyes always stay inside the picture.
- Recenter shows over the picture, outside the video, once the character is moved or resized.
  It clears the size and the nudge in use, up close or full-body, not the other one.
- A slider sends no signal when it is set to the value it already has, so a saved
  size equal to the smallest one was ignored at launch. `main.gd` now sets it directly.
- `app` uses Godot's Gradle build, which add-ons need; `build.sh` installs the
  template into `app/android/` on first use. Minimum Android version is 10.
- Camera and character are drawn in one SubViewport, the "stage", at full screen
  resolution. The controls are outside it, so they are not in the video. Only
  the camera picture's area of the stage is recorded.
- The recorder draws the stage's OpenGL texture straight into MediaRecorder's
  surface from a second, shared EGL context: no copy through the CPU. It relies
  on the Compatibility renderer, with scripts on the render thread.
- Recording needs the microphone permission; without it, it does not start. It is asked
  for before the countdown.
- `camera_view.gd` opens the camera again after 3 s without a picture, and keeps trying
  every 3 s if it does not open. Android can restart its camera service without a word.
- `screen_panel.gd` is the base of the full-screen pages (characters, More, clips).
- `test.sh` gives each test its own data folder (`XDG_DATA_HOME`), so tests can run side by
  side and never touch the desktop app's settings. Checked: those files did not change.
- Test windows take the focus from other programs. `test.sh` therefore uses a hidden
  display when Xvfb is installed, and the second monitor otherwise. Same software
  renderer, same results, and about as fast. All tests with the build: 156 s, with the software
  renderer held to 2 threads so the computer stays usable; one by one, the tests alone took 118 s
  at full speed. `xvfb-run` does not work in WSL here:
  `/tmp/.X11-unix` is read-only, so `test.sh` starts Xvfb itself.
- Back while recording ends the recording; Back again closes the app once the file is
  written. Godot kills the process on quit, so quitting earlier would lose the video.
- `video_recorder.gd` refuses a new recording while the last one is `saving`: the late
  "finished" of the old one would otherwise end the new one without stopping it.
- A camera switch can hang for ever in Godot when Android's camera service restarts.
  Leaving the app waits 1.5 s for it at most, and a message says so after 10 s.
- `hand_sign.gd` adds up finger bends. On MediaPipe's photos straight fingers bend 27-47
  degrees and bent ones 163-271; the limits are 60 and 110.
- `Gallery.java` lists only what this installation of the app made; Android shows no
  more without extra permissions. Older clips stay in the phone's gallery.

## Picture held back
- `camera_view.gd` shows each picture 170 ms (`HOLD_MS`) after it came, because its tracking
  results take about that long. Tracking gets it at once. The character is posed for the
  picture on screen, not for the newest result: `avatar_view.gd` keeps the last heads and
  aims between the two nearest, `body_pose.gd` does so with the wrists.
- In `delay_test`, hands are within 6 ms of the shown picture on average, also in flicks. They
  were 91-127 ms late in normal moves, and about 170 in flicks. The user
  said it works really well on the phone.
- Torso, elbows, legs and fingers still use the newest result. By estimate, their results and
  smoothing take about as long as the picture is held.
- The recorder subtracts the same time from each frame's time, so that the picture fits the
  sound. The live picture is that much later than a mirror, and a photo shows what was on screen.
- Waiting pictures are 8 viewports as large as the picture, about 66 MB of graphics memory.
- "done after" in the log is how old each picture was when its result was ready. If that is
  mostly above 170 plus 100 for hands, hold longer; if far below, less will do.

## Eye direction
- `gaze.gd` makes one direction for both eyes out of MediaPipe's eight look scores. It turns
  eye bones (`LeftEye`, `RightEye`), or `expressions.gd` uses the look expressions. Characters
  with neither, or that look by moving a texture, keep their eyes still.
- MediaPipe's "left" is the character's left here too, in both cameras' pictures. Checked on a
  photo of someone whose head points one way and whose eyes point the other.
- `VrmLoader.eye_limits()` reads how far eye bones may turn from the file itself: for VRM 1.0,
  godot-vrm stores the angle times input/180, and the outer limit for both eyes.
- A full glance uses the character's whole range. VRM's own scale expects 90 degrees for
  that, which hardly moves the eyes of a character that is filmed.
- Scores up to 0.12 count as straight ahead. Closed eyes keep their direction, because
  the scores then say "down". The effect fades from 120 to 250 cm: on a photo made smaller,
  the scores tremble little to 1.5 m, 4 times as much at 2 m and 12 times at 5 m.
- It takes under 0.01 ms a frame on the computer.

## Shrugging
- `BodyTracker.Body.neck` is how far the ears are above the shoulders, in shoulder widths.
  `shrug.gd` compares it with the user's relaxed posture, which it learns while filming, and
  `body_pose.gd` turns the shoulder bones. Characters without those bones do not shrug.
- The body model understates a shrug: on photos with raised shoulders it moved them about 80%
  of the way at full height and a third up close. So the character's shrug is a
  strength from 0 to 1, and is weaker up close (0.6 for 5 cm). The larger pose model was
  not clearly better, and took 1.5 times as long.
- It is off while the head looks down more than 25 degrees or the body is turned far, because
  both change that distance too. Raising one shoulder still only leans the torso.

## Body tracking
- `body_tracker.gd` runs MediaPipe's pose lite model (5.8 MB, Apache 2.0) on its
  own thread, at most every 45 ms, or 25 while an arm moves fast. It shares `image_worker.gd`
  with face tracking.
- `body_pose.gd` turns the torso from the line between the shoulders, and copies
  the directions of the upper arms and forearms. `_land()` then bends each arm so that
  the middle knuckle is drawn over the user's (the wrist, while no hand is found),
  because copied angles alone missed by 4-28 cm, differently for each character. It
  keeps the copied depth and elbow side. Arms that are too short stretch towards the
  hand. A nudge under 25 cm leaves the hands on the user's: one of 17 cm had moved
  them too, which the user saw as too high. From 45 cm the hands go along.
- An arm part counts only if its joints are inside the picture and the model is
  sure of them. Otherwise it relaxes: the model also guesses hidden joints.
- The body model gives no reliable roll of the forearm, so until the hand itself is
  found, a raised hand turns its palm to the camera. Leaning forwards is not tracked.
- Moving hands: the hand model loses a hand that is blurred, and the character's hand then
  stood still for up to 0.35 s. `body_pose.gd` now moves the last found hand along with the
  body model's wrist, compared at the time of the hand's picture. Also: hands are looked for
  every 50 ms instead of 80 while one moves fast, and smoothing is faster when far off. Catching
  up faster at small distances too made arms jerk (`landing_test`).
- Hands glide to their goal with momentum, because following each result at once looked like
  snapping. Gliding arrives 0.1 s late, so the goal is where the hand is on the picture 0.1 s
  after the one shown. The body model has mostly seen that picture already (see "Picture held
  back"). If not, the hand's speed over the last 0.1 s tells, at most 0.12 picture widths ahead
  and less while it slows down.
- The palm's direction used to place an arm is averaged over frames. The arm decides the
  palm again, and a nearly straight arm shook between two poses.
- `hand_tracker.gd` runs MediaPipe's hand model (7.8 MB, Apache 2.0) at most every
  80 ms, and only while a shoulder or forearm is in view. Its "Left" means a hand that looks
  like the left hand of the person in the picture, the same as the body model.
- Up close the elbow is often outside the picture, and its arm used to be ignored. Now
  `BodyPose.reach()` works the arm out from the shoulder and wrist, or from the shoulder
  and a hand that the hand model found, with a person's arm lengths. On a photo it was
  22 and 6 degrees from the body model's upper arm and forearm. Its depth is a guess:
  the hand is 20 cm in front of the shoulder where the arm is long enough. A lost arm
  keeps its pose for 0.5 s.
- `body_pose.gd` gives each hand to the nearest wrist; `hand_pose.gd` turns the
  hand and copies the fingers as bend angles, limited to what a hand can do. A
  lost hand is held for 0.35 s, then relaxes. Half of the hand's roll goes to the
  forearm.
- Measured on the phone with a stock photo of a person fed to all three trackers:
  app about 54 fps, face 27, body 14 and hands 9-10 times a second.
- Hands come closer: the body model hardly sees that, and the character used to be drawn through
  a 25 degree lens, which flattens it anyway. Now `HandTracker.Hand.metre` gives the distance
  from the hand's size, about a fifth wrong on photos, so it fades out for users 90 to 150 cm
  away. And the character is seen from the user's own distance, 45 cm at least, with the lens
  centred on the camera picture. A hand 30 cm nearer grows 1.7 times, like the user's (1.8);
  before, not at all. Arms that are too short come as close as they can over the user's hand.
- Hands behind the back: the body model is sure of such wrists and puts them in front, so its
  depth does not help. `body_pose.gd` goes by a hand that was looked for in vain 4 times, about
  0.4 s, on an arm that looks like it: wrist at the edge of the trunk, elbow outside it, short
  forearm, and the other wrist not across the chest. The limits come from Auckland Museum
  portraits on Wikimedia Commons: all 13 were recognised, mirrored too, and none of 11 photos
  of other poses. Without the waist in the picture it is often missed, and the arm hangs.
- The hand then goes to a fixed place behind the waist, round the side of the body, in about
  0.8 s in all; back in about 0.5 s, once it was found twice in a row. Likely mistake:
  something held in front that hides the hand, with the elbow at the side.
- The first version was wonky on the phone, and both hands went to the same one. Moving photos
  through the real models showed why: the hand model finds a fast hand twice, the body model puts
  a hidden wrist on the hand it can see, and one such result ended the pose. Now a hand found
  twice counts once (`_is_twice()`), a wrist on the other arm's hand is not believed
  (`_is_on_other()`), and the pose only ends as above or after 0.6 s of an arm that does not look
  like it. With one hand behind and a pasted-in one waving, switches in 8.5 s went from at most
  18 to 4, and hands on one spot from at most 35% of the time to 0, but 14% in one of 12 cases.
- Eyebrows (`brows.gd`): the scores at rest differ from person to person, `browDown` from 0 to 0.78
  on photos. So the height is measured from the user's own rest, learned in the first second
  of a face and corrected slowly after. Moving the eyebrows in those photos up and down moved the
  scores clearly, but the left and right ones together: no single raised eyebrow.
- Wide eyes, a frown and showing the lower teeth (`expressions.gd`) are weaker scores, so they only
  count from above what any face at rest had, and wide eyes, a frown and the eyebrows fade with
  distance, like the eye direction. Not used: `eyeSquint` and `mouthPress`, as high at rest, and
  `noseSneer` and `cheekPuff`, always about 0.
- VRM has no standard expressions for these, so shapes are found by name (`PARTS`). A character
  without one does not show it: the sample character can only lower its eyebrows. The log's
  "character expressions" line says what was found: `brows`, `browsDown`, `wide`, `frown`.
- Hands are looked for every 80 ms, but only every 250 while no wrist is in the picture and no hand
  was found for a second (`HandTracker.set_pace()`). Before, a shoulder was enough for 7-11
  times a second, at 20-41 ms each on the phone.
- Nobody there: after 1 s without a face or a visible part of a body the character fades out, and is
  then not drawn at all. It comes back in its new place, with the picture that shows the user.
  Only results count, so a stalled camera or a flip does not hide it. A character that was
  just chosen, also at the start, shows itself for 3 s. A close cat counts as a body; food,
  objects and a room of pets did not.
- `leg_pose.gd` turns the hips, thighs, shins and feet in the same way. With both
  ankles in view, the character is also made as tall as the user (eyes to ankles)
  so that its feet land on theirs; otherwise its size comes from the face. The
  back bends forwards only then too, because the hips must be in view.
- Face tracking fails when the eyes are less than about 50 pixels apart in the
  360x640 picture, a step or two back. So `FaceTracker.aim()` searches only 65 cm
  around the head that the body tracker found, which works down to about 9 pixels.
  From that far, both eyes blink together: judged separately, they gave winks.
- Legs blend slowly (3 per second) within 3 degrees of their goal and fast (14)
  beyond 15, `BodyPose.pace()`. In `legs_test` that halves the wobble of a still leg
  while a kick still arrives in 0.25 s. Arms and torso keep their fixed speeds.
- Without a face, the body places and turns the head, with a neutral expression.
- Measured on the phone with a full-body stock photo fed to every tracker: app
  59-60 fps, face 24-30, body 15 and hands 10 times a second.

- More > Show tracking draws MediaPipe's landmarks over the character (`tracking_overlay.gd`), each
  result on the picture it came from: face white, body yellow and fainter where the model only
  guesses, the person's left hand cyan and right hand pink. It is outside the video, like the controls.
  The trackers collect landmarks only while it is on (`ImageWorker.keep_points`).

- More > Body tracking switches between MediaPipe's lite, full and heavy pose models (6, 9 and 31 MB, all in
  the app). `ImageWorker` opens the new one on its thread. The face and hand models have one size. The log
  names the one in use, with its time. Results later than `CameraView.HOLD_MS` make the character lag.

- Its table shows each model's speed, how often it lost what it followed since it was switched on, the body
  model's visibility of the wrists, and the hand model's certainty about left or right. MediaPipe gives no
  other score for a hand, and none for a face. A line is red while there is nothing.
- `arm_check.gd` keeps the body model's worst mistakes off the character: an upper arm or forearm under 10 cm, or a
  wrist that jumps over 0.3 picture widths until 4 results in a row agree. The last good arm stands in for 0.4 s,
  then the arm is lost, except its shoulder, so that it can still reach for a found hand. The landmarks on
  screen stay as MediaPipe gave them, and the table says HELD BACK. Measured on 3 s of moving, blurred test
  photos: jumps fell from 18 to 2 (lite) and 16 to 3 (full), none in plain view was held back. It does not make a
  pose right that the model has wrong all along.
- Body models with the arms over the face, on those pictures: lite lost the body in 27 of 90, full in none, heavy in 26.
  On the ARM computer they take 21, 31 and 119 ms.
- MediaPipe's cut-offs stay at 0.5. For hands, 0.2 to 0.5 changed at most 2 of 30 pictures. For the body, 0.3
  changed nothing, and 0.7 made full lose it in 33 of 45.

## Not done or not checked yet
- Whether `ArmCheck` ever holds back an arm behind the back, which the model may see as very short.
- Speed and steadiness of the full and heavy body models on the phone.
- On the phone: whether the camera opens after it was refused and then allowed in Settings, and
  whether the first recording after the microphone question says "Luminate is not on screen."
- Hands that come closer, by a real person: how steady their distance is.
- Shrugging by a real person: whether nodding or leaning forwards sets it off.
- Eye direction on the phone, and with a VRM 1.0 character that has eye bones.
- Speech and Flip in a real recording, the Android side of photos and of the clips page,
  and full-body shots of a moving person.
- In Wide, the front camera sometimes gives 19-23 fps in place of 30. The log's
  "gaps" (shortest, usual, longest ms between pictures) were about 50 in the middle, second after
  second, so the camera sends 20 and none are lost here. Probably Android exposes longer in dim
  light: Godot's camera sets no lowest frame rate. Not yet compared with bright light.
- Eyebrows, wide eyes, a frown, hands behind the back, leaving the picture and the rarer search for
  hands: the build with them "looks great" on the phone (28 December). Nothing was measured there,
  and which of them were tried is not known.
- Picture held back, on the phone: speed, memory, and sound against picture in a recording.
- Erasing the user, so that nothing of them shows around the character. A throwaway test only:
  Google's selfie segmenter (0.25 MB) through GDMP's `MediaPipeImageSegmenter` takes 8 ms on the
  ARM computer. Its speed beside the other three models on the phone is not measured. GDMP
  names the arguments of `segment_video` wrongly; they are image, time in ms, region, rotation.
- Ideas: a shadow on the floor, replace the background, set
  expressions, an app icon, first-run help, a smaller app (118 MB), iOS.
