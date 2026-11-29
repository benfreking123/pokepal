import { readFile } from "node:fs/promises";
import path from "node:path";
import type { FastifyInstance } from "fastify";
import { DEFAULT_MACROS, MacrosConfigSchema, type MacrosConfig } from "../../shared/macros";
import type { Config } from "../config";
import { writeAtomic } from "../overlay/write";
import { pcOnly } from "./guard";

/** Lives next to overlay.json in the save's PokePal folder, the one place the game mod already reads. */
export const macrosFile = (battleStateFile: string) => path.join(path.dirname(battleStateFile), "macros.json");

async function load(file: string): Promise<{ config: MacrosConfig; saved: boolean }> {
  try {
    const parsed = MacrosConfigSchema.safeParse(JSON.parse(await readFile(file, "utf8")));
    if (parsed.success) return { config: parsed.data, saved: true };
  } catch {
    // missing or unreadable: fall through to the defaults
  }
  return { config: DEFAULT_MACROS, saved: false };
}

export async function seedMacros(config: Config): Promise<void> {
  if (!config.battleStateFile) return;
  const file = macrosFile(config.battleStateFile);
  if (!(await load(file)).saved) await writeAtomic(file, JSON.stringify(DEFAULT_MACROS, null, 2));
}

export function registerMacrosRoutes(app: FastifyInstance, config: Config) {
  app.get("/api/macros", async (_req, reply) => {
    reply.header("cache-control", "no-store");
    if (!config.battleStateFile) return { config: DEFAULT_MACROS, saved: false, file: null };
    const file = macrosFile(config.battleStateFile);
    return { ...(await load(file)), file };
  });

  app.put("/api/macros", { preHandler: pcOnly }, async (req, reply) => {
    if (!config.battleStateFile) return reply.code(409).send({ error: "No save folder is configured yet, so there is nowhere for the game to read macros from." });
    const parsed = MacrosConfigSchema.safeParse(req.body);
    if (!parsed.success) return reply.code(400).send({ error: parsed.error.issues.map((i) => `${i.path.join(".")}: ${i.message}`).join("; ") });
    const file = macrosFile(config.battleStateFile);
    await writeAtomic(file, JSON.stringify(parsed.data, null, 2));
    return { config: parsed.data, saved: true, file };
  });
}
