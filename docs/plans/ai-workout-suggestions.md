# AI workout suggestions with Drip

## Why

Testers can set goals now, but nothing happens after the questions. One tester called it "the missing piece": once she has said her goal and how often she trains, she expects an easy plan, made for her goal, with the option to build her own instead.

We want Drip to:
- recommend one plan at the end of goal setup
- suggest today's workout whenever you ask
- notice patterns in your history and say so when one keeps repeating

## What the person sees

### 1. Two new setup questions
These come right after "How often do you want to train?". Like the other questions, both can be skipped, answered with a chip or typed, and edited later in Settings → Your goals.
- **Level:** New to this · Some experience · Experienced
- **Where you train:** Gym · Home with some equipment · No equipment

People who signed up before this get the two questions through the Finish your setup card, the same way as the other steps.

### 2. One starter plan
At the end of setup, Drip says something like "Here's a simple plan for you." The plan is one weekly plan built from the person's goals (up to two), weekly workouts, level and equipment. For example: "Full body, 3 days a week, build muscle", with 3 workouts of 4–6 exercises each, including sets and reps.

Three buttons:
- **Use this plan** saves it as routines, in a new "Drip's plan" collection, so it shows where routines already live and can be edited like any routine.
- **Show me another** makes a different plan.
- **I'll make my own** closes the card. People can get a plan later from Home or Settings.

### 3. Today's workout, on demand
**When Drip asks** (on Home only, no push notifications):
- you missed a session you would normally have done by now, judged from your weekly goal and how you usually space workouts
- you have been away for a while (4 or more days)
- never on a day you have already trained, and never twice in one day
- "Not today" quiets the prompt until the next missed session

**Asking any time:** a "Suggest a workout" button on Home and in the Start workout sheet. It works on any day.

**Vibe check:** 2–3 one-tap questions, each skippable:
- Energy: Low · Okay · High
- Time: 20 · 40 · 60+ min
- Anything sore? (muscle chips, or None)
- Sometimes a question about a pattern Drip has seen, such as "You usually do legs on Tuesdays. Still feeling it?"

**The suggestion:** one workout. Drip bases it on:
- your recent workouts and how rested each muscle is (the same recovery numbers behind the muscles on Stats)
- your goals and weekly target
- your active Drip plan, if you have one (the next day of the plan, adjusted for recovery)
- your level, your equipment and the vibe check answers

It shows the exercises plus one line explaining why, for example "Your back is rested and it's been 6 days". Buttons: **Start** (opens a workout with the exercises already added), **Swap** (a different suggestion) and **Not today**.

### 4. Falling-behind nudges
Drip only mentions a pattern once it keeps happening: the same muscle group skipped for 2 weeks in a row, or the weekly goal missed 2 weeks running. For example: "Legs haven't had a turn in two weeks. Want today to be leg day?"
- It shows on the suggestion card, at most once a week per pattern.
- A one-off miss only quietly changes the suggestion and is never mentioned.

### 5. Free and paid
- **During the beta (TestFlight):** everything is free for everyone.
- **After the beta, free:** one starter plan (including "Show me another" while picking it) and 3 workout suggestions a week.
- **After the beta, paid:** unlimited suggestions and new plans whenever you like.

This release adds the gate but not the purchase: one `Entitlements` check that returns "full access" for every beta build. The App Store subscription (StoreKit/RevenueCat, price, paywall screen) is a separate later piece.

## What the research says (December 2026)
Sources, read through treg: Fitbod's algorithm pages, the 2026 ACSM resistance training position stand (as summarised on musclesandscience.com), two PubMed studies on ChatGPT-made plans, a paper on knowledge-grounded plan generation, a guide to prompting an LLM for a training plan, Hevy users on Hevy's AI trainer, and a 2026 review of AI workout apps.

- **AI on its own gives mediocre plans.**
  - Coaches rated plans from general chat models as "moderate" quality, and the plans often skipped recovery.
  - The same prompt gave noticeably different plans each time.
  - A detailed prompt with real numbers scored higher, was safer and varied less.
  - A system grounded in exercise knowledge scored 4.8/5 on safety, against 3.1 for a general model.
  - Taking the knowledge out of that system cut plan coherence by about 32%; taking out recent logs and recovery cut how well plans matched the goal by about 19%.
