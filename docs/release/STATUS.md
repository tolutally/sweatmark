# TestFlight release status — October 25, 2026

User clarified scope: private TestFlight testing on their own phone; they will add testers themselves. Do not submit for public App Review. Public listing requirements below are deferred.

- App Store Connect: SweatMark, 6755909248; Peniwyse Financial Technology Inc., team FV4TXY2Q7Z.
- Existing latest TestFlight upload: 1.3.0 (7), expired; next build selected: 1.3.1 (8).
- Apple agreement issued October 13, 2026 is shown as accepted October 25, 2026.
- Production iOS compilation and unsigned archive succeeded. Archive: build/ios/archive/SweatMark-unsigned.xcarchive. This does not constitute an App Store upload.
- Release/Profile entitlements now include Sign in with Apple and production APNs.
- Last test results: 52 Flutter tests and 8 backend security tests passed.

## Open blockers

1. Firebase CLI reauthentication completed; production deployment succeeded.
2. Registered com.peniwyse.sweatmark.ios001 in the same project; applied generated plist and matching Dart options. Firebase app ID: 1:529973334654:ios:cf2aca1a1d905c3cc93e2f.
3. Firebase console confirms Google and Apple providers are not configured. Social sign-in UI is disabled by default; email/password remains enabled. ENABLE_SOCIAL_SIGN_IN may be enabled only after provider configuration and end-to-end testing.
4. Xcode account sign-in and automatic signing are approved and configured. Final signed archive succeeded and its bundle, version, build number, and generated Firebase configuration were verified. App Store Connect upload succeeded.
5. In-app account deletion and an accessible privacy-policy link still need implementation before App Review.
6. App Store listing draft 1.3.1 saved with description, promotional text, and keywords. Support/privacy URLs, screenshots, app privacy answers, age rating responses, review contact and test login still need completion.

Firebase functions and Firestore rules/indexes deployed successfully to sweatmark-v1. TestFlight upload 1.3.1 (8) completed and Apple processing finished. Build ID: 6429b8c5-c39d-4dbf-a61b-7d09debe02a7. Currently Missing Compliance.

Upload completed with warnings about missing dSYM files for third-party frameworks. This did not prevent upload; symbolicated crash details inside those libraries may be limited.

Personal testing internal group created with automatic distribution disabled; only the owner's personal Apple ID added. No build added yet. Standard encryption selected (Firebase/gRPC TLS); France distribution answer not submitted. Automatic approval review requires explicit confirmation to select No and Save the export-compliance declaration. User is testing personally in Canada; confirm before submitting. No public review submitted.

## November 1, 2026 — 1.3.2 (9)

- Persistence fixes: draft saves collapsed cards and tracking field selections; restored exercise type is used; workout images use disk cache.
- 53 Flutter tests and backend security tests passed.
- Firebase functions/Firestore deployment completed successfully (unchanged functions skipped).
- Signed archive build/ios/archive/SweatMark-9.xcarchive verified as 1.3.2 (9).
- App Store Connect upload succeeded; log /tmp/sweatmark-upload9.log.
- Browser session expired. User must sign in before processing/compliance and assignment to Personal testing can be verified. Build 9 is not yet confirmed available for installation.

## November 1, 2026 — Personal records / 1.3.3 (10)

- Automatic saved-best badges on exercise and superset headers, including collapsed cards.
- Weighted and unweighted bodyweight records derive from account-owned completed workout history; weighted bodyweight records remain separate. Cardio, holds, assistance, test data, invalid sets, and unknown weight units excluded.
- Set-completion PR celebrations include finite confetti and optional haptics; reduced motion respected. Celebration keys persist in drafts; finishing no longer duplicates PR notifications.
- Active winning sets show New PR; saved summary lists final records/baselines. Stats has period-specific PR counts and recent/all-time detail lists.
- 61 Flutter tests passed, including new PR comparison, draft-restore, stats detail and reduced-motion regressions. Analyzer reported no errors or warnings (existing info lints remain).
- Archive build/ios/archive/SweatMark-10.xcarchive succeeded and verified as 1.3.3 (10). Upload in progress in /tmp/sweatmark-upload10.log.
- No backend schema changes or Firebase deployment needed. Autofill and unfinished-set warning remain separate work.
- Upload completed successfully; App Store Connect shows 1.3.3 (10) Processing. Awaiting Apple processing and group assignment.
- Apple processing completed. Build 10 now Missing Compliance. Standard encryption selected; France answer remains unsubmitted. Await user confirmation to answer No/save (prior automatic review requires explicit approval), then assign to Personal testing. Screenshot /tmp/sweatmark-build10-compliance.png.

