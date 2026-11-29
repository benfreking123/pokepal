import { useCallback, useEffect, useState, type KeyboardEvent } from "react";
import { BUTTONS, DEFAULT_MACROS, FUNCTION_KEYS, RESERVED_KEYS, describeStep, isValidKey, type Macro, type MacroStep, type MacroStepType, type MacrosConfig } from "../../shared/macros";
import { getJson, sendJson } from "../api";

interface Reply { config: MacrosConfig; saved: boolean; file: string | null }

const STEP_LABELS: Record<MacroStepType, string> = {
  flee: "Run from battle",
  switch_to: "Switch to party slot",
  use_move: "Use move",
  take_item: "Take held item from slot",
  press: "Press button",
  wait: "Wait frames",
};
const NEW_STEP: Record<MacroStepType, MacroStep> = {
  flee: { type: "flee" },
  switch_to: { type: "switch_to", slot: 2 },
  use_move: { type: "use_move", move: 1, next: false },
  take_item: { type: "take_item", slot: 2 },
  press: { type: "press", button: "C" },
  wait: { type: "wait", frames: 10 },
};

export function keyFromEvent(e: Pick<globalThis.KeyboardEvent, "code">): string | null {
  const m = /^(?:Key([A-Z])|Digit([0-9])|Numpad([0-9])|(F\d{1,2}))$/.exec(e.code);
  return m ? (m[1] ?? m[2] ?? m[3] ?? m[4]) : null;
}

export function duplicateKeys(cfg: MacrosConfig): Set<string> {
  const seen = new Set<string>();
  const dup = new Set<string>();
  for (const m of cfg.macros) if (m.enabled) (seen.has(m.key) ? dup : seen).add(m.key);
  return dup;
}

const slotOptions = [1, 2, 3, 4, 5, 6];

function StepEditor({ step, onChange }: { step: MacroStep; onChange: (s: MacroStep) => void }) {
  const num = (v: string) => Number(v);
  switch (step.type) {
    case "switch_to":
    case "take_item":
      return <select aria-label="Party slot" value={step.slot} onChange={(e) => onChange({ ...step, slot: num(e.target.value) })}>{slotOptions.map((n) => <option key={n} value={n}>{n}</option>)}</select>;
    case "use_move":
      return (
        <>
          <select aria-label="Move" value={step.move} onChange={(e) => onChange({ ...step, move: num(e.target.value) })}>{[1, 2, 3, 4].map((n) => <option key={n} value={n}>{n}</option>)}</select>
          <label className="macro-check"><input type="checkbox" checked={step.next} onChange={(e) => onChange({ ...step, next: e.target.checked })} /> at that Pokémon's next turn</label>
        </>
      );
    case "press":
      return <select aria-label="Button" value={step.button} onChange={(e) => onChange({ ...step, button: e.target.value as typeof step.button })}>{BUTTONS.map((b) => <option key={b}>{b}</option>)}</select>;
    case "wait":
      return <input aria-label="Frames" type="number" min={1} max={600} value={step.frames} onChange={(e) => onChange({ ...step, frames: Math.min(600, Math.max(1, num(e.target.value) || 1)) })} />;
    default:
      return null;
  }
}

function KeyPicker({ value, onChange, clash }: { value: string; onChange: (k: string) => void; clash: boolean }) {
  const [listening, setListening] = useState(false);
  const [note, setNote] = useState<string | null>(null);
  const onKey = (e: KeyboardEvent<HTMLButtonElement>) => {
    if (!listening) return;
    e.preventDefault();
    if (e.code === "Escape") { setListening(false); setNote(null); return; }
    const k = keyFromEvent(e.nativeEvent);
    if (!k) { setNote("That key can't be used."); return; }
    if (!isValidKey(k)) {
      setNote((RESERVED_KEYS as readonly string[]).includes(k) ? `${k} is used by Reborn.` : `Only 0-9, A-Z, ${FUNCTION_KEYS.join(", ")} work.`);
      return;
    }
    onChange(k);
    setListening(false);
    setNote(null);
  };
  return (
    <span className="macro-key">
      <button type="button" className={`macro-keycap${listening ? " listening" : ""}${clash ? " clash" : ""}`} onClick={() => { setListening(true); setNote(null); }} onKeyDown={onKey} onBlur={() => setListening(false)} aria-label={`Hotkey ${value}`}>
        {listening ? "Press a key…" : value}
      </button>
      {note ? <small className="macro-note" role="status">{note}</small> : null}
    </span>
  );
}

