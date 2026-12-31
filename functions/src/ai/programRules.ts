import {CATALOG} from "./catalog";
import {PATTERNS} from "./coachData";
import type {Goal, Level} from "./coachTypes";
import {RULES} from "./knowledge";

/** One exercise in a plan day or a suggested workout. */
export interface ProgramExercise {
  id: string;
  sets: number;
  repsLow: number;
  repsHigh: number;
  /** reps are minutes (cardio). */
  minutes?: boolean;
}

export interface ProgramWorkout {
  name: string;
  exercises: ProgramExercise[];
}

export interface RuleContext {
  level: Level;
  goals: Goal[];
  /** Ids the app allowed (the shortlist). Anything else is refused. */
  allowed: ReadonlySet<string>;
  /** Minutes they have today (suggestions only). */
  minutes?: number;
  /** Whole weekly plan (checks weekly volume and frequency) or one workout. */
  plan: boolean;
  /**
   * Workouts a week. When the plan has fewer workouts (A/B alternating over
   * three days), the week is checked as A, B, A.
   */
  daysPerWeek?: number;
}

const byId = new Map(CATALOG.map((row) => [row[0], row]));
const patternOf = new Map<string, string>();
for (const [name, p] of Object.entries(PATTERNS.patterns)) {
  for (const [id] of p.options) if (!patternOf.has(id)) patternOf.set(id, name);
}

/** Big areas the weekly checks look at, from library muscle names. */
export function areaOf(muscle: string): string | null {
  const m = muscle.toLowerCase();
  if (/chest|pec/.test(m)) return "chest";
  if (/back|lat|trap/.test(m)) return "back";
  if (/shoulder|delt/.test(m)) return "shoulders";
  if (/quad|hamstring|glute|calf|calves|adductor|abductor|leg/.test(m)) return "legs";
  return null;
}

function areasOf(id: string): string[] {
  const pattern = PATTERNS.patterns[patternOf.get(id) ?? ""];
  const muscles = pattern ? pattern.muscles : [byId.get(id)?.[2] ?? ""];
  // A pattern's first two muscles are the ones it really trains.
  return [...new Set(muscles.slice(0, 2).map(areaOf).filter((a): a is string => !!a))];
}

function isAccessory(id: string): boolean {
  return PATTERNS.patterns[patternOf.get(id) ?? ""]?.accessory === true;
}

/** Rough minutes for a workout: warm-up plus time per set, cardio as given. */
export function estimateMinutes(w: ProgramWorkout): number {
  let total: number = RULES.warmUpMinutes;
  for (const e of w.exercises) {
    total += e.minutes ? e.repsHigh : e.sets * RULES.minutesPerSet;
  }
  return Math.round(total);
}

/**
 * Checks a plan or a suggestion against Drip's rules. Returns each broken
 * rule in plain words (empty when all is well), so a retry can name it.
 */
export function checkProgram(workouts: ProgramWorkout[], ctx: RuleContext): string[] {
  const problems: string[] = [];
  const beginner = ctx.level === "beginner";
  const maxSets = beginner ? RULES.setsPerExercise.beginnerMax : RULES.setsPerExercise.max;
  if (workouts.length === 0) return ["The plan has no workouts."];
  for (const w of workouts) {
    if (w.exercises.length === 0) problems.push(`"${w.name}" has no exercises.`);
    const seen = new Set<string>();
    let accessories = 0;
    for (const e of w.exercises) {
      if (!ctx.allowed.has(e.id) || !byId.has(e.id)) {
        problems.push(`"${e.id}" is not on the allowed list. Only use ids from the list.`);
        continue;
      }
      if (seen.has(e.id)) problems.push(`"${w.name}" uses ${e.id} twice.`);
      seen.add(e.id);
      if (isAccessory(e.id)) accessories++;
      if (e.minutes) continue;
      if (e.sets < 1 || e.sets > maxSets) {
        problems.push(`${e.id} has ${e.sets} sets; use 1-${maxSets}${beginner ? " for a beginner" : ""}.`);
      }
      if (e.repsLow < 1 || e.repsHigh > 30 || e.repsLow > e.repsHigh) {
        problems.push(`${e.id} has a rep range of ${e.repsLow}-${e.repsHigh}; use a sensible range such as 6-12.`);
      }
    }
    if (accessories > RULES.maxAccessoriesPerWorkout) {
      problems.push(`"${w.name}" has ${accessories} small helper-muscle exercises; use at most ${RULES.maxAccessoriesPerWorkout}.`);
    }
    if (ctx.goals[0] === "getStronger" && w.exercises.length > 1) {
      const firstMain = w.exercises.findIndex((e) => PATTERNS.patterns[patternOf.get(e.id) ?? ""]?.main);
      const firstAccessory = w.exercises.findIndex((e) => isAccessory(e.id));
      if (firstAccessory !== -1 && firstMain !== -1 && firstAccessory < firstMain) {
        problems.push(`"${w.name}": for getting stronger, put the big lifts before helper exercises.`);
      }
    }
    if (ctx.minutes && estimateMinutes(w) > ctx.minutes + 10) {
      problems.push(`"${w.name}" takes about ${estimateMinutes(w)} minutes; they have ${ctx.minutes}. Use fewer sets or exercises.`);
    }
  }
  if (!ctx.plan) return problems;

  // Weekly checks for a whole plan, alternating workouts laid out as a week.
  const perWeek = Math.max(workouts.length, ctx.daysPerWeek ?? 0);
  const week = Array.from({length: perWeek}, (_, i) => workouts[i % workouts.length]);
  const sets = new Map<string, number>();
  const days = new Map<string, number>();
  for (const w of week) {
    const today = new Set<string>();
    for (const e of w.exercises) {
      if (e.minutes || !byId.has(e.id)) continue;
      for (const a of areasOf(e.id)) {
        sets.set(a, (sets.get(a) ?? 0) + e.sets);
        today.add(a);
      }
    }
    for (const a of today) days.set(a, (days.get(a) ?? 0) + 1);
  }
  const goal = ctx.goals[0] ?? "stayActive";
  const range = RULES.weeklySets[goal];
  const max = beginner ? Math.min(range.max, RULES.weeklySets.beginnerMax + 4) : range.max;
  const strengthDays = week.filter((w) => w.exercises.some((e) => !e.minutes)).length;
  for (const area of ["chest", "back", "legs"]) {
    const n = sets.get(area) ?? 0;
    const d = days.get(area) ?? 0;
    // Two strength days a week can only train each area twice.
    if (strengthDays >= 2 && d < RULES.minDaysPerMuscle) {
      problems.push(`${area} is trained ${d} day(s) a week; train it at least ${RULES.minDaysPerMuscle}.`);
    }
    // Legs and back are several muscles, so they carry more sets than chest.
    const scale = area === "legs" ? 2 : area === "back" ? 1.5 : 1;
    const cap = Math.round(max * scale);
    if (n > cap + 2) problems.push(`${area} gets ${n} sets a week; keep it under about ${cap}.`);
  }
  return problems;
}
