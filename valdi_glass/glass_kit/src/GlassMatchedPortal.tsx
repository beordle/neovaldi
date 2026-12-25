import { StatefulComponent } from 'valdi_core/src/Component';
import {
  ActiveMatchedFlight,
  GlassGeometryNamespace,
  MatchedAnchor,
  RectSpringState,
  createRectSpring,
  rectSpringSettled,
  stepRectSpring,
} from './GlassMatchedGeometry';
import { glassReducedMotion } from './GlassReducedMotion';

export interface MatchedPortalFrame<Payload = unknown> {
  readonly flight: ActiveMatchedFlight<Payload>;
  readonly rect: MatchedAnchor;
  /** True while still passing through staged waypoints (e.g. liquid bulge / neck), false once homing on live target. */
  readonly inWaypoints: boolean;
  /** Approximate progress 0..1 from launch to target. */
  readonly progress: number;
}

export interface GlassMatchedPortalViewModel<Payload = unknown> {
  readonly namespace: GlassGeometryNamespace;
  /** Renders one flying element inside the portal at its current spring-integrated root-space rectangle. */
  readonly renderFlight: (frame: MatchedPortalFrame<Payload>) => void;
  /** Optional reduced-motion override; defaults to `glassReducedMotion.current`. */
  readonly reducedMotion?: boolean;
}

interface PortalEntry<Payload = unknown> {
  flight: ActiveMatchedFlight<Payload>;
  spring: RectSpringState;
  lastStepMs: number;
}

interface GlassMatchedPortalState {
  tick: number;
}

const FRAME_MS = 16;

/**
 * Overlay portal host for `GlassGeometryNamespace`.
 *
 * Mount this inside an overlay container (e.g. alongside a liquid glass dock so `mergeGroup` fuses
 * seamlessly with the origin capsule). Every active flight runs a 60–120Hz spring homing loop onto
 * the destination slot's live `anchorOf(id)` and hands off automatically on the exact convergence frame.
 */
export class GlassMatchedPortal<Payload = unknown> extends StatefulComponent<
  GlassMatchedPortalViewModel<Payload>,
  GlassMatchedPortalState
> {
  state: GlassMatchedPortalState = { tick: 0 };

  private readonly entries = new Map<string, PortalEntry<Payload>>();
  private unsubscribe: (() => void) | null = null;
  private timer: ReturnType<typeof setTimeout> | null = null;

  onCreate(): void {
    this.bindNamespace(this.viewModel.namespace);
  }

  onViewModelUpdate(prev?: Readonly<GlassMatchedPortalViewModel<Payload>>): void {
    if (prev?.namespace !== this.viewModel.namespace) {
      this.bindNamespace(this.viewModel.namespace);
    }
  }

  onDestroy(): void {
    if (this.unsubscribe) {
      this.unsubscribe();
      this.unsubscribe = null;
    }
    this.stopLoop();
    this.entries.clear();
  }

  private bindNamespace(ns: GlassGeometryNamespace): void {
    if (this.unsubscribe) {
      this.unsubscribe();
      this.unsubscribe = null;
    }
    this.unsubscribe = ns.subscribe(() => this.syncFlights());
    this.syncFlights();
  }

  private syncFlights(): void {
    if (this.isDestroyed()) return;
    const ns = this.viewModel.namespace;
    const active = ns.activeFlights<Payload>();
    const reduced = this.viewModel.reducedMotion ?? glassReducedMotion.current;

    if (reduced && active.length > 0) {
      active.forEach(f => ns.complete(f.id, f.token));
      this.entries.clear();
      this.stopLoop();
      return;
    }

    const activeKeys = new Set<string>();
    const now = Date.now();
    for (const flight of active) {
      activeKeys.add(flight.id);
      const existing = this.entries.get(flight.id);
      if (!existing || existing.flight.token !== flight.token) {
        this.entries.set(flight.id, {
          flight,
          spring: createRectSpring(flight.from, flight.initialVelocity),
          lastStepMs: now,
        });
      }
    }
    for (const id of Array.from(this.entries.keys())) {
      if (!activeKeys.has(id)) {
        this.entries.delete(id);
      }
    }

    if (this.entries.size > 0) {
      this.setState({ tick: this.state.tick + 1 });
      this.ensureLoop();
    } else {
      this.stopLoop();
      this.setState({ tick: this.state.tick + 1 });
    }
  }

  private ensureLoop(): void {
    if (this.timer !== null) return;
    this.timer = setTimeout(() => {
      this.timer = null;
      this.stepAll();
    }, FRAME_MS);
  }

  private stopLoop(): void {
    if (this.timer !== null) {
      clearTimeout(this.timer);
      this.timer = null;
    }
  }

  private resolveTarget(entry: PortalEntry<Payload>, now: number): { target: MatchedAnchor; inWaypoints: boolean; springCfg: ActiveMatchedFlight<Payload>['spring'] } {
    const { flight } = entry;
    let elapsed = Math.max(0, now - flight.startedAtMs);
    for (const wp of flight.waypoints) {
      if (elapsed < wp.durationMs) {
        return {
          target: wp.anchor,
          inWaypoints: true,
          springCfg: wp.spring ?? flight.spring,
        };
      }
      elapsed -= wp.durationMs;
    }
    const live = this.viewModel.namespace.anchorOf(flight.id);
    const target = live ?? flight.fallbackTarget ?? flight.from;
    return { target, inWaypoints: false, springCfg: flight.spring };
  }

  private stepAll(): void {
    if (this.isDestroyed()) return;
    if (this.entries.size === 0) return;

    const now = Date.now();
    const ns = this.viewModel.namespace;
    const completed: Array<{ id: string; token: number }> = [];

    for (const entry of this.entries.values()) {
      const dt = Math.max(0.004, Math.min(0.032, (now - entry.lastStepMs) / 1000));
      entry.lastStepMs = now;
      const { target, inWaypoints, springCfg } = this.resolveTarget(entry, now);
      entry.spring = stepRectSpring(entry.spring, target, dt, springCfg);

      const totalElapsed = now - entry.flight.startedAtMs;
      const hasLiveTarget = ns.anchorOf(entry.flight.id) !== undefined || entry.flight.fallbackTarget !== undefined;
      if (
        totalElapsed >= entry.flight.maxDurationMs ||
        (!inWaypoints && hasLiveTarget && rectSpringSettled(entry.spring, target, springCfg))
      ) {
        completed.push({ id: entry.flight.id, token: entry.flight.token });
      }
    }

    for (const item of completed) {
      this.entries.delete(item.id);
      ns.complete(item.id, item.token);
    }

    this.setState({ tick: this.state.tick + 1 });
    if (this.entries.size > 0) {
      this.ensureLoop();
    }
  }

  onRender(): void {
    if (this.entries.size === 0) return;
    const now = Date.now();
    for (const entry of this.entries.values()) {
      const { target, inWaypoints } = this.resolveTarget(entry, now);
      const totalDist = Math.hypot(
        target.x - entry.flight.from.x,
        target.y - entry.flight.from.y,
      );
      const remDist = Math.hypot(target.x - entry.spring.x, target.y - entry.spring.y);
      const progress = totalDist > 1 ? Math.max(0, Math.min(1, 1 - remDist / totalDist)) : inWaypoints ? 0.35 : 1;
      this.viewModel.renderFlight({
        flight: entry.flight,
        rect: {
          x: entry.spring.x,
          y: entry.spring.y,
          width: entry.spring.width,
          height: entry.spring.height,
          radius: entry.spring.radius,
        },
        inWaypoints,
        progress,
      });
    }
  }
}
