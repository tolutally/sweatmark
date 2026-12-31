import {HttpsError} from "firebase-functions/v2/https";
import {CATALOG} from "./catalog";
import {PATTERNS} from "./coachData";
import type {Goal, Level, Place} from "./coachTypes";

/** Helpers shared by the plan and suggestion workers. */

export const GOALS: readonly Goal[] = ["buildMuscle", "getStronger", "loseFat", "stayActive", "event"];
export const LEVELS: readonly Level[] = ["beginner", "some", "experienced"];
export const PLACES: readonly Place[] = ["gym", "homeSome", "none"];

export const byId = new Map(CATALOG.map((row) => [row[0], row]));

export function levelNumber(level: Level): number {
  return level === "experienced" ? 3 : level === "some" ? 2 : 1;
}

export function record(data: unknown): Record<string, unknown> {
  return (data && typeof data === "object" && !Array.isArray(data) ? data : {}) as Record<string, unknown>;
}

export function oneOf<T extends string>(value: unknown, options: readonly T[], field: string, fallback?: T): T {
  if (typeof value === "string" && (options as readonly string[]).includes(value)) return value as T;
  if (fallback !== undefined && (value === undefined || value === null)) return fallback;
  throw new HttpsError("invalid-argument", `${field} must be one of ${options.join(", ")}`);
}

export function wholeNumber(value: unknown, min: number, max: number, field: string, fallback?: number): number {
  if ((value === undefined || value === null) && fallback !== undefined) return fallback;
  if (typeof value !== "number" || !Number.isInteger(value) || value < min || value > max) {
    throw new HttpsError("invalid-argument", `${field} must be a whole number from ${min} to ${max}`);
  }
  return value;
}

export function idList(value: unknown, field: string, max: number): string[] {
  if (value === undefined || value === null) return [];
  if (!Array.isArray(value) || value.length > max ||
      value.some((id) => typeof id !== "string" || id.length > 120)) {
    throw new HttpsError("invalid-argument", `${field} must be a short list of IDs`);
  }
  return [...new Set(value as string[])];
}

export function goalList(value: unknown): Goal[] {
  if (!Array.isArray(value) || value.length > 2) {
    throw new HttpsError("invalid-argument", "goals must list up to two goals");
  }
  return [...new Set(value.map((g) => oneOf(g, GOALS, "goals")))];
}

export function firstName(value: unknown): string | undefined {
  if (typeof value !== "string") return undefined;
  const name = value.replace(/[<>]/g, "").trim().split(/\s+/)[0];
  return name ? name.slice(0, 40) : undefined;
}

/**
 * The exercises the app offered for each pattern, kept only when they really
 * belong to that pattern, suit the level and fit the place. Patterns the app
 * left empty fall back to the pattern's own options, so a slot can always be
 * filled.
 */
export function allowedByPattern(
  raw: unknown, patterns: Iterable<string>, level: Level, place: Place): Map<string, string[]> {
  const offered = record(raw);
  const max = levelNumber(level);
  const equipment = new Set(PATTERNS.places[place]);
  const out = new Map<string, string[]>();
  for (const name of patterns) {
    const pattern = PATTERNS.patterns[name];
    if (!pattern) continue;
    const fits = new Map(pattern.options
      .filter(([id, l]) => l <= max && equipment.has(byId.get(id)?.[3] ?? ""))
      .map(([id], i) => [id, i]));
    const fromApp = idList(offered[name], `shortlist.${name}`, 12).filter((id) => fits.has(id));
    out.set(name, fromApp.length ? fromApp : [...fits.keys()]);
  }
  return out;
}

export function exerciseName(id: string): string {
  return (byId.get(id)?.[1] ?? id).split(" (also")[0];
}

/** "- gg:quads/dumbbell-goblet-squat: Dumbbell Goblet Squat (Dumbbell)". */
export function describeOptions(
  allowed: Map<string, string[]>, tired: ReadonlySet<string> = new Set()): string {
  const lines: string[] = [];
  for (const [pattern, ids] of allowed) {
    const label = PATTERNS.patterns[pattern]?.label ?? pattern;
    lines.push(`${pattern} (${label})${tired.has(pattern) ? " [tired today: lighter choice, fewer sets]" : ""}:`);
    for (const id of ids) lines.push(`- ${id}: ${exerciseName(id)} (${byId.get(id)?.[3] ?? ""})`);
  }
  return lines.join("\n");
}

/** One short line, under [words] words, without angle brackets. */
export function line(value: unknown, max: number, words: number): string | null {
  if (typeof value !== "string") return null;
  const text = value.replace(/[<>]/g, "").replace(/\s+/g, " ").trim();
  if (!text) return null;
  const cut = text.split(" ");
  const short = cut.length <= words ? text : `${cut.slice(0, words).join(" ").replace(/[,.;:!?]+$/, "")}…`;
  return short.length <= max ? short : `${short.slice(0, max - 1).trimEnd()}…`;
}