export function MacrosTab() {
  const [cfg, setCfg] = useState<MacrosConfig | null>(null);
  const [file, setFile] = useState<string | null>(null);
  const [dirty, setDirty] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);
  const [selected, setSelected] = useState(0);

  const load = useCallback(async () => {
    try {
      const r = await getJson<Reply>("/api/macros");
      setCfg(r.config);
      setFile(r.file);
      setDirty(false);
      setError(null);
    } catch (e) {
      setError((e as Error).message);
    }
  }, []);
  useEffect(() => { void load(); }, [load]);

  if (!cfg) return error ? <p role="alert">{error}</p> : <p className="muted">Loading macros…</p>;

  const edit = (next: MacrosConfig) => { setCfg(next); setDirty(true); setMessage(null); };
  const patch = (i: number, p: Partial<Macro>) => edit({ ...cfg, macros: cfg.macros.map((m, j) => (j === i ? { ...m, ...p } : m)) });
  const dup = duplicateKeys(cfg);
  const m = cfg.macros[Math.min(selected, cfg.macros.length - 1)];
  const mi = m ? cfg.macros.indexOf(m) : -1;

  const setSteps = (steps: MacroStep[]) => patch(mi, { steps });
  const move = (i: number, d: number) => {
    const steps = [...m.steps];
    const j = i + d;
    if (j < 0 || j >= steps.length) return;
    [steps[i], steps[j]] = [steps[j], steps[i]];
    setSteps(steps);
  };
  const addMacro = () => {
    const used = new Set(cfg.macros.map((x) => x.key));
    const key = [..."0123456789", ...FUNCTION_KEYS].find((k) => !used.has(k)) ?? "9";
    edit({ ...cfg, macros: [...cfg.macros, { id: `macro-${Date.now().toString(36)}`, name: "New macro", key, enabled: true, steps: [{ type: "wait", frames: 10 }] }] });
    setSelected(cfg.macros.length);
  };

  const save = async () => {
    try {
      const r = await sendJson<Reply>("PUT", "/api/macros", cfg);
      setCfg(r.config);
      setDirty(false);
      setError(null);
      setMessage("Saved. The game picks it up within a second or so.");
    } catch (e) {
      setError((e as Error).message);
    }
  };

  return (
    <div className="macros">
      <header className="macro-head">
        <label><input type="checkbox" checked={cfg.enabled} onChange={(e) => edit({ ...cfg, enabled: e.target.checked })} /> Macros on</label>
        <span className="muted">Press the key in game; it runs the steps. Steps that need a battle or the overworld just show a short note when pressed elsewhere.</span>
      </header>
      <div className="macro-body">
        <ul className="macro-list" aria-label="Macros">
          {cfg.macros.map((x, i) => (
            <li key={x.id}>
              <button type="button" className={i === mi ? "active" : ""} onClick={() => setSelected(i)}>
                <kbd className={x.enabled && dup.has(x.key) ? "clash" : ""}>{x.key}</kbd>
                <span>{x.name || "(unnamed)"}</span>
                {x.enabled ? null : <small className="muted">off</small>}
              </button>
            </li>
          ))}
          <li><button type="button" onClick={addMacro} disabled={cfg.macros.length >= 24}>+ Add macro</button></li>
        </ul>
        {m ? (
          <section className="macro-edit" aria-label="Macro editor">
            <div className="macro-row">
              <input aria-label="Macro name" value={m.name} maxLength={60} onChange={(e) => patch(mi, { name: e.target.value })} />
              <KeyPicker value={m.key} clash={m.enabled && dup.has(m.key)} onChange={(k) => patch(mi, { key: k })} />
              <label><input type="checkbox" checked={m.enabled} onChange={(e) => patch(mi, { enabled: e.target.checked })} /> On</label>
              <button type="button" onClick={() => { edit({ ...cfg, macros: cfg.macros.filter((_, j) => j !== mi) }); setSelected(0); }}>Delete</button>
            </div>
            {m.enabled && dup.has(m.key) ? <p className="macro-warn" role="alert">Another enabled macro already uses {m.key}.</p> : null}
            <ol className="macro-steps">
              {m.steps.map((s, i) => (
                <li key={i} title={describeStep(s)}>
                  <select aria-label="Step type" value={s.type} onChange={(e) => setSteps(m.steps.map((x, j) => (j === i ? NEW_STEP[e.target.value as MacroStepType] : x)))}>
                    {(Object.keys(STEP_LABELS) as MacroStepType[]).map((t) => <option key={t} value={t}>{STEP_LABELS[t]}</option>)}
                  </select>
                  <StepEditor step={s} onChange={(n) => setSteps(m.steps.map((x, j) => (j === i ? n : x)))} />
                  <span className="macro-step-actions">
                    <button type="button" aria-label="Move step up" onClick={() => move(i, -1)} disabled={i === 0}>↑</button>
                    <button type="button" aria-label="Move step down" onClick={() => move(i, 1)} disabled={i === m.steps.length - 1}>↓</button>
                    <button type="button" aria-label="Delete step" onClick={() => setSteps(m.steps.filter((_, j) => j !== i))} disabled={m.steps.length === 1}>✕</button>
                  </span>
                </li>
              ))}
            </ol>
            <select aria-label="Add step" value="" disabled={m.steps.length >= 32} onChange={(e) => e.target.value && setSteps([...m.steps, NEW_STEP[e.target.value as MacroStepType]])}>
              <option value="">+ Add step…</option>
              {(Object.keys(STEP_LABELS) as MacroStepType[]).map((t) => <option key={t} value={t}>{STEP_LABELS[t]}</option>)}
            </select>
          </section>
        ) : <p className="muted">No macros yet.</p>}
      </div>
      <footer className="macro-foot">
        <button type="button" onClick={save} disabled={!dirty || dup.size > 0}>Save</button>
        <button type="button" onClick={() => edit(structuredClone(DEFAULT_MACROS))}>Reset to defaults</button>
        {message ? <span role="status">{message}</span> : null}
        {error ? <span role="alert" className="macro-warn">{error}</span> : null}
        {file ? <small className="muted">{file}</small> : null}
      </footer>
    </div>
  );
}
