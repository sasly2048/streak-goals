# Streak Goals: design and plan

Fork of Streak 2.13.0 (GPL-3.0-only, attribution "Based on Streak by InlitX") that keeps
one person on six goals past the day-2 quitting point. Approved 2026-12-22.

## Approaches considered
- Fork 2.13.0 (picked): keeps the UI, real source, existing tests.
- Patch the 2.3.0 APK: Dart is compiled ahead of time, new screens impractical.
- Rewrite: weeks of work for the same look.

## Decisions
- Seeded habits: Read 10 pages, Code 1 problem, Gym, one 25-minute focus session (daily core);
  Movies 2 a week, YouTube 1 upload a week. All editable.
- Perfect day = every daily goal done. Weekly quotas never block it.
- Freezes only: earn 1 per 7 days, hold 3, start with 1. Two misses in a row break the streak.
- Nudges: morning plan, per-goal reminders, evening guilt, 22:30 streak alert, film picks
  Friday and Sunday, upload reminder Saturday, comeback copy after two silent days.
- Letterboxd Top 500 deck: % complete, pace, pick, posters loaded from Letterboxd and cached.
- Letterboxd sync: public RSS (diary entries) plus export ZIP import (full history).
- YouTube sync: public channel page (subscribers) and feed (uploads); manual entry as fallback.
- Accounts: email and password on the user's own Supabase project; one backup row per user, RLS.
- Grid: GitHub greens, 5 levels, darker means more done.
- Separate application id, so an installed Streak keeps its data.

## Review focus
1. Network down or page layout changed: keep old numbers, show the error, never zero them.
2. First sign-in on a fresh phone must not overwrite the cloud copy with an empty one.
3. Private or renamed Letterboxd profile (404): say so.
4. Finishing goals from a notification must silence that evening's nudges.
5. Same film arriving from RSS twice, or already ticked: counted once.
