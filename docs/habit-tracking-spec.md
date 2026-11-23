# Habitit (Habit Tracking) — Analysis & Spec for Blockit Integration

Source analysed: `/Users/gururaghav/Desktop/projects/mobile_projects/habitit` (Flutter, v1.0.4+5, ~3.1k LOC, Android-focused).
Note: the app is named **Habitit** (`com.guru.habitit`), not "Habitat".

---

## 1. What Habitit is

A **scheduled-habit + forced-focus** app. A habit is not a checkbox; it is a **daily time window** ("Yoga, 6:30 AM, 20 min"). When the window opens, the app takes over the screen with a locked, full-screen countdown. Surviving the countdown = habit done for the day. Quitting = habit failed for the day. Habits run as fixed-length **challenges** (default 30 days) and move to a "Completed Journeys" section when over.

The core idea is that completion is **earned by staying in the session**, not self-reported. That is the exact overlap with Blockit's "freedom session".

## 2. Tech stack

| Concern | Choice |
|---|---|
| State | `flutter_riverpod` (`habitsProvider` StateNotifier, `settingsProvider` Notifier) |
| Storage | `shared_preferences`, one JSON blob under key `daily_habits_list` |
| Auth | Firebase Auth + Google Sign-In (gate on app start). **Firestore is a dependency but is never used** — no cloud sync of habits |
| Notifications | `flutter_local_notifications` + `timezone` + `flutter_timezone`, exact alarms |
| Focus lock | `wakelock_plus`, immersive-sticky UI, `android_gesture_exclusion`, `WillPopScope` blocking back |
| UI | Material 3, `table_calendar`, `google_fonts`, dynamic seed-colour theme |
| Android perms | `POST_NOTIFICATIONS`, `SCHEDULE_EXACT_ALARM`, `USE_EXACT_ALARM`, `RECEIVE_BOOT_COMPLETED`, `WAKE_LOCK` |

No native Kotlin code beyond the default `MainActivity`. All lock behaviour is Flutter-level (see §8 for why that matters).

## 3. Data model

```
Habit {
  id: uuid v4
  name: String
  startTime: TimeOfDay          // daily window start
  durationMinutes: int          // window length (1–120 via wheel picker, default 20)
  startDate: DateTime           // challenge start (= creation time)
  targetDays: int               // challenge length (default 30)
  reminderEnabled: bool = true  // persisted
  focusModeEnabled: bool = true // persisted, but never read anywhere
  completedDates: List<DateTime>// date-only; future dates filtered out on load
  // runtime only (not persisted):
  isFailedToday: bool
}
```

Persisted JSON: `completedDates` as `yyyy-MM-dd` strings, `startDate` as ISO8601, time as `startTimeHour`/`startTimeMinute`.

Only **completions** are stored. "Missed" is derived: any past day in the challenge with no completion.

### Derived values (all in `habit.dart`)

- `isActiveNow` — now is inside `[startTime, startTime+duration)` today.
- `hasWindowPassedToday` — now is past window end.
- `isCompletedToday` / `isCompletedOn(d)` — set lookup on `"y-m-d"` keys.
- `isMissedOn(d)` — not completed AND (d is before today, OR d is today and `isFailedToday`).
- `currentStreak` — consecutive completed days ending today; if today isn't done yet, counting starts from yesterday (so a streak isn't zeroed mid-day).
- `longestStreak` — longest run of consecutive calendar days in `completedDates`.
- `completionPercentage` — completed / days elapsed since start, capped at 1.0 (defined, not displayed).
- `isArchived` — `now > startDate + targetDays`.

## 4. Screens & behaviour

### 4.1 Auth gate (`main.dart`, `login_screen.dart`)
`StreamBuilder<FirebaseAuth.authStateChanges>` → spinner / `LoginScreen` (Google button) / `HomeScreen`. Log out signs out of Firebase **and** Google and disconnects so the account picker reappears.

### 4.2 Home (`home_screen.dart`)
- Collapsing app bar "My Habits" with **logout** and **theme** (palette) buttons.
- Two sections: **ACTIVE CHALLENGES** and **COMPLETED JOURNEYS 🏆** (archived). Empty state: "No habits yet."
- Habits sorted by start time (hour, then minute).
- **HabitCard**: name, start time, status badge, 🔥 current-streak chip, and a **history grid** — one 10px bar per challenge day, 7 per row:
  - green = done, red (50%) = missed, tinted + outlined = today, grey = future.
  - Status badge: `NOW` (green, window open and not done/failed), `MISSED` (red), `DONE` (primary colour).
- Tap card → Detail. Extended FAB "Add Habit" → Add screen.
- Logout bottom-sheet shows the account email and app version/build.
- Theme sheet: System/Light/Dark segmented control + 20 accent swatches; persisted (`theme_mode`, `seed_color`).

### 4.3 Add / Edit (`add_edit_habit_screen.dart`)
Two cards:
1. **General** — Habit Name (required), Duration (Days) = challenge length (default 30, no validation: non-numeric silently becomes 30).
2. **Schedule** — Start Time (expandable 12-hour wheel: hour / minute / AM-PM), Focus Session (expandable wheel, 1–120 min, default 20). Wheels give haptic `selectionClick`.

