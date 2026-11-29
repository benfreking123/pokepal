import { expect, it } from "vitest";
import { DEFAULT_MACROS } from "../shared/macros";
import { duplicateKeys, keyFromEvent } from "../web/tabs/MacrosTab";

it("maps keyboard codes to macro keys", () => {
  expect(keyFromEvent({ code: "KeyM" })).toBe("M");
  expect(keyFromEvent({ code: "Digit4" })).toBe("4");
  expect(keyFromEvent({ code: "Numpad7" })).toBe("7");
  expect(keyFromEvent({ code: "F10" })).toBe("F10");
  expect(keyFromEvent({ code: "Space" })).toBeNull();
  expect(keyFromEvent({ code: "ShiftLeft" })).toBeNull();
});

it("flags only enabled macros that share a key", () => {
  const cfg = structuredClone(DEFAULT_MACROS);
  cfg.macros[1].key = cfg.macros[0].key;
  expect([...duplicateKeys(cfg)]).toEqual(["1"]);
  cfg.macros[1].enabled = false;
  expect(duplicateKeys(cfg).size).toBe(0);
});