- **Fitbod (the market leader) is mostly rules, not a chatbot.**
  - It scores every exercise in its library by how recovered each muscle is, how well the exercise fits the person's goal and level, their past feedback and their equipment. Equipment is a hard filter.
  - Recovery is a soft preference: a tired muscle gets a lighter variant, not a ban.
  - Small helper muscles get 1–2 exercises at most per workout.
  - Weights come from an estimated one-rep max.
- **ACSM 2026 rules we can enforce in code:**
  - every major muscle trained at least 2 days a week
  - at least 10 hard sets per muscle per week to build muscle, with little extra gain past about 20
  - 2–3 sets per exercise
  - stop about 2–3 reps short of failure, never to failure
  - beginners: 2 full-body days a week built on six movements (squat, hinge, chest press, row, overhead press, pulldown)
  - rest 60–120 s, and over 2 minutes for heavy strength work
  - add 2–10% weight once the target reps are beaten by 1–2
  - sticking with it matters more than a precise programme
- **What users want:**
  - Hevy users like AI for building a first routine, but say it ignores people who already have one.
  - Their top request is "what weight next time" (progressive overload) on the routines they already use.
  - People want to tell the AI "no barbell", "30 min" or "shoulder hurts" and get a sensible change.
  - Fitbod is trial-only at $15.99 a month, so a free plan stands out.

**What we change because of this:** the AI never builds from scratch. Our code chooses which exercises are allowed, the AI picks and explains from that shortlist, and a rule checker validates its answer before anyone sees it.

## What makes this different from asking ChatGPT
ChatGPT only knows what you type into it. Drip suggests from five things it already has:
1. **Goals:** your one or two goals, level, equipment and weekly target.
2. **History:** what you actually trained, how much, and when.
3. **Today's vibe:** energy, time and soreness.
4. **How rested each muscle is:** the recovery numbers behind the muscles on Stats.
5. **Past feedback:** your swaps, skips and "never show this".

Every suggestion card shows which of these it used, for example "Back is rested · 6 days since your last pull day · you said 40 min".

### Making the difference obvious
People should feel this difference without anyone explaining it.
- **Talk about the person's own data first.** Every suggestion opens with something only SweatMark could know, for example "Legs are 92% rested and you haven't trained them since Thursday, Toni." Never generic advice. If there's no history yet, Drip says what it will learn: "After a few workouts I'll start planning around how you recover."
- **"Why this?" receipts.** A tap on the card shows the five inputs as small chips with real values: Goal · History · Vibe · Recovery · Feedback. For example "Build muscle", "3 push days this week", "Low energy, 40 min", "Back 88% rested" and "You skipped lunges twice".
- **A body map on the card.** A small front and back figure lights up the muscles this workout trains, coloured by how rested each one is. It uses the same picture as Stats, so the suggestion looks tied to their body, not to a chat.
- **Learning that shows.** When feedback changes a pick, Drip says so once: "You swapped lunges twice, so I'm giving you split squats instead." When a recurring pattern appears, it's named, as planned for the nudges.
- **No typing needed.** The vibe check is taps only. The first time it appears, Drip says: "No need to explain your week. I've seen it." That's the opposite of having to describe everything to ChatGPT.
- **It closes the loop.** Start drops the workout straight into the logger. After the workout, Drip reacts to how it went ("Rows went up 2.5 kg, nice. I'll remember that"). This works because the plan and the log live in the same place, which a chatbot can't do.
- **Weekly look-back.** On the first open after a week with a Drip plan, a short card sums it up, for example "4 of 4 sessions · chest and back balanced · legs need one more day". It's the same style as the monthly wrap.
- **Marketing:** the App Store screenshot and the website say this in one line: "Drip plans around your goals, history, mood, recovery and feedback, not a blank chat box." The screenshot shows a "Why this?" card next to the body map. Copy follows the house style: plain, friendly, no hype.

