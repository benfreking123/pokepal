import { mkdtemp, readFile, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import Fastify from "fastify";
import { beforeEach, expect, it } from "vitest";
import { DEFAULT_MACROS, MacrosConfigSchema, isValidKey, RESERVED_KEYS } from "../shared/macros";
import { ConfigSchema } from "../server/config";
import { macrosFile, registerMacrosRoutes, seedMacros } from "../server/routes/macros";

let app: ReturnType<typeof Fastify>;
let config: ReturnType<typeof ConfigSchema.parse>;
let file: string;

beforeEach(async () => {
  const root = await mkdtemp(path.join(os.tmpdir(), "pokepal-macros-"));
  config = ConfigSchema.parse({ battleStateFile: path.join(root, "PokePal", "battle_state.json") });
  file = macrosFile(config.battleStateFile!);
  app = Fastify();
  registerMacrosRoutes(app, config);
  await app.ready();
});

const valid = () => structuredClone(DEFAULT_MACROS);

it("accepts the defaults", () => {
  expect(MacrosConfigSchema.safeParse(DEFAULT_MACROS).success).toBe(true);
});

it("rejects reserved and unsupported keys", () => {
  for (const k of RESERVED_KEYS) expect(isValidKey(k), k).toBe(false);
  for (const k of ["F10", "F11", "1", "0", "M"]) expect(isValidKey(k), k).toBe(true);
  expect(isValidKey("Z0")).toBe(false);
  expect(isValidKey("F2")).toBe(false);
  expect(isValidKey("@")).toBe(false);
  expect(isValidKey("")).toBe(false);
});

it("rejects out-of-range steps, empty macros and duplicate enabled keys", () => {
  const bad = (mut: (c: ReturnType<typeof valid>) => void) => { const c = valid(); mut(c); return MacrosConfigSchema.safeParse(c).success; };
  expect(bad((c) => { c.macros[1].steps = [{ type: "switch_to", slot: 7 }]; })).toBe(false);
  expect(bad((c) => { c.macros[1].steps = [{ type: "use_move", move: 5, next: false }]; })).toBe(false);
  expect(bad((c) => { c.macros[0].steps = []; })).toBe(false);
  expect(bad((c) => { c.macros[0].steps = [{ type: "wait", frames: 601 }]; })).toBe(false);
  expect(bad((c) => { c.macros[1].key = c.macros[0].key; })).toBe(false);
  expect(bad((c) => { c.macros[1].key = c.macros[0].key; c.macros[1].enabled = false; })).toBe(true);
});

it("serves defaults until something is saved, then the saved file", async () => {
  const first = (await app.inject("/api/macros")).json();
  expect(first).toMatchObject({ saved: false, file });
  expect(first.config).toEqual(DEFAULT_MACROS);

  const next = valid();
  next.macros[0].key = "F11";
  const put = await app.inject({ method: "PUT", url: "/api/macros", payload: next });
  expect(put.statusCode).toBe(200);
  expect(JSON.parse(await readFile(file, "utf8")).macros[0].key).toBe("F11");
  expect((await app.inject("/api/macros")).json()).toMatchObject({ saved: true });
});

it("rejects an invalid save with a readable error and keeps the old file", async () => {
  await app.inject({ method: "PUT", url: "/api/macros", payload: valid() });
  const bad = valid();
  bad.macros[0].key = "F7";
  const res = await app.inject({ method: "PUT", url: "/api/macros", payload: bad });
  expect(res.statusCode).toBe(400);
  expect(res.json().error).toContain("macros.0.key");
  expect(JSON.parse(await readFile(file, "utf8")).macros[0].key).toBe("1");
});

it("refuses writes from the LAN", async () => {
  const res = await app.inject({ method: "PUT", url: "/api/macros", payload: valid(), remoteAddress: "192.168.1.30" });
  expect(res.statusCode).toBe(403);
});

it("seeds defaults once, never over an existing file, and replaces a corrupt one", async () => {
  await seedMacros(config);
  expect(JSON.parse(await readFile(file, "utf8"))).toEqual(DEFAULT_MACROS);
  const custom = valid();
  custom.enabled = false;
  await writeFile(file, JSON.stringify(custom));
  await seedMacros(config);
  expect(JSON.parse(await readFile(file, "utf8")).enabled).toBe(false);
  await writeFile(file, "{ nope");
  await seedMacros(config);
  expect(JSON.parse(await readFile(file, "utf8"))).toEqual(DEFAULT_MACROS);
});

it("has nowhere to save without a save folder", async () => {
  const bare = Fastify();
  registerMacrosRoutes(bare, ConfigSchema.parse({}));
  const res = await bare.inject({ method: "PUT", url: "/api/macros", payload: valid() });
  expect(res.statusCode).toBe(409);
});
