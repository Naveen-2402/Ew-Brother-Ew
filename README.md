# Ew Brother Ew

A personal Android app that counts the Instagram Reels and YouTube Shorts you scroll, makes you stop for a few seconds every N reels, and keeps your tasks and habits next to the count. Everything stays on the phone: the app has no internet permission.

Android only (minSdk 26, targetSdk 36, so Android 8 and newer). Works on any Android phone; the Setup screen detects the phone maker and only shows the extra steps that phone needs (Xiaomi/Redmi/POCO, Samsung, Oppo/Realme/OnePlus, Vivo/iQOO, Huawei/Honor). Mainly tested on a Xiaomi phone with HyperOS.

## What it does

| Area | What you get |
|---|---|
| Reel counter | Counts Reels and Shorts as you swipe forward (scrolling back doesn't count again). On Today the count stands on a sky that follows the time of day; clouds, rain and then lightning gather as you near your limit. Swipe the picture to the side for another view: the village on its meadow, by a lake, or out on the water with the brain in a rowboat. Shows a floating counter over Instagram and YouTube: a ring that fills toward your daily limit, the count, and a pop on every new reel. Tap it for the Reels/Shorts split, reels until the next pause and how many are left today. |
| Pause | A calm full-screen countdown every N reels, a moon filling up over a sleeping village by the water (separate N for Instagram and YouTube), with a random message and your top task. Leaving mid-pause doesn't skip it: the rest comes back when you return. |
| Daily limit | Optional hard limit for Reels and Shorts together. **Block reels at the limit** on: the Reels and Shorts feeds are blocked (messages and normal videos still work). Off: a 30-second pause after every reel over the limit. **Earn reels by focusing** (off by default) adds 5, 10 or 20 reels to that day's limit for each focus session you finish. |
| Focus mode | Blocks chosen apps during a time window, with an "Allow 10 minutes" escape. Re-checked every 15 seconds, so it also catches the window starting while you're already in the app. |
| Focus timer | Drag the moon across a drawn night sky to pick 5 to 120 minutes (or tap 25, 45, 60, 90) and start, with a task if you like. While you focus, the moon crosses the sky and a small village library lights up window by window; when you finish, the sun comes up. Breaks of 5, 10 or 15 minutes, a long one after every 4 sessions, and an option to start breaks and sessions by themselves. It runs with the app closed: a notification counts down and a soft bell rings at the end. Giving up needs a long hold; the minutes you did still count. **Block apps while focusing** (off by default) keeps Instagram, YouTube and your Focus mode apps closed until the end. Start it from Today, the **Focus** Quick Settings tile or a long press on the app icon. |
| Library and treats | Every focus session writes a book, one page a minute; you can watch the page being written while you focus. Finished books stand on the shelves of a drawn village library, a week to a shelf; a session you gave up stays an unbound, unfinished one. Tap a book to open it. New rooms open as your collection grows (10, 30, 75 and 150 books), each with its own tiles, light and little readers, and the light follows the time of day. Finished sessions earn a point for every 5 minutes and habit milestones 20; spend them on **your own treats** ("Tea and murukku, 15 points"), each a sweet jar that fills up as you get closer. |
| Tonight | The real sky over your city, from a picture on Today: stars, planets, the Moon in its true shape and the constellations with their names. Point the phone at the sky and the picture turns with it, or drag with a finger; pinch to look closer, tap a light to learn its story, where it stands and when it sets. Each night it names one thing worth a look, such as the Moon beside Jupiter or shooting stars, and reminds you at the right time if you like. Mark what you saw for real; its name turns gold. **Time travel** shows the sky of any night from 1900 to 2050. By day it shows the coming evening. Two looks in Settings > Appearance: the sky over the village, or an old gold star map. Worked out on the phone, without internet. It asks once for your approximate location, which stays on the phone; say no and pick your city from a list. |
| Last time | When did you last service the scooter, change the toothbrush, see the dentist? Each thing is a jar of fireflies that slowly goes dark, or an hourglass. The app learns your usual gap, tells you when it is time again and keeps a note. Also for things that run out, such as a passport. |
| Letters | Write to yourself, seal it and let it go. It comes back on the day you pick, or on a surprise day, as a bottle on the beach or at the village post office. It can ask you then whether you were right. |
| Tasks | The page is a picture. Every task is a paper boat that sails off to the horizon when you tick it; or pick a night train (one stop closer to the village per task) or a washing line (the cloth is taken down and folded) in Settings > Appearance. **+ New** opens the full form; an optional **description** and **link** (paste button; tap the link chip in the list to copy it), top 3 stars, repeat daily, **Schedule for later** (pick a day from tomorrow on: the task waits under "Scheduled" and joins the list on that day), reminders (Off, Once at a date and time, or Repeat every 15 min to 12 h or a custom gap from one time to another until it's ticked, with a Done button on the notification), swipe right to finish, swipe left to delete, drag to reorder. Tasks open a week or more get a card on Today, "N tasks waiting a week+": review them one by one (Today, Later, Drop with Undo, or Not now). Every task has an amber line with icons: its reminder, the day it starts, a daily task's run ("Daily · 5 in a row") or how long it has been open (an hourglass after a week), and the time you focused on it; done ones show when. |
| Habits | The page is one garden: every habit has its own bed in the lawn, with its plant beside it: a flower, a little tree or a pineapple with a face (pick one when you make the habit, or leave it to chance). It grows and opens with every tick of the day, gets bigger with your streak, and sleeps under a glass bell while the habit is paused; tap a plant for its history. One tap to tick today, or several times a day (e.g. 8 glasses of water: each tap adds one, done at 8 whenever you do them). Pick its days (S M T W T F S, every day by default): on other days it rests, hidden from Today, the widget and reminders, and the streak doesn't break. Reminders: off, once, or every 15 min to 3 h (or a custom 15-720 minutes) within a time range; range reminders stay quiet when you're on track and stop once it's done. 7-day strip, streaks, this week's ring ("2 more this week") and how many times it was ever done, and a history sheet per habit (current and best streak, last 30 days, total, 5-week calendar). **Pause** a habit for a trip or a sick day, until you resume or for set dates (both days included): paused days count like rest days, so the streak holds, but a missed day that isn't paused still breaks it (no grace days). Today shows "This week: 18 of 24". Write **why it matters to you** (up to 80 characters): it shows on the habit, on its history sheet and in its reminder. |
| Feel | Ticks pop, the check draws itself in and streak numbers roll. When every habit due today is done, a once-a-day moment (burst, double buzz, the mascot jumps). Milestone cards, once each: streaks of 7, 21, 30, 50, 100, 200 and 365 days, and 50, 100, 250 and 500 times done. A top 3 task gets a burst, and finishing a task shows a line that fits it (an old one, the last one, a daily one, early or late). The mascot on Today changes face with the day (sleepy, calm, happy, cheering, worried, ew), blinks, nods when you tick something and says a short line; tap it for another. The brain on Today now shows the whole day: reels pull it down, habits and top tasks lift it. Turn the bursts and cards off with **Celebrations** in Settings; phones with animations turned off get no motion. No emojis anywhere, only icons. |
| Today's lower half | Your top 3 tasks, habits and alerts live in one picture that goes down to the edge of the screen. Under the lake: tasks are bubbles that burst when done, habits are jellyfish that light up, and a bell sleeps on the lake floor until an alert is set. Or pick a wood with signposts, paper lanterns and an owl, or northern lights over glass cards, in Settings > Appearance. |
| Day and night | The drawn pages follow the clock: sunrise, day, sunset, stars and a moon. Or switch that off in Settings > Appearance and keep them always at day or always at night. |
| Alerts | On Today, + New: ring once at a date and time for a task, a habit or anything you type. Each alert rings with its own moving picture (lighthouse, rooster at sunrise, owl or sky lanterns): random, or pick one. Skipped if that task or habit is already done by then. Rings like an alarm clock, with its own alert sound at alarm volume (also in silent mode; music pauses and comes back after), until you tap Done (ticks it), Snooze 10 min or Dismiss. The power button only silences it: the alert stays and rings again after 10 minutes unless you answer it. Nothing else stops the sound: not the volume keys, Back, Home, other apps or swiping the notification away. If nobody answers for 10 minutes it snoozes itself and rings again, so an alert is never lost. Over the lock screen it shows full screen with the time, its picture and big buttons; unlocking the phone while it rings opens that screen too. If the phone was off or the app was stopped, a missed alert rings as soon as it can. |
| Stats and history | 7 / 30 / 90 days, 1 year or any custom range. Look at reels (both apps or one), screen time, habits, tasks or focus time. Totals, daily average, change against the previous period, best and worst day, and a day-by-day list. The days stand as mountains by a lake, each exactly as high as its number (long ranges week by week): tap one, or move a finger across, for the exact number, and tap its sign or any day in the list for the full details. |
| Play | Brain games to reach for instead of the feed. **Endless puzzles** with numbered levels, 3 stars per level and a level picker: **Ice Slide** (slide on ice and stop on the flag; snow from level 8, holes from 20, arrows from 35, cracked ice from 50), **Jugs** (measure an exact amount with fill, empty and pour; a third jug from 15, "share" levels with no tap from 20), **Towers** (logic grid: place towers so each edge sees the right number; 4x4 up to 6x6, always exactly one answer, notes mode), **Make the Number** (combine every number with + − × ÷ to hit the target; from level 5 + and − alone never work) and **Twin Walkers** (one swipe moves two orbs, the lower one mirrored; walls hold one back; bigger boards from level 21, pits from 40, upside-down boards from 70). Every level comes from a fixed seed (level N is always the same puzzle) and is checked by a solver. **Math Sprint** (60 seconds of mental maths per level; reach the target to pass, each level starts harder) and **What comes next** (5 number series per level, 3 right to pass; new pattern kinds and bigger numbers as you go) have endless levels and stars too. **Think different**: 50 riddles with hints. Progress is kept on the phone. The puzzles are drawn scenes: a lantern on a frozen lake under the aurora, a potion shop with pouring liquid, a town whose windows light up when it is solved, a forge that fuses glowing numbers, and a fire spirit with its moon reflection. Math Sprint burns a fuse down to a rocket, What comes next draws constellations, and the riddles are letters with a wax seal. The tab itself is a village at night, and every star you earn lights a window. Games have sounds, with an on/off switch in the games and in Settings. |
| Home-screen widgets | Two to choose from (or use both), with the same contents: **Night garden** and **Moonlit lake**. A village at night. Reels today are a moon that fills up toward your daily limit and turns amber, then red, as you get close. Habits are plants in two columns that bloom when done (tap to tick or untick; a multi-count habit like water shows its count on the plant, with **−** and **+** on the large size), and the village lights up with them. Then your top tasks (tap to tick, tap a crossed-out one to untick; starred ones marked), titles that open the Habits and Tasks tabs, and a **+** that opens the New task form; habits and tasks stand in the night garden below the village. In the moonlit lake the village is mirrored in the water with the lights of its windows, and habits are windows that light up instead of plants. Resize it: 4x3 shows everything (on Android 12 and newer its habits and tasks scroll, so all of them are there), 4x2 the moon, 2 tasks, 2 habits and +, 2x2 just the moon. |
| Extras | Quick Settings tile and status notification with pause/resume (both ask you to unlock first when the phone is locked), morning top 3, evening habit check, Sunday summary, backup and restore to a file. |
| Notifications | **Designed notifications** (on by default): cards in the app's colours. Habit reminders show a ring, your why, the last 7 days as dots, the streak, with Done or +1. Task reminders have a haldi stripe, the description and how long it has been open, with Done and **Copy link**. The buttons also work on the pop-up and the lock screen. The morning top 3 (sunrise card) and the evening habit check (night card) have rows you tap to tick. The Sunday summary shows a 7-day bar chart of reels and opens **Your week**. A ringing alert is coloured all over. Turn it off in Settings > Reminders for plain text notifications. |
| Your week | Opened from the Sunday summary: drawn pages to swipe through. How the week went and its best day at sunset, a paper lantern for each finished task (against last week), the plants of your habits with ticks, consistency and best streak, and the reels as mountains against last week. On the last page, at sunrise, pick a **focus habit** for next week; it sits on top of Today's habits with its ring. On Mondays Today says "Keep the run going" after a good week or "New week, clean slate", and on the 1st "New month, clean slate". |

## How it works

- **Counting** runs in an Android accessibility service (`EwAccessibilityService`). It watches scroll events from Instagram and YouTube only, and counts a reel when the feed's page index moves forward. YouTube sends a scroll event when Shorts opens but usually none for later swipes, so while YouTube is in front (screen on) the service also checks every 0.7 s which Short fills the Shorts pager (`reel_recycler`) and counts when it changes. Both ways run side by side; when both see the same swipe within a second, it's counted once. Settings > Detection check has a live log showing every app switch, the "What is your goal?" screen and how each Short was counted. All detection rules are in one file, `detect/DetectionRules.kt`.
- **Overlays** (pause, limit, focus gate, bubble) are drawn by that service as accessibility overlays, so the app doesn't need the "display over other apps" permission.
- **Data** is one SQLite database (`focuspal.db`). The Kotlin side creates and migrates the schema (`data/EwDatabase.kt`), because counting can start after a reboot before the Flutter UI is opened. Flutter reads and writes the same file through `sqflite`.
- **Day boundary**: a day starts at 4 AM by default; pick 12 AM to 5 AM in Settings > Reminders. Tasks, habits, the reel count and the widget all switch at that hour. A new hour applies the moment it doesn't change which day it is, and moving the phone's clock forward doesn't start a new day early, so neither can reset today's count.
- **UI**: Flutter with `provider` view models, MVVM style. Notifications, the widget, the tile, backups and screen time use Android framework APIs directly, not Flutter plugins.

## Project layout

```
ew_brother_ew/
  lib/
    core/        logical day, formatting, native bridge (method channel "ew/native")
    data/        repositories (settings, reels, tasks, habits, focus, treats, usage, history)
    domain/      models and the daily score
    ui/          app shell, theme, shared widgets, one folder per screen
  shaders/       GPU shaders: sky and water of the focus timer, rooms of the library
  android/app/src/main/kotlin/com/ewbrother/app/
    data/        database schema and migrations, Store (native DB access)
    detect/      reel detection rules and detector
    service/     accessibility service
    art/         the village at night, moon and the alert pictures, drawn in code
    overlay/     pause screen and bubble
    notify/      notifications, alarms, focus timer, boot and action receivers
    widget/ tile/ usage/
  test/          unit tests for day logic, score, date helpers, games and puzzles (levels 1-300)
SandBox/BUILD_ON_EC2.md  exact build commands, then a full uninstall of the build tools
SandBox/verify.sh        one-shot check on EC2: versions, secrets, analyze, test, build, APK
```

## Build

The app is built on a temporary Ubuntu EC2 machine, not on the PC. Follow `BUILD_ON_EC2.md`: it installs Flutter 3.47.9 and the Android SDK, builds the signed release APK, and at the end removes everything it installed.

Short version, once the machine is set up:

```bash
source ~/ew-env.sh && cd ~/ew_brother_ew
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64
```

Pinned versions: Flutter 3.47.9 (Dart 3.13.7), AGP 9.1.0, Gradle 9.3.1, Kotlin 2.4.0, compileSdk 36. Packages: `provider`, `sqflite`.

## Install on the phone

1. Play Protect blocks sideloaded apps that use accessibility. In Play Store: profile picture, **Play Protect**, settings, turn off **Scan apps with Play Protect**. Install the APK, then turn scanning back on.
2. Open the app, go to **Settings > Setup and permissions**, and turn on each item:
   - Accessibility service. If the switch is greyed out: App info, ⋮ menu, **Allow restricted settings**, then try again.
   - Usage access.
   - Notifications.
   - Battery: pick the unrestricted option (recommended). Xiaomi calls the two choices **No restrictions** / **Battery saver**; stock Android, Samsung and most others call them **Unrestricted** / **Optimized** (App info > Battery).
   - **Phone extras**, only on phones that add their own background limits: Autostart (Xiaomi, Oppo/Realme/OnePlus, Vivo, Huawei/Honor), Lock screen and pop-ups (Xiaomi: "Show on Lock screen" and "Display pop-up windows while running in the background", so alerts still open full screen when HyperOS turns full screen notifications off), Never sleeping apps (Samsung), lock the app in Recents. Pixel, Motorola, Nokia and other stock Android phones need nothing extra.
   - Alerts over the lock screen: on Android 14 and newer, if the Alerts section on Today shows **Allow full screen** (only while an alert is due within a day), tap it and turn on full screen notifications. Without it, alerts still ring as a banner. Some phones (HyperOS) turn it off by themselves. The Alerts section also shows a row when notifications, alarms (Android 12) or alarm volume are off; tap it to fix.
   The buttons stay after a step is done, so you can go back and change or turn things off.
3. Open Reels and swipe a few. The bubble should count up.

New builds signed with the same key install as updates and keep your data. A release build without `android/key.properties` stops with an error instead of quietly using a different key.

## If counting stops after an Instagram or YouTube update

Open **Settings > Detection check**, swipe a few reels, and tap **Count this** on the row for the reel feed. That adds the feed's ID without a rebuild. If that doesn't help, the IDs in `detect/DetectionRules.kt` need updating.

## Signing key

The release key (`ewbrother-release.jks`) and its passwords (`key.properties`) are **not** in this repository, and must never be committed (see `.gitignore`). Keep them in a password manager or an encrypted archive. Without them, you can't install an update over the existing app; you'd have to uninstall, which deletes app data, so export a backup first.

## Backups

**Settings > Backup > Export** saves the whole database to a file you choose. **Restore** replaces everything with that file. Backups from older app versions are upgraded automatically. A restore checks the file first (version, integrity, size up to 200 MB) and keeps your current data if the backup can't be opened. Nothing is copied off the phone automatically: cloud backup and phone-to-phone transfer are both turned off.