## Coaching knowledge pack (the guide Drip follows)
A small set of text files written in our own words, saved with the functions (`functions/src/ai/knowledge/`). It goes into the fixed, cached part of every plan and suggestion prompt, and the rule checker uses the same numbers.
- **`rules.md`:** the ACSM 2026 position stand turned into plain rules: weekly sets per muscle by goal, sets per exercise, reps-in-reserve, rest times, how often to train each muscle, how to progress, and beginner basics. Each rule cites its source.
- **`patterns.md`:** the six main movements (squat, hinge, chest press, row, overhead press, pulldown) plus carries and core. For each, the muscles worked, easier and harder versions, and swaps for gym, home with some equipment, and no equipment.
- **`recovery.md`:** how recovery % maps to choices (fresh, lighter variant, avoid today), which muscles recover fast or slow (matching our `RecoveryService`), and how soreness from the vibe check changes things.
- **`safety.md`:** never train to failure; beginners start light; the size of a jump in load; "sore is fine, pain is not, so swap it"; no medical advice.
- **`sources.md`:**
  - the ACSM 2026 position stand
  - the PubMed studies on ChatGPT-made plans (41048240, PMC12884907)
  - the knowledge-grounded plan paper (PMC12916763)
  - Fitbod's published method
  - the r/Fitness wiki and r/bodyweightfitness

We summarise rules and cite sources rather than copying papers in. Each file stays short (under about 1,500 words in total) so the prompt stays fast and cheap. When ACSM or the research changes, we update one file and both the checker and the prompt follow.

## Plan skeletons (proven plans used as the model)
Drip never invents a plan's structure. It starts from a skeleton modelled on free, widely recommended programmes: the ones the r/Fitness wiki and r/bodyweightfitness point beginners to, plus well-known intermediate splits. It then fills each slot with exercises from the shortlist that suit the person's equipment, recovery and feedback.

| Scenario | Skeleton | Modelled on |
|---|---|---|
| Any goal, 2 days, beginner | Full body A/B, the six main movements, 2–3 sets of 8–12 | ACSM 2026 beginner advice |
| Get stronger, 3 days, gym, beginner | Alternate A (row, bench, squat) and B (overhead press, chin-up/pulldown, deadlift), 3 sets of 5 with the last set as many reps as you can (stop 1–2 short), plus 2 short cardio sessions a week | r/Fitness Basic Beginner Routine |
| Build muscle or lose fat, 3 days, gym, beginner | Full body A/B/A, compound lift plus 1–2 accessories per area, 3 sets of 8–12 | r/Fitness wiki full-body beginner routines; ACSM sets per week |
| Any goal, 3 days, dumbbells at home | Full body A/B (goblet squat or split squat, floor press, single-leg deadlift, shoulder press, bent-over row, plank), 3 sets up to 10 reps | Dumbbell Stopgap |
| Any goal, 3 days, no equipment | Paired supersets: pull + squat, push-up/dip + hinge, row + push-up progression, then a core triplet; 3 sets of 5–8; each step gets harder over time | r/bodyweightfitness Recommended Routine |
| Build muscle, 4 days, some experience | Upper/Lower × 2: one heavier day (5–8 reps) and one lighter day (8–15 reps) each | PHUL-style upper/lower |
| Get stronger, 4 days, some experience | Upper/Lower with one main lift per day (heavy) plus a lighter second lift and accessories | GZCLP-style tiers |
| Build muscle, 5–6 days, experienced | Push / Pull / Legs, run once or twice a week | r/Fitness PPL (Metallicadpa-style) |
| Stay active, 2–3 days, any | Full-body circuit of the six movements plus a step or cardio goal from setup | ACSM minimum + their steps goal |
| Event (for example a run), 3–4 days | 2 full-body strength days plus a gradual run plan | Full-body beginner + couch-to-5K-style build |

