<h1 align="center">Streak Goals</h1>

<p align="center">
  <strong>An Android habit tracker built to get you past day two.</strong><br>
  Daily goals, GitHub-style greens, streak freezes, and reminders that don't let you off easy.
</p>

<p align="center">
  A fork of <a href="https://github.com/InlitX/streak"><strong>Streak</strong></a> by <a href="https://github.com/InlitX">InlitX</a>, built with <strong>Flutter</strong> and native <strong>Kotlin/Glance</strong> home screen widgets.
</p>

<div align="center">

![Last Commit](https://img.shields.io/github/last-commit/sasly2048/streak-goals)
![License](https://img.shields.io/badge/License-GPL--3.0--only-informational.svg)
![Platform](https://img.shields.io/badge/Platform-Android%209%2B-3DDC84?logo=android&logoColor=white)
![Flutter](https://img.shields.io/badge/Flutter-3.41.9-02569B?logo=flutter)

</div>

> **Based on Streak by InlitX.** The app, its design, focus timer, to-dos, statistics, room and the original widgets are InlitX's work. This fork adds the goals layer described below. See [Credits](#credits).

<p align="center">
  <img src="screenshots/goals/today.png" width="24%" alt="Today screen with the daily goals" />
  <img src="screenshots/goals/films.png" width="24%" alt="Letterboxd Top 500 poster grid" />
  <img src="screenshots/goals/focus.png" width="24%" alt="Focus timer set to 25 minutes" />
  <img src="screenshots/goals/stats.png" width="24%" alt="Statistics screen" />
</p>
<p align="center">
  <img src="screenshots/goals/goals.png" width="38%" alt="Goals tab with the year grid and Letterboxd progress" />
  <img src="screenshots/goals/widget.png" width="56%" alt="Week widget on the home screen" />
</p>

---

## Overview

Most habit apps are easy to abandon on day two. Streak Goals keeps the interface that makes Streak pleasant to use and adds reasons to come back: a small daily core, freezes for the odd bad day, and notifications that name exactly what is left.

It starts with my own six goals. Edit them, remove them, or add yours.

| Goal | Target | Counts towards a perfect day |
| --- | --- | --- |
| Read | 10 pages a day | Yes |
| Coding | 1 problem a day | Yes |
| Gym | Daily | Yes |
| Productive time | One 25-minute focus session a day | Yes |
| Films | 2 a week | No |
| YouTube upload | 1 a week | No |

## What this fork adds

- **Goals tab:** a year grid in GitHub greens, where darker means more of that day was done.
- **Perfect days:** confetti when the last daily goal lands. Weekly goals never block it.
- **Nudges:** a plan at 8 am, a push at 8 pm and a last call at 10:30 pm, plus film and upload reminders. They stop once the day is done.
- **Freezes:** start with one, earn another every seven days, hold up to three. A freeze covers one missed day.
- **Optional account:** back up to a Supabase project that you own.
- **Widgets:** rows fill the week widget and scroll by swiping, and totals count daily goals only.

## Extra features: connectors

I added these two for my own use, because films and videos are goals too. They are extras: the habit tracker works without connecting either one.

- 🍿 **Letterboxd:** reads your public diary feed, and an export ZIP brings in older history. It also has a dated plan for finishing seven film lists, the Letterboxd Top 500 among them, with posters, search, progress per list, and a pick for what to watch next.
- 🎬 **YouTube:** reads your public channel page for subscribers and uploads, and shows progress to the next milestone.

🔌 **Want another one?** Fork the project and add your own. The existing connectors are in [`goal_sync.dart`](lib/features/goals/goal_sync.dart), which is a good starting point, and pull requests are welcome.

## Technology stack

| Layer | Choice |
| --- | --- |
| App | Flutter 3.41.9, Dart, Provider |
| Storage | Hive CE, on the device |
| Widgets | Kotlin, Jetpack Glance, `home_widget` |
| Connectors (optional) | Letterboxd RSS, YouTube public pages and feed |
| Backup | Supabase Auth and Postgres with Row-Level Security (optional) |

## Build and install

Needs Flutter 3.41.9, the Android SDK and JDK 17 or newer.

```bash
git clone https://github.com/sasly2048/streak-goals.git
cd streak-goals
flutter pub get
flutter build apk --release --target-platform android-arm64
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

For updates to install over each other, sign every build with the same key. Put its details in `android/key.properties`, which is git-ignored. **Never commit the key or its passwords.**

The app uses its own id, `com.streak.goals`, so it can sit next to the original Streak.

### Tests

```bash
flutter test
```

### Optional: account backup

1. Create a free [Supabase](https://supabase.com) project.
2. Run [`supabase/schema.sql`](supabase/schema.sql) in its SQL editor.
3. In the app, open **Goals > Account** and enter the project URL and anon key.

Use only the anon key, never the `service_role` key. Row-Level Security keeps each backup private to its owner.

## Project structure

```
lib/features/goals/     Goals tab, nudges, connectors, account
assets/goals/           Film plan
android/app/src/main/   Kotlin widgets
supabase/schema.sql     Backup table and its access rules
test/                   Flutter tests
```

## Privacy

Unlike the original Streak, which never goes online, **this fork uses the internet**. It connects to Letterboxd for posters and sync, to YouTube for sync, and to your own Supabase project if you set one up. There are no ads and no analytics.

## Known limits

- Only Android has been built and tested. The other platform folders come from Streak.
- Letterboxd and YouTube sync read public pages, so a change on their side can break it. The app then keeps the last numbers and shows an error.
- Account backup has not been tested against a live Supabase project yet.

## Credits

- **[InlitX](https://github.com/InlitX)** and the [Streak contributors](https://github.com/InlitX/streak/graphs/contributors) made [Streak](https://github.com/InlitX/streak), which this app is based on (forked from version 2.13.0). To support the original author, visit their [Ko-fi](https://ko-fi.com/inlitx).
- **[@sythpixie](https://sythpixie.itch.io/)** drew the room.
- **[Streak's translators](https://hosted.weblate.org/engage/streak/)** translated the original app. The new goals screens are in English only.
- **[Fluent Emoji](https://github.com/microsoft/fluentui-emoji)** by Microsoft (MIT) is the streak flame on the widgets.
- **[Letterboxd](https://letterboxd.com)** is the source of the Top 500 ranking and posters. Posters belong to their respective owners and are loaded from Letterboxd.

## License

Released under the [GNU GPLv3 only](LICENSE), with the [attribution term](ADDITIONAL_TERMS.md) that Streak adds under section 7(b). Anything you build from this must keep the notice "Based on Streak by InlitX" and stay under the same licence.

## Disclaimer

An independent project, not affiliated with or endorsed by InlitX, Letterboxd, YouTube or Duolingo. Provided as is, without warranty.