Rules:
- **No overlap**: a new/edited habit's window may not overlap any other **non-archived** habit's window (minute-of-day comparison; midnight wrap is not handled). Error: `Time conflict! Overlaps with "<name>"`. This is what guarantees at most one active session at a time.
- Edit mode adds **Delete Habit** with a confirm dialog. Delete removes the habit and cancels its notifications.
- The same widget is embedded as the "Settings" tab in Detail (`isEmbedded: true`).
- UI has **no toggles** for `reminderEnabled` / `focusModeEnabled`.

### 4.4 Detail (`detail_screen.dart`, `progress_screen.dart`, `streak_calendar.dart`)
Bottom tab bar: **Settings** (embedded edit form) and **Progress**:
- Two stat cards: **Current streak** (orange 🔥) and **Best streak** (trophy).
- **History** `table_calendar` limited to the challenge range, day cells coloured completed / missed / today, horizontal swipe between months.

(`mini_streak_grid.dart` is an unused alternate grid widget.)

### 4.5 Focus timer (`focus_timer_screen.dart`) — the core mechanic
Full-screen black, fullscreen dialog route. Shows habit name, a 280px circular progress ring, and an 80px thin `MM:SS` countdown.

- On enter: immersive-sticky system UI, **wakelock on**, gesture-exclusion container, back button swallowed, cancel the "Are you there?" reminder.
- Timer ticks every 1s and computes remaining time from the **absolute window end** (`startTime + duration` today), not from when the screen opened. If the user arrives 5 min late to a 20-min window, they get 15 min left.
- **Completion**: remaining hits 0 → `markAsDone` (adds today to `completedDates`, saves) → pop → green snackbar "Well done! Habit completed. 🎉".
- **Give up**: must **press and hold 2 seconds** on "HOLD TO GIVE UP" (red fill sweeps across, heavy haptic at the end). → `markAsFailed` (adds id to in-memory `failedHabitIds`) → pop → red snackbar "Session cancelled. Habit failed for today."
- No pause. No way out except completing or the 2s hold.

## 5. Scheduling & automation (the "engine")

Lives in `HomeScreen` (`_runAutomatedLogic`, `_scheduleNextCheck`), not in a service. Therefore it only runs while the Home screen is mounted.

1. On first frame and on every **app resume**: reload habits from storage, then `_runAutomatedLogic()`.
2. `refreshHabitStatuses()` — any habit whose window has passed and isn't completed today is added to `failedHabitIds`.
3. **Auto-launch**: find the first habit that is `isActiveNow && !completedToday && !archived && !failedToday` and push `FocusTimerScreen`. A `_isTransitioning` flag prevents double-push. When the timer screen pops, logic re-runs.
4. If nothing launched, `_scheduleNextCheck()` sets a single `Timer` for the next boundary (next window start, or end of the currently open window) + 1s.
5. Timer is cancelled on app pause and re-armed on resume.

So the flow is: **notification fires → user opens app → Home auto-pushes the focus screen** if the window is open. The app does not launch itself.

## 6. Notifications (`notification_service.dart`)

Android channel `daily_habits_channel` (max importance, sound, vibration). Three exact, daily-repeating notifications per habit (`matchDateTimeComponents: time`, `exactAllowWhileIdle`):

| ID | When | Text |
|---|---|---|
| `hash` | start time | "Time for {name}!" / "Start your N-minute session now." |
| `hash+1` | start − 5 min | "Almost time!" / "{name} starts in 5 minutes." |
| `hash+2` | start + 5 min | "Are you there?" / "You haven't started your {name} session yet!" |

- Rescheduled on add, edit, and on Home init (for all non-archived, reminder-enabled habits).
- "Are you there?" is cancelled when the focus screen opens or the habit is marked done.
- Delete cancels all three. Archived habits are not scheduled.
- Permissions requested at launch: notifications and exact alarms.
- `notfication_test_screen.dart` (sic) is a dev-only screen, not routed.

## 7. Status lifecycle of one habit-day

```
            window not open
 PENDING ───────────────────▶ ACTIVE (NOW) ──timer reaches 0──▶ DONE
    │                            │
    │ window passes, never       │ hold-to-give-up (2s)
    │ opened                     ▼
    └──────────────────────▶ FAILED (today) ─── next day ──▶ MISSED (derived forever)
```

## 8. Known defects / gaps (do not copy)

