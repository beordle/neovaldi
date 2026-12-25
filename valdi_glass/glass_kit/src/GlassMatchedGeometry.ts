import { GlassAnchor } from './GlassAnchor';
import { GlassStore } from './GlassStore';

/** A screen-space anchor rectangle with optional corner radius for shared-element transitions. */
export interface MatchedAnchor extends GlassAnchor {
  readonly radius?: number;
}

/** Spring parameters for homing a flying element onto a live target anchor. */
export interface MatchedSpringConfig {
  readonly stiffness: number;
  readonly damping: number;
  /** Position tolerance (pts) below which the flight is considered landed. */
  readonly positionEpsilon?: number;
  /** Velocity tolerance (pts/s) below which the flight is considered landed. */
  readonly velocityEpsilon?: number;
}

export const MATCHED_SPRING_LIQUID: MatchedSpringConfig = {
  stiffness: 260,
  damping: 22,
  positionEpsilon: 0.6,
  velocityEpsilon: 8,
};

export const MATCHED_SPRING_SNAPPY: MatchedSpringConfig = {
  stiffness: 340,
  damping: 28,
  positionEpsilon: 0.5,
  velocityEpsilon: 8,
};

export interface RectSpringState {
  x: number;
  y: number;
  width: number;
  height: number;
  radius: number;
  vx: number;
  vy: number;
  vw: number;
  vh: number;
  vr: number;
}

/** Creates an initial spring state positioned at `anchor` with optional launch velocity. */
export function createRectSpring(
  anchor: MatchedAnchor,
  initialVelocity: Partial<Pick<RectSpringState, 'vx' | 'vy' | 'vw' | 'vh' | 'vr'>> = {},
): RectSpringState {
  return {
    x: anchor.x,
    y: anchor.y,
    width: anchor.width,
    height: anchor.height,
    radius: anchor.radius ?? Math.min(anchor.width, anchor.height) * 0.5,
    vx: initialVelocity.vx ?? 0,
    vy: initialVelocity.vy ?? 0,
    vw: initialVelocity.vw ?? 0,
    vh: initialVelocity.vh ?? 0,
    vr: initialVelocity.vr ?? 0,
  };
}

function stepScalar(pos: number, vel: number, target: number, k: number, c: number, dt: number): [number, number] {
  // Semi-implicit Euler sub-stepped for unconditional stability at 60–120Hz.
  const acc = -k * (pos - target) - c * vel;
  const nextVel = vel + acc * dt;
  const nextPos = pos + nextVel * dt;
  return [nextPos, nextVel];
}

/** Advances a 5-DOF rectangle spring (`x, y, width, height, radius`) toward a live target anchor. */
export function stepRectSpring(
  state: RectSpringState,
  target: MatchedAnchor,
  dtSeconds: number,
  config: MatchedSpringConfig = MATCHED_SPRING_LIQUID,
): RectSpringState {
  const clampedDt = Math.max(0.001, Math.min(0.032, dtSeconds));
  const subSteps = clampedDt > 0.012 ? 2 : 1;
  const h = clampedDt / subSteps;
  const k = config.stiffness;
  const c = config.damping;
  const targetRadius = target.radius ?? Math.min(target.width, target.height) * 0.5;

  let { x, y, width, height, radius, vx, vy, vw, vh, vr } = state;
  for (let i = 0; i < subSteps; i++) {
    [x, vx] = stepScalar(x, vx, target.x, k, c, h);
    [y, vy] = stepScalar(y, vy, target.y, k, c, h);
    [width, vw] = stepScalar(width, vw, target.width, k, c, h);
    [height, vh] = stepScalar(height, vh, target.height, k, c, h);
    [radius, vr] = stepScalar(radius, vr, targetRadius, k, c, h);
  }
  return {
    x,
    y,
    width: Math.max(1, width),
    height: Math.max(1, height),
    radius: Math.max(0, radius),
    vx,
    vy,
    vw,
    vh,
    vr,
  };
}

/** Returns true when `state` has converged onto `target` within position and velocity tolerances. */
export function rectSpringSettled(
  state: RectSpringState,
  target: MatchedAnchor,
  config: MatchedSpringConfig = MATCHED_SPRING_LIQUID,
): boolean {
  const pEps = config.positionEpsilon ?? 0.6;
  const vEps = config.velocityEpsilon ?? 8;
  const targetRadius = target.radius ?? Math.min(target.width, target.height) * 0.5;
  return (
    Math.abs(state.x - target.x) <= pEps &&
    Math.abs(state.y - target.y) <= pEps &&
    Math.abs(state.width - target.width) <= pEps &&
    Math.abs(state.height - target.height) <= pEps &&
    Math.abs(state.radius - targetRadius) <= pEps &&
    Math.abs(state.vx) <= vEps &&
    Math.abs(state.vy) <= vEps &&
    Math.abs(state.vw) <= vEps &&
    Math.abs(state.vh) <= vEps
  );
}

/** Optional staged pre-homing waypoint (e.g. liquid bulge -> neck before homing onto live target). */
export interface MatchedWaypoint {
  readonly anchor: MatchedAnchor;
  readonly durationMs: number;
  readonly spring?: MatchedSpringConfig;
}

