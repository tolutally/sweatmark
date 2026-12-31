/** Shapes of assets/coach/*.json, shared by the plan and suggestion workers. */

export type Place = "gym" | "homeSome" | "none";
export type Level = "beginner" | "some" | "experienced";
export type Goal = "buildMuscle" | "getStronger" | "loseFat" | "stayActive" | "event";

export interface CoachPattern {
  label: string;
  /** One of the six big movements every plan is built around. */
  main: boolean;
  /** Small helper muscles: at most two of these per workout. */
  accessory?: boolean;
  muscles: string[];
  /** [exercise id, lowest level it suits: 1 new, 2 some, 3 experienced]. */
  options: [string, number][];
}

export interface CoachPatterns {
  release: string;
  patterns: Record<string, CoachPattern>;
  /** Equipment allowed in each place, as named in the exercise library. */
  places: Record<Place, string[]>;
}

export interface SkeletonSlot {
  pattern: string;
  sets: number;
  reps: [number, number];
  /** Rest between sets, in seconds. */
  rest: number;
  /** The last set goes for as many good reps as possible (stop 1-2 short). */
  lastSetPlus?: boolean;
  /** Superset with the slot at this index. */
  pairWith?: number;
  /** reps are minutes (cardio). */
  minutes?: boolean;
}

export interface Skeleton {
  id: string;
  name: string;
  goals: Goal[];
  levels: Level[];
  places: Place[];
  /** Workouts a week. */
  days: number;
  /** Fewest days a week it still works for. */
  minDays?: number;
  /** Workouts alternate (A/B/A, B/A/B) rather than one per day. */
  rotate?: boolean;
  pairs?: boolean;
  cardioNote?: string;
  /** The programme it's modelled on; for notes and sources, not the app UI. */
  basedOn: string;
  workouts: {name: string; slots: SkeletonSlot[]}[];
}

export interface CoachSkeletons {
  release: string;
  skeletons: Skeleton[];
}
