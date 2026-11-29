# PokePal bridge mod

`PokePalBridge.rb` is a small read-only mod for Pokémon Reborn 19.5. It writes the current battle (the foes on the field, the field effect, your party's HP, the opposing trainer) to a JSON file that PokePal watches, so the Battle tab can follow a fight live and Battle Prep can select the trainer you are facing.

- Read-only: it never changes battle state, the save, or the screen. No key bindings, no windows, no text.
- Writes `battle_state.json` (atomically, via a `.tmp` file and a rename) in `<save dir>\PokePal\`. The save dir is wherever the game keeps `Game.rxdata` (`C:\Users\Ben\Saved Games\Pokemon Reborn`).
- It never writes foe moves, abilities, items, stats or EVs: only what you can already see or check with Battle Inspect.
- Online battles: it writes nothing.
- Needs no gems (it has its own JSON encoder). Works with the game's own Ruby 3.1.

## Install

1. Close the game.
2. Create `<game dir>\patch\Mods\` if it doesn't exist (for example `C:\Users\Ben\Desktop\Reborn-19.5.0\patch\Mods`).
3. Copy `mod\PokePalBridge.rb` into it **as `zz_PokePalBridge.rb`**. The game loads `patch\Mods\*.rb` in name order, so the `zz_` prefix makes it load last and sit on top of any other mod.

```powershell
New-Item -ItemType Directory -Force "C:\Users\Ben\Desktop\Reborn-19.5.0\patch\Mods"
Copy-Item mod\PokePalBridge.rb "C:\Users\Ben\Desktop\Reborn-19.5.0\patch\Mods\zz_PokePalBridge.rb"
```

PokePal reads `<save dir>\PokePal\battle_state.json` automatically (`battleStateFile` in `pokepal.config.json`).

## Uninstall

Delete `zz_PokePalBridge.rb`. Nothing else was changed. The Battle tab goes back to manual mode.

## Switching it off without uninstalling

- Set `ENABLED = false` at the top of the file, or
- create an empty file named `disabled` in `<save dir>\PokePal\` (no editing needed; delete it to switch back on).

## Errors

Every hook runs inside `PokePalBridge.safely`. On the first error it writes `<save dir>\PokePal\bridge_error.log` and stops writing for the rest of the session. It never raises into the game. If the Battle tab's "Last update" is stuck, look for that log.

## Other mods

It adds no alias names, no globals and no methods on core classes, and wraps each battle method by redefining it around the method that is current at load time. That keeps it in the chain with alias-based mods (SWM Modular Modpack, Export Team as .txt, ShowMoveEffectiveness, Modular Debug Mode) loaded before or after it. Loading the file twice does nothing the second time. The compatibility checks against real mods are recorded in `docs/environment-findings.md` once run in game.

## Hooks (Reborn 19.5.0)

`PokeBattle_Battle#pbStartBattle` (writes at start and, when it returns, `ended`), `#pbOnActiveOne` (every send-out and switch-in), `#pbEndOfRoundPhase`. Details and file:line references: `docs/environment-findings.md` → "Battle hooks".

## Test

`npm run test:mod` (any Ruby 3.0 or newer; no game needed). It uses stand-in classes for the game's battle class.

## Support

Mods are unsupported by the Reborn developers. Remove this file before reporting a game bug.

## In-game overlay (`PokePalOverlay.rb`)

A second, separate mod that draws a small battle panel from `overlay.json`. PokePal computes everything (field name, each foe's types and their 4x/2x weaknesses on the current field, and up to three switch picks with a short tag); the mod only draws it. Spoiler switches apply on the server, so anything hidden is simply absent from the file.

### Install

1. Close the game and start PokePal (it writes `<save dir>\PokePal\overlay.json` next to `battle_state.json`, only during a battle).
2. Copy `mod\PokePalOverlay.rb` into `<game dir>\patch\Mods\` **as `zz_PokePalOverlay.rb`**. It sorts after `zz_PokePalBridge.rb`.

```powershell
Copy-Item mod\PokePalOverlay.rb "C:\Users\Ben\Desktop\Reborn-19.5.0\patch\Mods\zz_PokePalOverlay.rb"
```

Uninstall by deleting the file. It works with the SWM TypeBattleIcons mod: it only wraps `PokeBattle_Scene` methods and never touches the data boxes or the scene's `@sprites`.

### Behaviour

- **F6** shows or hides the panel (it starts shown).
- Polls the file about twice a second. Nothing is drawn if the file is missing or more than 5 s old (PokePal closed, or no battle). PokePal rewrites it every 2 s during a battle to keep it fresh.
- Hidden while the fight menu is open and while the Battle Stats / Inspect screen is up. It stays visible on the command menu and during messages. Field Notes and Pulse Dex opened from the fight menu are covered by the fight-menu rule.
- Off in online battles (same `isOnline?` check as the bridge). Safari battles use another scene class, so it never runs there.
- Off if `ENABLED = false` in the file, or an empty `disabled` file exists in `<save dir>\PokePal\` (this also switches the bridge off).
- Every hook runs inside `PokePalOverlay.safely`: on the first error it writes `overlay_error.log` in the PokePal folder, disposes its sprites and stays off until the game restarts. Sprites and bitmaps are disposed in `pbEndBattle`.
- It is a slim runner along the top edge (see below); nothing to position by hand.

### Hooks (Reborn 19.5.0, verified on Ben's install)

`PokeBattle_Scene#pbFrameUpdate(cw, update_cw = true)` (`Battle_Scene.rb:1890`, polling and F6), `#pbEndBattle(result)` (`:2473`, dispose), and `#pbShowBattleStats` (called at `:2923`, hides the panel; its definition isn't in the copied scripts, so it is wrapped only when present). Methods are wrapped by redefining them around the current one (alias-style chaining, like the bridge), never `prepend`. `PokeBattle_Scene` is also reopened in `Battle_TestEnvironment.rb:1111`; that file is not in the copied scripts. The mod draws in its own viewport (z 100000) with one sprite. It has no map panel (`Scene_Map` is not hooked).

### Fight menu move markers

In the fight menu each damaging move of your active Pokémon gets a small pill at the top right of its button: `x4`, `x2`, `x1`, `1/2`, `1/4` or `x0`, against the foe's current types. In doubles there is one pill per foe, in battler order. Status moves get no pill. The selected move's category, base power and accuracy appear above the type icon in the right-hand box (the game only shows type and PP).

- The move's type comes from the game (`move.pbType(battler, move.type)`, so Hidden Power, -ate abilities and similar are counted). Z-moves are marked while the Z button is pressed.
- Matchups come from PokePal: `overlay.json` carries the type chart with the current field's changes applied (inverted, overridden cells, type remaps, failing types, extra secondary types). PokePal must be running; with no fresh `overlay.json` there are no markers.
- Only visible information is used: the foe's live types, never its ability, item or moves. A foe disguised by Illusion shows `?`. Abilities that grant immunity (Levitate, Flash Fire) are deliberately not counted.
- The pills are drawn on a separate sprite and redrawn only when something changes, so the menu's own redraw is untouched.
- F6 hides them with the panel. Set `MOVE_MARKS = false` to keep only the panel. On the first error the markers switch themselves off for the session and write `overlay_error.log` (the panel keeps working).
- It does not run together with Alemi's ShowMoveEffectiveness mod: if that mod's `showMoveEffectivenessStatus` is present, the markers step aside. We didn't reuse that mod: it replaces `FightMenuButtons#refresh`, ships its own graphics, reads the foe's abilities, and crashed on game updates (`POWDERMOVES` on 19.5.5, several more after).
- Install: nothing new. The same `zz_PokePalOverlay.rb`, plus a PokePal build from this branch (it adds `rules` to `overlay.json`).
- Unverified on 19.5.0: `move.category` and `move.accuracy` (the category line is left out if unavailable, the markers don't need it except for field rules limited to physical/special moves) and `pbType`'s result for Hidden Power. Button positions follow `Battle_Scene.rb:392-430`.

### Switch-in prompt ("X is about to send in Y")

- **Bridge** (`PokePalBridge.rb`): wraps `PokeBattle_Scene#pbDisplayPausedMessage(msg)` (`Battle_Scene.rb:1800`), which shows the announcement. Before the message appears it finds the announced Pokémon in the opposing party (healthy, not on the field, named as announced) and writes `incoming` (slot, species, form, level, types) into `battle_state.json`. It is cleared when a foe is sent out (`pbOnActiveOne` for a foe battler) and at battle end. Only what the game just announced is read; offline battles only. `Battle.rb` isn't in the copied scripts, so the message text format (`is about to send in <name>.`) comes from Essentials and Ben's screenshot.
- **Panel**: while `incoming` is set, the panel header becomes "Next: Porygon-Z  Normal" with its weaknesses, then a "Bring in" list of up to three healthy party Pokémon: resisting or being immune to the foe's types counts most, then hitting it, then HP. The Pokémon already out only appears if it is the best choice, marked "stay in". The web Battle tab shows the same "Next foe" card.
- **Install**: replace both `zz_PokePalBridge.rb` and `zz_PokePalOverlay.rb` in `patch/Mods`, and run PokePal from this branch.

`npm run test:mod` runs the mod tests against stand-in RGSS classes.

## Responsiveness

- PokePal reads `battle_state.json` within a few ms of the bridge's write (file-system events, plus a 200 ms fallback check) and writes `overlay.json` and the web push at once. Expect well under 100 ms from write to overlay file; the in-game panel then notices the new file within 6 frames (about 150 ms).
- The bridge now also writes on every hit and faint (`PokeBattle_Scene#pbHPChanged`, `#pbFainted`) and at the start of each command phase, so HP and faints show as they happen. A write costs about 0.2 ms, and nothing is written when nothing changed.
- The overlay mod runs from `pbGraphicsUpdate` as well as `pbFrameUpdate`: message waits and animations only call the former, which is why the panel used to freeze during a turn. Each frame only counts and checks F6; every 6 frames it looks at the file's modification time, and it reads, parses and redraws only when something changed.
- Debug timing: set `DEBUG = true` at the top of either mod file to append timing lines to `bridge_timing.log` / `overlay_timing.log` in the PokePal folder; start PokePal with `POKEPAL_DEBUG=1` for server timing in its log.

## The runner (v3)

- A slim opaque strip across the very top of the battle screen (`RUN_MARGIN`/`RUN_Y`), framed like the game's windows, game small font. One 18 px line when it fits, two lines (32 px) only when the content needs them and there is room.
- Content, in the order it is kept: `vs <foe>` + type icons, weaknesses (`x4`, `x2` icons), then the single best pick: `Switch to` / `Bring in` / `Stay in` + name, a defence pill (`res`/`imm`/`weak` + type icon, or `faster`/`slower` on ties) and its best real move with the multiplier (`Air Slash 2x`). Too long: the move name is shortened, extra weaknesses become `+n`, then the move, then the defence pill drop out. The multiplier is kept as long as the move is.
- Doubles at the top edge: when the foe data boxes start at the edge there is no full-width band, so a compact pick-only runner is placed in the free band to the right of the boxes and the party-ball bar (`PokePalOverlay.zone`), at least `RUN_MIN_W` wide and clear of battler sprites; otherwise it is hidden.
- Doubles: a `vs` head per foe (types only on one line; with two lines, each foe's weaknesses too), then the pick for both.
- Free height is measured at run time: the top of the highest visible data box (`battlebox0..3`) or battler sprite (`pokemon0..3`, `y - oy`) minus a 2 px gap. Less than one line free means the runner is hidden; it never covers a data box or a battler.
- "Choose a Pokémon" (`PokeBattle_Scene#pbSwitch`) is not the battle field and no battle frame hook runs while it is open. The runner stays only if it fits above the first party slot (`PokemonScreen_Scene` sprites `pokemon0..5`), else it is hidden until the screen closes. Bag, forget-move and move-choice screens, and the summary, hide it.
- Picks use your own Pokémon's real moves and Speed (the bridge sends move ids and the Speed stat). Ranking: how well it takes the foe's STAB hits, how hard its best move hits, remaining HP, a little for outspeeding.
- `mod/mockup/` renders the runner on a screenshot with the mod's own layout code: `npx tsx mod/mockup/scenarios.ts /tmp/s && python3 mod/mockup/render.py /tmp/s screenshot.png out.png` (`FREE=31` sets the free pixels, `SCENARIO=<file>.json` the overlay).
- Type pills use the SWM `patch/Mods/SWM - TypeBattleIcons.png` sheet when present (cell index read from the game's `PBTypes` constants), else `Graphics/Icons/type<TYPE>.png` scaled to 32x12, else drawn pills. Bitmaps are built once and kept. Mockup: set `TYPE_SHEET` to the sheet when running `render.py`.

### Doubles move badges
- With two foes, each move's effectiveness badges are stacked vertically at the button's top-right, in the order the foe data boxes stand on screen (top box first; the battler index order is not the screen order), each led by a 3-letter tag in the foe's type colour. Singles keep one plain badge.
- The details line ("Physical  BP 80  Acc 100") sits 8 px higher, with a shadow, so it clears the frame above the type/PP box.
- Mockup: `python3 mod/mockup/render_doubles.py overlay.json screenshot.png out.png`.

## Hidden-item marks (overworld)
- A small red X on the ground under every uncollected hidden item on the current map. **F9** toggles the marks (`ITEM_MARKS = false` turns them off for good; F7 is taken by Reborn's mute key); **F6** hides them along with everything else.
- Detection mirrors Reborn's Itemfinder (`Scripts\Items.rb:445` `pbClosestHiddenItem`): map events named exactly `HiddenItem` with none of self switches A-D set, and not erased. Picking one up sets self switch A, so its X goes away. (Checked on Ben's data: about 1,850 such events over 895 maps; the `NOT A  HIDDEN ITEM FOOL` decoys don't match. Blindstep's item-ball graphics mode is ignored.)
- Drawn in the map's own viewport (`Spriteset_Map` `@viewport1`) at z 1: it scrolls with the map, above the ground tiles and under the player, events and overhead tiles.
- Cost: the event list is built once per map, and again only after a self switch is set (`Game_SelfSwitches#[]=`) or an event is erased (`Game_Event#erase`), or after a map transfer. Each frame the mod checks the keys and compares the map's scroll position; the sprites move only when it changed.
- Hook: `Scene_Map#updateSpritesets` (`Scene_Map.rb:43`). On the first error the marks switch themselves off for the session and write `overlay_error.log`; the battle overlay keeps working.
- Mockup: `python3 mod/mockup/render_items.py out.png` (the X is the mod's bitmap; the map is a stand-in drawing).

## Key macros (hotkeys)
- Press a key in game, the mod runs a short list of steps. `MACROS = false` in `PokePalOverlay.rb` turns the feature off. Edit them in the dashboard's **Macros** panel (key picker, step list, on/off, save).
- Config: `macros.json` in the save's `PokePal` folder, next to `overlay.json` (the game folder holds no config, and the mod can't find the PokePal checkout). The server writes defaults there at start-up if it is missing. The mod stats it about every 6th frame (every 30th while it is missing) and re-reads only when it changed. Schema: `shared/macros.ts`; invalid macros are dropped by the mod, the editor refuses to save them.
- Defaults: **1** Run, **2** switch to party slot 2 then use move 1 at that Pokémon's next turn, **3** take slot 2's held item into the bag.
- Keys: 0-9, A-Z, F10, F11. Rejected: F1 (mkxp-z settings), F2 (mkxp-z FPS), F12 (mkxp-z reset), F3-F9 (Reborn), Q, W, A, S, D, X, Z, C. F10 is also Reborn's profiler key under `$DEBUG`. F-keys are read with `Input.triggerex?(:F10)` (Reborn has no `Input::F10` constants; `System.rb:106` does the same); digits and letters read Windows virtual-key codes through `Input.triggerex?` (or `pressex?` with edge detection).
- Steps: `flee`, `switch_to slot`, `use_move n` (now, or `next` = armed for the switched-in Pokémon's next command prompt; armed state is dropped at `pbEndBattle`), `take_item slot`, `press button`, `wait frames`.
- How it runs: semantic steps work through the real menus. While a macro runs, `Input.trigger?/press?/repeat?/update` are wrapped and removed again when it ends (nothing is hooked when idle). Flee sets the command window to Run and presses C. Switch sets it to Pokémon, presses C, and `pbSwitch` returns the chosen slot (checked with `pbCanSwitch?`, so a fainted or active target is refused with a toast). Moves set the fight window's index and press C. `take_item` edits the party and bag directly (overworld only; `pk.setItem(nil)`, `pbStoreItem`; a full bag leaves the item).
- Contexts: battle steps only at the command prompt, `take_item` only on the overworld with no message or event running. Elsewhere nothing happens and a toast says "not available here". One macro at a time; a step that stalls for 90 frames, or a run over 900, aborts itself.
- Errors turn macros off for the session and log to `overlay_error.log`; the battle overlay keeps working.
- Not verified in the real game: `Input.triggerex?` for digit and letter keys in Reborn's mkxp-z, that 1/2/3 aren't taken by Controls.rb, aliasing the `Input` singleton, party-index and `pbCanSwitch?` behaviour, and `pbMapInterpreterRunning?` as the overworld-busy check.
- Tests: `mod/test/macros_test.rb` (stand-in battle, party and map), `test/macros.test.ts` (schema and API).