## November 1, 2026 — Focused logging rewrite / 1.4.0 (11)

- Contents: merged rewrite (PR #1) — offline-durable logging, account isolation, redesigned Home/History/Workout details/share card, readable names for older logs, bundled ExerciseGymGifsDB catalog (1,323 exercises) and media (Git LFS, ~93 MB).
- 148 Flutter, 8 Functions and 3 import-script tests passed on the committed state.
- Signed archive build/ios/archive/SweatMark-11.xcarchive verified as 1.4.0 (11); app bundle 130 MB before App Store compression.
- Command-line export could not use the Xcode account; uploaded from Xcode Organizer (App Store Connect → Upload). Status: Uploaded to Apple.
- Apple processing completed. The owner answered export compliance (standard encryption).
- Added to the internal Personal testing group (1 tester); status Testing, expires in 90 days. No public review.
- The Account Holder accepted the updated Apple Developer Program License Agreement on November 1, 2026 (deadline was November 13).

## November 4, 2026 — Sign-in redesign and Apple Health / 1.4.1 (12)

- Contents: intro pages, Apple and Google sign-in, separate sign-in and sign-up screens, Apple Health (save workouts; show Health workouts and steps in Stats), new icon, app name SweatMark.
- 155 Flutter tests passed on the committed state.
- HealthKit enabled on the App ID in the developer portal; Xcode regenerated the team profile with HealthKit.
- Archived from the command line as ios/build/SweatMark-1.4.1-12.xcarchive and uploaded from Xcode Organizer. Only warnings: missing dSYMs for some frameworks.
- Apple processing completed. The owner answered export compliance (standard encryption).
- Added to Personal testing (internal) and Family & Friends (external, 4 testers). Submitted for TestFlight Beta App Review, which external groups need. No public App Store review.
- Not yet checked on a real device: Apple Health read and write, Apple and Google sign-in.
- Before any public release: add Health data to the App Store privacy answers.

## November 8, 2026 — AI search, Health in Stats, share card / 1.5.0 (13)

- Contents: AI exercise search ("Ask AI" in Library, Claude Haiku 5.5 through the `runAiWorker` function), smarter text search (any word order, plurals, gym shorthand), redesigned share card with top set and muscles, share from saved workouts, timer pauses after 10 minutes idle, Apple Health steps, distance and active energy in Stats, Watch time used when a workout overlaps, cardio source setting (logs, Health or both).
- 198 Flutter tests and 17 Functions tests passed. Analyzer clean.
- Fix: the project inherited the organization's "Domain restricted sharing" rule, so no app function could be called (403). The owner set the project to the Google-managed default and gave the seven app callables public invoker access (each still requires sign-in). Admin functions stay private.
- App callables in `exercise_db_repository.dart` now use region us-east1.
- All Cloud Functions deployed to sweatmark-v1.
- Signed archive build/ios/archive/SweatMark-13.xcarchive verified as 1.5.0 (13) with HealthKit, Sign in with Apple and push entitlements. Command-line upload again couldn't use the Xcode account; uploaded from Xcode Organizer.
- Before AI search works: Firestore `_config/ai` must exist with `enabled: true`.
- Uploaded from Xcode Organizer on November 8, 2026 (warnings only: missing dSYMs for some frameworks). Next: Apple processing, export compliance, then add to Personal testing and Family & Friends.
- Apple processing completed. The owner answered export compliance (standard encryption).
- Added to Personal testing (internal) and Family & Friends (external) with a "What to Test" note; submitted for TestFlight Beta App Review. Status: Waiting for Review. No public App Store review.
- AI search turned on: Firestore `_config/ai` created with `enabled: true`.

## November 12, 2026 — Tester fixes, monthly wrap, cardio sessions / 1.5.0 (14)

- Contents: workout clock stops after 30 idle minutes (was 10), a "Still training?" reminder after 15 minutes without logging, editable workout time after saving; keyboard Done bar; one-tap set cells with set 1 values filling later sets; new exercises scroll into view and Add Exercise sits after the exercises; cardio as one session card with a stopwatch and pace, speed or split; brand restyle of exercise and superset cards; Apple Health period and daily averages in Stats; logged-workout lists removed from Stats; monthly wrap (9:16 image, shown after each month ends); 758 exercises renamed to everyday names, common gym names and 17 staples (dead hang, sled push…) in search; Ask AI offers "Create" beside substitutes; profile rebuilt, with Delete account in Settings.
- 237 Flutter tests and 21 Functions tests passed. Analyzer: no errors or warnings.
- Deployed before this build: `runAiWorker` (everyday names, staples, create offer) and new `deleteAccount` callable (us-east1; requires a sign-in within 10 minutes). Deleting does not yet revoke Sign in with Apple tokens; needed before public release.
- Signed archive build/ios/archive/SweatMark-14.xcarchive verified as 1.5.0 (14) with the new exercise assets. Uploaded from Xcode Organizer on November 12, 2026 (warnings only: missing dSYMs for some frameworks). Next: Apple processing, export compliance, then add to Personal testing and Family & Friends.
- Apple processing completed. The owner answered export compliance (standard encryption).
- Added to Personal testing (internal) and Family & Friends (external) with a "What to Test" note and submitted for TestFlight Beta App Review; approved at once. Status: Testing, expires in 90 days. No public App Store review.
- Not yet checked on a real device: the logging reminder notification, the keyboard Done bar on the number pad, cardio stopwatch across app restarts, wrap image export.

## November 27, 2026 — Each side, superset AI, light share card / 1.5.0 (15)

- Contents: cardio stopwatch keeps accurate time; rest timer after every set, including the last; Each side for one-sided exercises (separate left and right weight and reps, volume and PRs count both sides, custom exercises can be marked each side); "—" placeholders and a reps check before completing a set; keyboard Done bar no longer covers fields; warm-ups only when marked; Start resumes a saved workout; light 9:16 share card with exercise list and set counts; "End your workout?" notification after an hour paused; superset sheet with library, exercises in this workout and AI partners (opposite or same muscles); each exercise added to a workout once.
- 267 Flutter tests and 23 Functions tests passed. Analyzer: no errors or warnings.
- Deployed before this build: `runAiWorker` with the new `supersetPartner` worker.
- Signed archive build/ios/archive/SweatMark-15.xcarchive verified as 1.5.0 (15). Xcode 27.1 needed its system components installed and the Apple account signed in again; after that the command-line upload (`xcodebuild -exportArchive`, destination upload) worked, so Organizer was not needed. Warnings only: missing dSYMs for some frameworks. Next: Apple processing, export compliance, then add to Personal testing and Family & Friends.
- Apple processing completed. The owner answered export compliance.
- Added to Personal testing (internal) and Family & Friends (external) with a "What to Test" note and submitted for TestFlight Beta App Review; approved at once. Status: Testing, expires in 90 days. No public App Store review.
- Not yet checked on a real device: each-side inputs on small screens, the end-workout notification, share image export.

## December 1, 2026 — Wrap film and dead hang timer / 1.5.0 (16)

- Contents: monthly wrap plays as a light, cinematic film (circle graphics and wipes, kinetic type, an animated figure doing the month's go-to exercise, logo top left) ending on the image wrap, and shares as a 1080 × 1920 MP4 made in the background and cached; the image wrap stays available. Timed sets (dead hang, plank) accept plain seconds and have a start/stop hold timer that logs the time and completes the set; timed exercises work in supersets.
- Tester reports: dead hang time not recorded (fixed); cardio timer resetting after the app is minimized did not reproduce on 1.5.0 (15) or later (the running stopwatch is saved and survived backgrounding and a kill in the simulator), likely seen on build 14.
- 285 Flutter tests passed. Analyzer: no errors or warnings.
- Info.plist now declares no non-exempt encryption, matching the answer on file, so the build skips Missing Compliance.
- Signed archive build/ios/archive/SweatMark-16.xcarchive verified as 1.5.0 (16). Uploaded with `xcodebuild -exportArchive` (destination upload); warnings only: missing dSYMs for some frameworks.
- Apple processing completed; no export compliance step needed (declared in Info.plist).
- Added to Personal testing (internal) and Family & Friends (external) with a "What to Test" note and submitted for TestFlight Beta App Review; approved at once. Status: Testing, expires in 90 days. No public App Store review.
- Not yet checked on a real device: video export speed and Save Video, hold timer on the number pad.

## December 2, 2026 — Wrap reminders / 1.5.0 (17)

- Contents: from the 1st to the 4th, last month's wrap leads Home for everyone who trained that month ("Your November wrap is ready", tap to play the film). Local notifications at 10:00 and 18:30 on those days, scheduled ahead while the month is trained, open the film when tapped (also from a cold start) and stop once the wrap has been watched from a notification, Home or Stats.
- 292 Flutter tests passed. Analyzer: no errors or warnings.
- Signed archive build/ios/archive/SweatMark-17.xcarchive, 1.5.0 (17). Uploaded with `xcodebuild -exportArchive` (destination upload).
- Not yet checked on a real device: notification banner delivery and tap-to-open (simulator has notifications denied).
- Apple processing completed. Added to Personal testing (internal) and Family & Friends (external) with a "What to Test" note and submitted for TestFlight Beta App Review; approved at once. Status: Testing, expires in 90 days. No public App Store review.

## December 15, 2026 — Greeting, steps, micro tips / 1.5.0 (18)

- Contents: Home greeting that changes with what you did (trained today, new PR, streak, a break, time of day) with your first name woven in; gear icon to Settings in place of search; steps this week from Apple Health in the weekly card; monthly time shows hours after 60 minutes. Compact micro tips (set tick, swipe to delete, superset, rest timer, cardio time and pace) with "Show tips again" in Settings. Share card has a cardio block and "Primary/Secondary muscles worked". Treadmill and other cardio show pace instead of calories. Unnamed workouts become "Workout N" with a name prompt on Finish; PR colour is coral.
- 313 Flutter tests passed. Analyzer: no errors or warnings.
- Signed archive build/ios/archive/SweatMark-18.xcarchive, 1.5.0 (18). Uploaded with `xcodebuild -exportArchive` (destination upload); usual missing-dSYM warnings for gRPC frameworks.
- Apple processing completed. Added to Personal testing (internal) and Family & Friends (external) with a "What to Test" note, testers notified; beta review approved at once. Status: Testing, expires in 90 days.
- Not yet checked on a real device: steps tile with real Health data, cardio micro tips.

## December 17, 2026 — Goal setup with Drip / 1.5.0 (19)

- Contents: goal setup in small steps with Drip, the sweat-drop guide (main goal and weekly workouts after sign-up, body numbers after the first workout, steps and cardio later), tap a choice or type it in plain words; Skip moves to the next step; "Don't ask again" shows a popup pointing to Settings > Your goals; Home "Finish your setup" card and push reminders on days 1, 3, 7 and 14. Body numbers can be filled from Apple Health and are saved to the account (Health permission text updated). Warm-up sets no longer count as working sets. Home steps tile shows weekly distance, coloured bars and a step-goal line.
- 336 Flutter tests and 27 functions tests passed. Analyzer: no errors or warnings.
- Signed archive build/ios/archive/SweatMark-19.xcarchive verified as 1.5.0 (19).
- Command-line upload (`xcodebuild -exportArchive`) was refused ("App Store Connect access for the team is required"). Uploaded instead from Xcode Organizer > Distribute App > App Store Connect, which needed no new sign-in: "Upload succeeded", only the usual missing-dSYM warnings for Firebase/gRPC frameworks. Delivery UUID 70ae9a6c-b693-446f-b83f-96b3712a7ec5.
- Apple processing completed. Added to Personal testing (internal) and Family & Friends (external) with a "What to Test" note, testers notified; beta review approved at once. Status: Testing, expires in 90 days.
- Not yet checked on a real device: Fill from Apple Health, setup push reminders, steps tile distance with real Health data.
- goalCoach deployed with runAiWorker on December 17, 2026. AI calls had been failing since about December 11 (Anthropic AuthenticationError, also hitting exercise search and superset suggestions) because the stored key was no longer accepted; a new ANTHROPIC_API_KEY secret (version 2) was set and runAiWorker redeployed. Typed goal answers checked on the simulator ("walk about 9k a day and run 2 hours a week" read as 9,000 steps and 120 cardio minutes). What to Test note updated to say typing works.

## December 18, 2026 — Soft lavender and catch-up prompt / 1.5.0 (20)

- Contents: the deep purple fills (share card, micro tips, goal setup, wrap film, monthly card, superset sheet, summary, hold timer, sign-in) now use the brand lavender, with ink text on top for contrast. The theme accent for small text links stays the deeper purple so it passes the 4.5:1 contrast test. Drip asks people who already train but never set goals once ("Hold up"), with Let's do it / Later. A typed goal value that isn't a chip (like 9k steps) shows as its own selected chip.
- Tests: full `flutter test` 339 passed; `flutter analyze` 0 errors or warnings.
- Archive: `build/ios/archive/SweatMark-20.xcarchive`. CLI export still fails ("Failed to Use Accounts"); uploaded through Xcode Organizer → Distribute App → App Store Connect. Log: "UPLOAD SUCCEEDED with no errors", Delivery UUID a73d77de-f530-4e4e-8ddf-ca331ffb11e7.
- TestFlight: What to Test note added; Personal testing and Family & Friends groups added with tester notification on. Status: Testing, expires in 90 days.
- Not yet checked on a device: the catch-up popup (the simulator test account had already started setup), Fill from Apple Health, setup push reminders.

## December 23, 2026 — Animated Drip and share card fixes / 1.5.0 (21)

- Contents: new glass-drop Drip with five animated moods (still pictures with reduced motion), full-screen celebrations for the first PR of a workout and for completing the weekly goal, lavender PR message, goal setup buttons readable in dark mode. Muscles worked always show on the share card, in Stats and on Home, including for older workouts. Routines start cardio as cardio. Incline shows on the share card.
- 368 Flutter tests passed on the committed state (38d0abe). Analyzer: no errors or warnings.
- Signed archive build/ios/archive/SweatMark-21.xcarchive verified as 1.5.0 (21). Command-line upload was refused again ("Failed to Use Accounts"), so it was uploaded from Xcode Organizer on December 23, 2026: "Upload succeeded", only the usual missing-dSYM warnings. Delivery UUID 5c3f64ee-90d1-4df7-a89c-3c3a40002583.
- Next: Apple processing, export compliance if asked, then Personal testing and Family & Friends. Not yet added to any group.
- Not yet checked on a real phone: the celebrations and landing vibration, a real PR triggering one, Stats after the muscle fix.
- Not in this build: the workout save-order fix (118efff on claude/friendly-newton-9be94d).

What to Test: Meet the new Drip. Hit a new PR or finish your weekly goal to see the full-screen celebration. Check that muscles worked show on your share card and in Stats, that treadmill incline shows on the share card, and that cardio in a routine starts with time and distance instead of weight and reps.

## December 24, 2026 — Drip moments and lavender buttons / 1.5.0 (22)

- Contents: Drip says hello once a day (half screen) and after 5 or more days away (full screen), says well done after each workout, celebrates the 1st, 10th, 50th and every 100th workout (full screen), asks "Still training?" when a workout pauses after 30 idle minutes, and fills empty History, Stats and My routines. Main buttons are lavender instead of black in light mode.
- 387 Flutter tests passed on the committed state (8c23942). Analyzer: no errors or warnings.
- Signed archive build/ios/archive/SweatMark-22.xcarchive verified as 1.5.0 (22). Uploaded from Xcode Organizer on December 25, 2026: "Uploaded to Apple", only the usual missing-dSYM warnings. The first try could not sign in to App Store Connect; the second worked.
- Apple processing completed. Added to Personal testing (internal, 1 tester) on December 25, 2026; status Testing, expires in 90 days. Apple did not ask about export compliance. Not added to Family & Friends.
- Seen live in the simulator: the paused question and the lavender button. Not yet checked on a real phone: every Drip moment.
- Not in this build: the workout save-order fix (118efff on claude/friendly-newton-9be94d).

What to Test: Open the app on a new day to see Drip say hello, then finish a workout to see what Drip says. Leave a workout alone for 30 minutes and open it again: Drip asks if you are still training. Try Keep going and Finish workout. Check that the new lavender buttons are easy to read everywhere.

## December 28, 2026 — Monthly and yearly wraps with Drip / 1.5.0 (23)

- Contents: the monthly wrap film with Drip (fills up with the month, reacts, shows real exercise clips); the new yearly wrap film, up to eleven pages, shared as a video or a picture. Wraps show from the 28th to the 6th, and the yearly one takes December's place. People who started partway through the year get a "since {month}" version. Wrap reminders: five at most per wrap, stopping once it is watched.
- 436 Flutter tests passed on the committed state (0384f2e). Analyzer: no errors or warnings.
- Signed archive build/ios/archive/SweatMark-23.xcarchive verified as 1.5.0 (23). Command-line upload was refused again ("Failed to Use Accounts"); uploaded from Xcode Organizer on December 28, 2026 after signing in to the Apple account in Xcode again.
- Apple processing completed. Added to Personal testing (internal, 1 tester) with a What to Test note on December 28, 2026. Apple did not ask about export compliance.
- Added to Family & Friends (external, 11 testers) the same day after the owner said it looked good, testers notified; beta review approved at once. Status: Testing, expires in 90 days. TestFlight had not counted any installs of 23 yet.
- Still to confirm on a real phone: both wraps, a full year of Apple Health loading, making and sharing the video.
- Not in this build: the workout save-order fix (118efff on claude/friendly-newton-9be94d).

What to Test: Open your 2026 wrap from Home. Watch it to the end, then share it as a video and as a picture.

## December 28, 2026 — One calm look for both wraps / 1.5.0 (24)

- Contents: the yearly and monthly wraps share one style (soft blended backgrounds, lighter headlines, lavender, coral, lime and pink tints). The yearly wrap ends on a ring with a ray for each day trained, and its body page is an anatomical figure showing every trained area with its sets.
- 440 Flutter tests passed on the same code (2d2bd90; the build commit de73294 only changes the build number). Analyzer: no errors or warnings.
- Signed archive build/ios/archive/SweatMark-24.xcarchive verified as 1.5.0 (24). Command-line upload succeeded on December 28, 2026.
- Added to Family & Friends (external, 11 testers), testers notified; beta review approved at once. Status: Testing, expires in 90 days. Not added to Personal testing.
- Still to confirm on a real phone: both wraps, a full year of Apple Health loading, making and sharing the video.
- Not in this build: the workout save-order fix (118efff on claude/friendly-newton-9be94d).

What to Test: Your 2026 wrap has a new look. Open it from Home, watch it to the end, then share it as a video and as a picture.

## December 29, 2026 — Workout dates / 1.5.0 (25)

- Contents: a workout is dated by its first logged set, not by when it was opened, and moves to the later day when an unfinished one is trained again. Workout options gain Change Date for saved workouts.
- 452 Flutter tests passed on the same code (f93445c; the build commit 5715d21 only changes the build number). Analyzer: no errors or warnings.
- Signed archive build/ios/archive/SweatMark-25.xcarchive verified as 1.5.0 (25). Command-line upload succeeded on December 29, 2026.
- Added to Family & Friends (external, 11 testers), testers notified; beta review approved at once. Status: Testing, expires in 90 days. Not added to Personal testing.
- Still to confirm on a real phone: Change Date on a saved workout, and both wraps from build 24.
- Not in this build: the workout save-order fix (118efff on claude/friendly-newton-9be94d). Known bug: finished workouts are never copied to Apple Health, because the finish button uses finishWorkoutWithData, which skips that step.

What to Test: Workouts now save with the day you actually train. If an older one shows the wrong day, open it, tap the three dots and choose Change Date.

## December 29, 2026 — Apple Health copy / 1.5.0 (26)

- Contents: finishing a workout copies it to Apple Health when Health is on. This fixes the known bug noted under build 25.
- 454 Flutter tests passed on the same code (43343aa; the build commit d1efa30 only changes the build number). Analyzer: no errors or warnings.
- In the iPhone simulator, the app's Health code saved a strength workout (once, though sent twice) and a cardio workout with its distance, and both were read back.
- Signed archive build/ios/archive/SweatMark-26.xcarchive verified as 1.5.0 (26). Command-line upload succeeded on December 29, 2026.
- Added to Family & Friends (external, 12 testers), testers notified; beta review approved at once. Status: Testing, expires in 90 days. Not added to Personal testing.
- Limits: workouts finished before this build are not copied, and changing or deleting a workout later does not change its Health copy.
- Still to confirm on a real phone: the Health copy, Change Date, and both wraps from build 24.
- Not in this build: the workout save-order fix (118efff on claude/friendly-newton-9be94d).

What to Test: Finished workouts now copy to Apple Health. Turn on Apple Health in Settings, finish a workout, then check that it shows in the Health app.

## December 31, 2026 — Drip coach, glass tab bar and new icon / 1.5.0 (27)

- Contents: the new four-colour S app icon; the floating glass tab bar with Drip beside it (play button on Home only); Drip's nudge slides up as a sheet; Drip workout suggestions (vibe check with a Nothing choice for sore, plan screen); new Drip art; goal coach with two goals; profile photos in Settings and Account; on Home, a full-body gauge (six body areas this week) and a "Lifted this month" card with top muscles; lighter wrap cards.
- 504 Flutter tests passed on the committed state (8484ba4; the build commit 6798fd1 only changes the build number). Analyzer: no errors or warnings.
- Signed archive build/ios/archive/SweatMark-27.xcarchive verified as 1.5.0 (27); its built app icon is the new S. Command-line upload was refused ("Failed to Use Accounts"); uploaded from Xcode Organizer on December 31, 2026: "Uploaded to Apple", only the usual missing-dSYM warnings.
- Not deployed: the planBuilder and workoutSuggester functions, so Drip's workout suggestions will not work in this build until they are.
- Apple processing completed. Added to Family & Friends (external, 12 testers) with a What to Test note on December 31, 2026, testers notified; beta review approved at once. Status: Testing, expires in 90 days. Not added to Personal testing.

What to Test: The app has a new icon and a new tab bar. Tap Drip next to the bar, check your full-body gauge on Home, and add a profile photo in Settings.

## December 31, 2026 — Drip suggestion sheet fix / 1.5.0 (28)

- Contents: Drip's suggestion sheet scrolls when a plan is taller than the screen, so Start and Not today are never cut off (they were by about 15 pixels on build 27 when the reason chips wrapped).
- The planBuilder and workoutSuggester workers are now live: runAiWorker was deployed to sweatmark-v1 on December 31, 2026 (37 backend tests passed), and a live suggestion was checked in the simulator.
- 505 Flutter tests passed on the committed state (febf000; the build commit df4d41d only changes the build number). Analyzer: no errors or warnings.
- Signed archive build/ios/archive/SweatMark-28.xcarchive verified as 1.5.0 (28), same new icon as 27. Command-line upload refused ("Failed to Use Accounts"); uploaded from Xcode Organizer: "Uploaded to Apple", usual missing-dSYM warnings.
- Added to Family & Friends (external, 12 testers) with a What to Test note on December 31, 2026, testers notified; beta review approved at once. Status: Testing, expires in 90 days. Not added to Personal testing.

What to Test: Drip now plans real workouts. Tap Drip next to the tab bar, answer the quick vibe check and tap Suggest my workout. The Start and Not today buttons are no longer cut off on long plans.