- **How it's stored:** each skeleton is a small JSON file in `functions/src/ai/skeletons/`. It lists each day's slots (movement pattern, sets, reps, rest), the goal, level, days and equipment it fits, and the template plan to fall back on.
- **How one is chosen:** `planBuilder` gets the best-matching skeleton picked by code, plus the next-closest one for "Show me another". The AI only chooses exercises for each slot, writes Drip's line and checks the sets for the person's numbers.
- **Without the AI:** a skeleton filled by code from the shortlist is the ready-made plan we fall back on.
- **Today's suggestion:** it uses the next day of your active skeleton when you have one. If you don't, it uses the slot pattern from the skeleton that fits you.
- **Naming:** programme names stay in our notes and sources only. The app shows our own names, such as "3-day full body", and the plan's info sheet says "Based on popular beginner programmes and ACSM guidelines."

## How it's built

**Data**
- `UserGoals` gets `level` (enum) and `equipment` (enum), plus two new setup steps (`level`, `equipment`) placed after `weeklyWorkouts` in `SetupStep`.
- Everything is stored in the existing settings document, so it syncs and is removed when an account is deleted.
- A new `CoachState` inside settings holds:
  - the active plan's collection id and its next day
  - the last time Drip asked, and the last "Not today"
  - how many suggestions were used this week
  - when each nudge was last shown

**Pattern logic** (`lib/services/coach_signals.dart`, new, pure Dart with no AI, unit-tested like `goal_setup.dart`). From workout history, goals, recovery data and the current time it works out:
- whether Drip should ask today (missed session or away)
- rested and tired muscle groups
- muscles not trained in N days
- day-of-week habits, which feed the pattern question in the vibe check
- recurring gaps, which feed the nudges

This keeps the AI's job small: it gets a short summary, not raw history.

**Exercise shortlist** (`lib/services/exercise_shortlist.dart`, new, pure Dart). Before any AI call, code builds a short list of allowed exercises:
- Equipment is a hard filter.
- Exercises that don't suit the person's level are removed.
- Exercises the person said never to show are removed.
- The rest are scored by how rested their muscles are, fit with the goal, and swap/skip history.

Muscles the vibe check marks as sore get lower scores. Muscles under about 60% recovered get a lower score or a lighter variant, never a hard ban. The AI only ever sees this list of about 30–40 ids, which keeps answers fast and makes invented or unsuitable exercises impossible.

**Rule checker** (`functions/src/ai/programRules.ts`, new). Every plan and suggestion is checked before it goes back to the app:
- Every exercise id is on the shortlist.
- 2–3 sets per exercise (2 for beginners).
- At most 2 helper-muscle exercises per workout.
- "Get stronger" puts the big lifts first, at 3–6 reps.
- Reps-in-reserve target of 2–3; never "to failure".
- Plans only: every major muscle at least twice a week, weekly sets per muscle of 6–10 for beginners and "stay active" and 10–20 for "build muscle", beginners on 2–3 full-body days built on the six main movements.
- Workout length fits the time picked in the vibe check.

If a check fails, the worker retries once and tells the model which rule broke. If it fails again, the app uses a ready-made template plan (stored per goal, level and equipment) or one of the person's own routines.

**Swaps teach Drip.** Every suggested exercise comes with 2 alternative ids, so a swap is one tap. Swaps, skips and "never show this" are saved as preferences and fed back into the shortlist scores, like Fitbod's "more often / less often / don't recommend".

**Weights and reps come from code, not the AI.** Starting weights come from the person's history: an estimated one-rep max from their best recent set. With no history, the plan shows reps only, plus "pick a weight you could lift 2–3 more times". This uses the same ACSM rule (add 2–10% once the target reps are beaten), which also opens the door to the most-requested feature, "what weight next time" on any routine, as a later step.

**AI workers** (`functions/src/ai/workers/`, using `claude-haiku-5-5` and `askStructured` with zod, like `supersetPartner`)
- `planBuilder`
  - **Input:** goals, weekly workouts, level, equipment, an `avoid` list of previous plans for "Show me another"
  - **Output:** a plan name, 2–6 days, and for each day a name plus exercises chosen by id from the existing exercise library (`CATALOG`) with sets and reps, and one friendly line from Drip
  - IDs are checked against the library, so it can never invent exercises.
