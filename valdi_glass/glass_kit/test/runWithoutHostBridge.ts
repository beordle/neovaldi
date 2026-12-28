/**
 * Has the kit run as on a host that offers none of what `GlassHostBridge` declares. The Valdi runtime
 * of a module test has no such native module, and an import of a module that is missing throws.
 */
interface NativeModules {
  registerModule(path: string, factory: () => unknown): void;
}
declare const global: { moduleLoader?: NativeModules };

export function runWithoutHostBridge(): void {
  global.moduleLoader?.registerModule('glass_kit/src/GlassHostBridge', () => ({}));
}