1. **`Habit.copyWith` drops `reminderEnabled` and `focusModeEnabled`** (resets to `true`). Any edit or mark-done silently resets them.
2. **Failed-today is memory-only.** `failedHabitIds` is not persisted; killing the app after giving up and relaunching inside the same window **re-launches the focus screen** (give-up is bypassed). After the window closes it is re-derived as failed, so only the in-window case leaks.
3. **Lock is not a real lock.** Flutter-level immersive mode + swallowed back. Home gesture / recents / notification shade / other apps are not blocked. Blockit already has Device Admin Lock Task, which is strictly stronger.
4. **Session completes only if the app is alive and foregrounded** when the window ends. If the app is killed mid-window nothing is marked done; the day reads as missed.
5. Completion is `now >= window end`, so someone who opens the screen at the last second and waits 1s is "done". Late entry is intentional but unbounded.
6. `Duration (Days)` input: no numeric/positive validation. 0 or negative days would break the grid and archive logic.
7. Overlap check ignores windows that cross midnight.
8. `isArchived` uses `startDate + targetDays` (day-boundary off by up to one day because `startDate` carries time-of-day).
9. Firestore dependency unused → no cross-device data; uninstall = lose all history.
10. `completionPercentage`, `MiniStreakGrid`, `focusModeEnabled` are dead code/data.
11. Notification ID = `String.hashCode + n` — collisions theoretically possible; `hashCode` is not stable across Dart versions.
12. Heavy `print` logging in `NotificationService`.

## 9. Mapping onto Blockit

Blockit already owns the hard parts. Habitit contributes the **scheduling, habit model, and streak/challenge UX**.

| Habitit piece | Blockit equivalent today | Integration decision |
|---|---|---|
| Focus timer screen (hold-to-quit, wakelock, immersive) | `active_session_screen.dart` + `SessionProvider` + Device Admin Lock Task | **Reuse Blockit's session.** A habit window starts a normal Blockit session; do not port `FocusTimerScreen`. |
| Fixed daily window (start + duration) | Sessions are user-started, N minutes | New: a *scheduled* start. Add a `HabitScheduler` that triggers `SessionProvider.start(...)` |
| Absolute end-time timer | `SessionProvider` already tracks absolute start/end | Same approach; pass window end as the session end for late starts |
| `Habit` JSON in prefs | `LocalStorageService` (keys in `app_constants.dart`) | Add `habits` key there; mirror in `CloudSyncService` → Firestore `users/{uid}` (Habitit never did this) |
| Streak / history grid / calendar | `StatsProvider`, stats screen | Add a Habits tab or section; port `StreakCalendar`, history grid, streak chips |
| Three daily reminders | Notification listener only (reads notifications, doesn't post them) | New: local notifications (`flutter_local_notifications` + exact alarms). Blockit does not have this dependency yet |
| Google login gate | `AuthService` | Already exists; Blockit's sign-in is optional, keep it optional |
| Theme picker | Not required | Skip |

### Proposed behaviour in Blockit

- A **Habit** = name + daily start time + duration + challenge length (+ reminder toggle).
- When a habit's window opens, Blockit **starts a locked session** (Lock Task) labelled with the habit name. Completing the session marks the habit done for the day; giving up marks it failed.
- Completion rule: session reaches its end while enforced. Persist `failed` and `completed` per day (fix defect #2) rather than keeping it in memory.
- Sessions started from a habit also count toward Blockit's normal totals, so habit time shows in existing stats.
- Home-screen widget (`TimerWidgetProvider`) can show "next habit" or today's streak; it reads `FlutterSharedPreferences`, so any new keys must be written there in a stable format.

### Android-specific work (what Habitit cannot teach us)
- Auto-start at window open needs to survive the app being closed: `AlarmManager.setExactAndAllowWhileIdle` → receiver/foreground launch, plus `RECEIVE_BOOT_COMPLETED` re-arm. Habitit relies on the user tapping a notification and the Home screen being alive; that is too weak for a blocker app.
- Starting Lock Task from the background needs an Activity launch; confirm Android 10+ background-activity-start limits (full-screen intent notification is the usual route).
- Check the new permissions against what the Blockit manifest already declares (`SCHEDULE_EXACT_ALARM`/`USE_EXACT_ALARM`, `POST_NOTIFICATIONS`, `USE_FULL_SCREEN_INTENT`).

## 10. Suggested scope for v1 in Blockit

**In**
1. `Habit` model + storage key + cloud sync (fix copyWith, persist per-day status, validate days ≥ 1).
2. Add/Edit habit screen (reuse wheel pickers), overlap check (handle midnight wrap).
3. Scheduler that starts a Blockit session at window open (alarm-backed, boot-safe).
4. Done/failed outcome wired from `SessionProvider` end/give-up.
5. Habit list with streak chip + history grid; detail with current/best streak and calendar.
6. Start-5-min-before and start-time reminders.

**Out (for now)**
- Theme/accent picker, per-habit `focusModeEnabled` flag, "Are you there?" nudge, completion percentage, archived "Completed Journeys" (can come once challenges end for real users).

## 11. Open questions for you

1. Should a habit session be **locked** (Device Admin Lock Task) or soft, like Habitit? Habit-as-hard-lock is much stronger but may be unwelcome for casual habits — maybe a per-habit toggle (this is what the unused `focusModeEnabled` was probably for).
2. Should giving up be the same **2-second hold** as Habitit, or reuse whatever Blockit's session already does?
3. Challenge model (fixed N days then archive) vs. open-ended streaks?
4. Should a window the user misses **auto-start late** (Habitit behaviour: remaining time only) or not at all?
5. Should habit sessions be able to enable the **Reels blocker** during the window?