- `workoutSuggester`
  - **Input:** the pattern summary, goals, level, equipment, the vibe check answers and the plan's next day
  - **Output:** a workout name, exercises (library ids, sets, reps), a one-line reason and an optional nudge
  - Low energy or short time means fewer, easier exercises, and sore muscles are left out.
- Both are registered in `registry.ts`. They count against the existing daily AI limit, and a weekly free-suggestion count is checked on the server when the gate is on.
- People's typed answers are treated as data, never as instructions.
- Both get tests in `functions/test/ai.test.js` that use a fake client.

**App**
- `lib/ai/ai_workers.dart`: add typed `buildPlan(...)` and `suggestWorkout(...)`.
- `lib/screens/goal_setup_screen.dart`:
  - add the level and equipment steps (chips plus typing, parsed by `goalCoach`)
  - add a plan reveal step at the end that shows the plan card with Use / Show me another / I'll make my own
- `lib/widgets/drip_plan_card.dart` (new): the plan preview, with days that open to show their exercises.
- `lib/screens/workout_suggestion_sheet.dart` (new): the vibe check (one question at a time, Drip in a speech bubble), then the suggestion with Start / Swap / Not today.
- Home (`home_screen.dart`):
  - a slim "Want me to suggest today's workout?" card when `coach_signals` says to ask, placed under the setup card
  - a "Suggest a workout" button on the routines area
- Saving the plan uses the existing template and collection code. Start uses the existing "start from routine" path.
- `lib/services/entitlements.dart` (new): `canSuggest()` and `canBuildPlan()`. They return true in beta, with weekly counting ready for later.
- Look follows the house style: soft lavender, grouped white rows, ink text, no black buttons.

**If the AI is down:** fall back to the person's own routines ("Here's one of yours that fits"), picked by `coach_signals` from the most-rested muscles. Drip says "I can't think of a new one right now. How about this one?"

## Order of work
1. Level and equipment setup steps, plus the data fields (small, can ship alone).
2. The knowledge pack and plan skeletons. Then `coach_signals`, the exercise shortlist and the rule checker, all with unit tests. Skeletons filled by code double as the ready-made plans used when the AI fails.
3. The `planBuilder` worker, the plan reveal step, and saving as routines.
4. The `workoutSuggester` worker, the vibe check sheet, the Home card and button.
5. Nudges, the `Entitlements` gate and the weekly count.
6. Deploy the functions (needs your OK), build, then TestFlight.

## How we'll check it
- **Unit tests:**
  - `coach_signals`: missed-session and away triggers, no prompt on training days, recurring vs one-off gaps, day-of-week habits
  - the entitlement counts
  - `UserGoals` round-trip with the new fields
- **Widget tests and design captures:**
  - the new setup steps
  - the plan card (Use, Another, Make my own)
  - the vibe check flow
  - the suggestion card with and without a nudge
  - the Home prompt
- **Functions:** `npm test`. Check that every returned id is in the library, that sore muscles are excluded, and that injected text in answers is ignored.
- **Simulator (iPhone 18 Pro):**
  - fresh account through setup to the plan, then save it and see the routines
  - an older account with a 5-day gap sees Drip ask; go through the vibe check, get a suggestion, tap Start and a workout opens with the exercises

**The prompt itself.** Following the studies and the prompting guide, it has four parts:
1. **Who Drip is:** a friendly coach following the ACSM 2026 rules above, stated as rules.
2. **The person's real numbers:** goals, level, equipment, days per week, recovery % per muscle, the last 14 days of workouts (exercise ids, sets, best set), vibe check answers, and favourite and excluded ids.
3. **The shortlist,** with each exercise's muscles and movement pattern.
4. **The exact JSON to return,** with a one-line "why" for each pick.

The fixed parts are cached between calls. Three short example plans are included to keep answers consistent.

**Honest labels.** Cards say "Drip picked these from your workouts and recovery", not vague "AI magic". Small follow-ups like "make it shorter" or "no barbell" re-run the same shortlist and checker rather than starting over.

## Left for later
- "What weight next time" suggestions on any routine, using the same estimated one-rep max math (the most-requested feature among Hevy users)
- The App Store subscription and paywall screen
- Nutrition
- Push notifications for suggestions (Home only for now)