export interface MatchedFlightRequest<Payload = unknown> {
  /** Shared geometry id matching the destination slot's `reportAnchor(id, ...)`. */
  readonly id: string;
  /** Starting screen-space rectangle (e.g. inside the composer pill or a thumbnail). */
  readonly from: MatchedAnchor;
  /** Fallback target if the destination slot has not reported its live anchor yet. */
  readonly fallbackTarget?: MatchedAnchor;
  /** Optional launch velocity (pts/s) for organic momentum (e.g. upward pop out of composer). */
  readonly initialVelocity?: Partial<Pick<RectSpringState, 'vx' | 'vy' | 'vw' | 'vh' | 'vr'>>;
  /** Optional intermediate waypoints (e.g. bulge + liquid neck) before homing onto the live anchor. */
  readonly waypoints?: readonly MatchedWaypoint[];
  /** Spring used while homing onto the live target anchor. */
  readonly spring?: MatchedSpringConfig;
  /** Optional liquid glass merge group so the flying element fuses with its origin surface. */
  readonly mergeGroup?: number;
  /** Hard safety cap (ms) after which the flight always hands off to the destination slot. */
  readonly maxDurationMs?: number;
  /** Domain payload passed to the portal's renderer (e.g. message text, image URI). */
  readonly payload: Payload;
}

export interface ActiveMatchedFlight<Payload = unknown> {
  readonly id: string;
  readonly token: number;
  readonly from: MatchedAnchor;
  readonly fallbackTarget?: MatchedAnchor;
  readonly waypoints: readonly MatchedWaypoint[];
  readonly spring: MatchedSpringConfig;
  readonly mergeGroup?: number;
  readonly maxDurationMs: number;
  readonly payload: Payload;
  readonly startedAtMs: number;
  readonly initialVelocity?: Partial<Pick<RectSpringState, 'vx' | 'vy' | 'vw' | 'vh' | 'vr'>>;
}

export interface GeometryNamespaceSnapshot {
  readonly revision: number;
  readonly activeIds: readonly string[];
}

/**
 * Shared geometry namespace (analogous to SwiftUI `@Namespace`).
 *
 * Destination slots continuously report their live root-space `MatchedAnchor` via `reportAnchor(id, rect)`,
 * even while scrolling or reflowing. Active flights launched via `launch(...)` home onto the live anchor
 * inside `GlassMatchedPortal` and hand off pixel-perfectly on the exact convergence frame.
 */
export class GlassGeometryNamespace extends GlassStore<GeometryNamespaceSnapshot> {
  private readonly anchors = new Map<string, MatchedAnchor>();
  private readonly flights = new Map<string, ActiveMatchedFlight<unknown>>();
  private nextToken = 1;
  private revision = 0;

  constructor() {
    super({ revision: 0, activeIds: [] });
  }

  private publish(): void {
    this.revision += 1;
    this.set({
      revision: this.revision,
      activeIds: Array.from(this.flights.keys()),
    });
  }

  /** Reports or updates the live root-space rectangle of a destination slot. */
  reportAnchor(id: string, anchor: MatchedAnchor): void {
    const prev = this.anchors.get(id);
    if (
      prev &&
      Math.abs(prev.x - anchor.x) < 0.25 &&
      Math.abs(prev.y - anchor.y) < 0.25 &&
      Math.abs(prev.width - anchor.width) < 0.25 &&
      Math.abs(prev.height - anchor.height) < 0.25 &&
      prev.radius === anchor.radius
    ) {
      return;
    }
    this.anchors.set(id, anchor);
  }

  /** Clears a destination slot's anchor when unmounted. */
  clearAnchor(id: string): void {
    this.anchors.delete(id);
  }

  /** Returns the latest live root-space anchor for `id`, if reported. */
  anchorOf(id: string): MatchedAnchor | undefined {
    return this.anchors.get(id);
  }

  /** Returns true while a portal flight owns visual presentation for `id` (destination should hold space at opacity 0). */
  isInFlight(id: string): boolean {
    return this.flights.has(id);
  }

  /** Returns all currently active flights. */
  activeFlights<Payload = unknown>(): readonly ActiveMatchedFlight<Payload>[] {
    return Array.from(this.flights.values()) as ActiveMatchedFlight<Payload>[];
  }

  /** Starts (or replaces) a shared-element flight for `request.id`. */
  launch<Payload>(request: MatchedFlightRequest<Payload>, nowMs: number = Date.now()): number {
    const token = this.nextToken++;
    const flight: ActiveMatchedFlight<Payload> = {
      id: request.id,
      token,
      from: request.from,
      fallbackTarget: request.fallbackTarget,
      waypoints: request.waypoints ?? [],
      spring: request.spring ?? MATCHED_SPRING_LIQUID,
      mergeGroup: request.mergeGroup,
      maxDurationMs: request.maxDurationMs ?? 900,
      payload: request.payload,
      startedAtMs: nowMs,
      initialVelocity: request.initialVelocity,
    };
    this.flights.set(request.id, flight as ActiveMatchedFlight<unknown>);
    this.publish();
    return token;
  }

  /** Completes and removes a flight if its token still matches (safe against rapid re-launches). */
  complete(id: string, token?: number): void {
    const existing = this.flights.get(id);
    if (!existing) return;
    if (token !== undefined && existing.token !== token) return;
    this.flights.delete(id);
    this.publish();
  }

  /** Cancels all active flights immediately. */
  clearAllFlights(): void {
    if (this.flights.size === 0) return;
    this.flights.clear();
    this.publish();
  }
}
