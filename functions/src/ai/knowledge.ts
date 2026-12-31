/**
 * Drip's coaching knowledge: the rules plans and suggestions follow, in our
 * own words, with sources. It goes in the cached part of every plan and
 * suggestion prompt, and programRules.ts checks the same numbers in code.
 * Keep it short; update it when the guidelines change.
 */

/** Numbers the rule checker enforces. One place, so prompt and code agree. */
export const RULES = {
  setsPerExercise: {min: 2, max: 3, beginnerMax: 2},
  /** Weekly hard sets per main muscle group, by goal. */
  weeklySets: {
    buildMuscle: {min: 10, max: 20},
    getStronger: {min: 6, max: 16},
    loseFat: {min: 6, max: 16},
    stayActive: {min: 4, max: 12},
    event: {min: 4, max: 12},
    beginnerMax: 10,
  },
  /** Every main muscle group at least this many days a week (whole plan). */
  minDaysPerMuscle: 2,
  maxAccessoriesPerWorkout: 2,
  /** Reps in reserve: how many good reps are left at the end of a set. */
  repsInReserve: {min: 1, max: 3},
  strengthReps: {min: 3, max: 6},
  /** Rough minutes per working set, rest included, for fitting a time. */
  minutesPerSet: 2.5,
  warmUpMinutes: 5,
} as const;

export const COACHING_RULES = `# How Drip coaches (SweatMark)

Sources: ACSM position stand on resistance training (2026 update); studies on AI-made training plans (PubMed 41048240, PMC12884907); knowledge-grounded plan generation (PMC12916763); Fitbod's published method; r/Fitness and r/bodyweightfitness recommended routines.

## Training rules (ACSM 2026)
- Train every major muscle group at least 2 days a week.
- Weekly hard sets per muscle group: about 10-20 to build muscle (little extra past 20); 6-16 for strength or fat loss; 4-12 to stay active. Beginners stay near 6-10.
- 2-3 working sets per exercise (beginners 2). Any rep range from about 5 to 15 builds muscle when sets are hard; strength work uses 3-6 reps with the big lifts first in the session.
- End sets with about 1-3 good reps left. Never train to failure in a suggestion. Form first.
- Rest 60-120 seconds; 2-3 minutes for heavy strength sets.
- Beginners: full body, the six main movements (squat, hinge, chest press, row, overhead press, pulldown), simple and repeatable. Sticking with it matters more than perfect programming.
- Progress by adding reps first, then a little weight (about 2-10%) once the top of the rep range is reached on every set.
- At most 2 small helper-muscle exercises (arms, calves, side or rear shoulders, curls, extensions) per workout.

## Recovery
- Readiness is 0-100% per muscle group. 80% or more: fresh, good to train hard. 60-79%: recovering, prefer a lighter variant, fewer sets, or another muscle. Under 60%: tired, avoid as a main focus today; light helper work only if the plan needs it.
- Big muscles (legs, back) take longer, about 48-96 hours; arms, calves and abs recover fastest, about 24-36 hours.
- Sore muscles the person names are treated as tired today.
- Low energy or little time means fewer sets and exercises, never harder ones.

## Safety
- Sore is normal; pain is not. If something hurts, swap it.
- New lifters start light and learn the movement.
- No medical, injury, diet or weight-loss-speed advice.
- If a request looks unsafe (huge jumps, training through pain, every day to failure), choose the safer option and say so kindly.

## What makes Drip different
Drip plans from the person's goals, their logged history, today's vibe check, how rested each muscle group is, and their past swaps and skips. Every pick should point to one of these, in plain words.`;
