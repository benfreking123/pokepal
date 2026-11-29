import { z } from "zod";

/** Keys Reborn already uses (Controls.rb / Scene_Map): F1 controls, F3-F5 item hotkeys, F6-F9, F12 reset, and the movement/action letters. */
/** F1 settings, F2 FPS and F12 reset are taken by mkxp-z itself; F3-F9 by Reborn (Controls.rb / Utilities.rb / Scene_Map). */
export const RESERVED_KEYS = ["F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F12", "Q", "W", "A", "S", "D", "X", "Z", "C"] as const;
/** F10 is also a profiler key when the game runs with $DEBUG. */
export const FUNCTION_KEYS = ["F10", "F11"] as const;
export const BUTTONS = ["C", "B", "A", "X", "Y", "Z", "L", "R", "UP", "DOWN", "LEFT", "RIGHT"] as const;

const reserved = new Set<string>(RESERVED_KEYS);
export const isValidKey = (k: string) => !reserved.has(k) && (/^[0-9A-Z]$/.test(k) || (FUNCTION_KEYS as readonly string[]).includes(k));

const slot = z.number().int().min(1).max(6);

export const MacroStepSchema = z.discriminatedUnion("type", [
  z.object({ type: z.literal("flee") }),
  z.object({ type: z.literal("switch_to"), slot }),
  z.object({ type: z.literal("use_move"), move: z.number().int().min(1).max(4), next: z.boolean() }),
  z.object({ type: z.literal("take_item"), slot }),
  z.object({ type: z.literal("press"), button: z.enum(BUTTONS) }),
  z.object({ type: z.literal("wait"), frames: z.number().int().min(1).max(600) }),
]);
export type MacroStep = z.infer<typeof MacroStepSchema>;
export type MacroStepType = MacroStep["type"];

export const MacroSchema = z.object({
  id: z.string().min(1).max(40),
  name: z.string().max(60),
  key: z.string().refine(isValidKey, "unsupported or reserved key"),
  enabled: z.boolean(),
  steps: z.array(MacroStepSchema).min(1).max(32),
});
export type Macro = z.infer<typeof MacroSchema>;

export const MacrosConfigSchema = z
  .object({ version: z.literal(1), enabled: z.boolean(), macros: z.array(MacroSchema).max(24) })
  .superRefine((cfg, ctx) => {
    const seen = new Map<string, number>();
    cfg.macros.forEach((m, i) => {
      if (!m.enabled) return;
      if (seen.has(m.key)) ctx.addIssue({ code: "custom", path: ["macros", i, "key"], message: `key ${m.key} is already used by another enabled macro` });
      seen.set(m.key, i);
    });
  });
export type MacrosConfig = z.infer<typeof MacrosConfigSchema>;

export const DEFAULT_MACROS: MacrosConfig = {
  version: 1,
  enabled: true,
  macros: [
    { id: "run", name: "Run", key: "1", enabled: true, steps: [{ type: "flee" }] },
    { id: "swap-2", name: "Swap to slot 2, then move 1", key: "2", enabled: true, steps: [{ type: "switch_to", slot: 2 }, { type: "use_move", move: 1, next: true }] },
    { id: "take-2", name: "Take slot 2's item", key: "3", enabled: true, steps: [{ type: "take_item", slot: 2 }] },
  ],
};

export function describeStep(s: MacroStep): string {
  switch (s.type) {
    case "flee": return "Run from battle";
    case "switch_to": return `Switch to party slot ${s.slot}`;
    case "use_move": return s.next ? `Use move ${s.move} at its next turn` : `Use move ${s.move} now`;
    case "take_item": return `Take held item from slot ${s.slot}`;
    case "press": return `Press ${s.button}`;
    case "wait": return `Wait ${s.frames} frames`;
  }
}
