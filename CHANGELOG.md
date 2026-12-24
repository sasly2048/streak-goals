# Changelog

Changes made in Streak Goals. For the original app, see the
[Streak releases](https://github.com/InlitX/streak/releases).

## 2026-12-24

### Added
- Film plan: 777 films from seven lists, week by week from 23 January 2027 to the end of 2028, with progress for 11 lists
- Film plan widget (4×2): percent complete, films watched, this week, the next film and up to four lists

### Changed
- The next film follows the plan instead of being random, and film nudges say what is left this week
- Pace is measured against the plan, and exam breaks pause it

### Fixed
- A week with vacation days no longer breaks a weekly streak
- Restoring a backup from Settings now refreshes the Goals tab
- Films without a poster in the plan now load it from their Letterboxd page

## 2026-12-22

Forked from Streak 2.13.0 and modified by Raghavendra G.

### Added
- Goals tab with a year grid, Letterboxd Top 500 tracking and YouTube progress
- Perfect days with confetti, and daily, film and upload nudges
- Letterboxd and YouTube sync, and optional backup to your own Supabase project

### Changed
- Freezes: one to start, one more every seven days, up to three
- Week and Today widgets fill their space and scroll by swiping, without arrows
- Widget totals and shades count daily goals only
- App id is `com.streak.goals`, so it installs next to Streak

### Removed
- Upstream's issue bots, which spoke for the original author
