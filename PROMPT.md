# SPEC — Gacha Wish Simulator (Godot 4, Web/WebGL export)

You are setting up a complete, runnable Godot 4 project from scratch. Build the **systems and logic first**; all visual assets are placeholders that get swapped later. Do not skip the test harness at the end.

---

## 0. Before you write anything

1. Run `godot --version`. Target whatever 4.x is installed. If Godot is not on PATH, stop and tell me.
2. Create the project at `./wishsim/` (placeholder name, I'll rename later).
3. In `project.godot`: rendering method **`gl_compatibility`** for both desktop and mobile/web. Forward+ does not export to web. Set the base viewport to 1280x720, stretch mode `canvas_items`, aspect `expand`.
4. Language: **GDScript only**. No C#, no addons, no external deps.

---

## 1. Project structure

```
wishsim/
  project.godot
  data/                     # JSON content — the only thing I edit to add content
    characters.json
    weapons.json
    relic_sets.json
    relic_stats.json        # main-stat pools, substat pools + weights + roll tiers
    banners.json
  scripts/
    autoload/
      Database.gd           # loads + validates all JSON at boot
      PlayerData.gd         # wallet, pity state, inventory, history
      Gacha.gd              # pull engine (pure logic, zero UI/node deps)
      RelicFactory.gd       # relic rolling + upgrade logic (pure)
      SaveManager.gd        # save/load, web-safe
    models/                 # plain RefCounted classes: CharacterDef, RelicDef, RelicInstance, BannerDef, PullResult
    ui/                     # one script per scene
  scenes/
    Main.tscn               # root, handles scene swapping
    BannerSelect.tscn
    WishScreen.tscn         # 1-pull / 10-pull buttons, pity display
    PullResult.tscn         # reveal carousel + skip
    Inventory.tscn
    CharacterDetail.tscn    # equip/unequip relics, live stat totals
    HistoryScreen.tscn
  assets/
    characters/             # {id}.png — empty for now
    relics/
    ui/
  tools/
    simulate.gd             # headless rate verification
```

**Hard rule:** `Gacha.gd` and `RelicFactory.gd` must be pure functions over injected state + an injected `RandomNumberGenerator`. No `get_node`, no signals to UI, no direct `PlayerData` writes inside them. They take state in, return a result object out. The caller applies the result. This is what makes the test harness possible.

---

## 2. Content is data-driven

Every character, weapon, relic set, and banner is defined in `data/*.json`. Adding a new character later = adding a JSON object + dropping `assets/characters/{id}.png`. Never hardcode a character name in a script.

Art loading: `ResourceLoader.exists("res://assets/characters/%s.png" % id)` — if missing, generate a placeholder at runtime (a `GradientTexture2D` seeded by hashing the id, with the name rendered as a `Label` on top, and a border color by rarity: gold `#e0b06a` for 5★, purple `#a97fd0` for 4★, blue `#5f8fc4` for 3★). The game must look coherent with zero image files present.

Seed `characters.json` with ~8 fake 5★ and ~15 fake 4★ (invented names, not real Genshin ones), each with: `id`, `name`, `rarity`, `element`, `weapon_type`, `base_hp`, `base_atk`, `base_def`.

---

## 3. Gacha engine — exact numbers

Three checks per pull, in order: 5★, then 4★, else 3★. Pity counters are per-banner-type (character / weapon / standard), not per-banner.

### Character Event banner
- 5★ base rate **0.6%**. Soft pity from pull **74**: `p = 0.006 + 0.06 * (n - 73)`, clamped to 1.0. Hard pity at **90**.
- 4★ base rate **5.1%**. Soft pity from pull **9**: `p = 0.051 + 0.51 * (n - 8)`, clamped to 1.0. Hard pity at **10**.
- 5★ **50/50**: if `guaranteed_5star` flag is set, force the featured character and clear the flag. Otherwise 50% featured (clear flag), 50% random from the standard 5★ pool (set flag).
- 4★ 50/50: 50% from the banner's 3 featured 4★s (uniform), 50% from the standard 4★ pool. Same guarantee-flag mechanic, separate flag.
- Add a **Capturing Radiance** toggle in settings, default OFF: when ON, a lost 50/50 on the 3rd consecutive loss is force-converted to featured.

### Weapon banner
- 5★ base **0.7%**, soft pity from **63** (`p = 0.007 + 0.07 * (n - 62)`), hard pity **80**.
- 4★ base **6%**, hard pity **10**.
- 5★: **75%** chance one of the 2 featured weapons, 25% standard pool.
- **Epitomized Path**: player picks 1 of the 2 featured weapons. Getting a non-chosen 5★ gives 1 Fate Point; at 1 Fate Point the next 5★ is forced to the chosen weapon and the counter resets. Reset Fate Points if the player switches their chosen weapon.

### Standard banner
- Same 5★/4★ rates and pity as the character banner, but no 50/50 and no featured pool. Both characters and weapons in the 5★ pool.

### Currency & dupes
- Primogems, Intertwined Fate, Acquaint Fate. 160 primos → 1 fate. Debit fates on pull; a 10-pull costs 10.
- Dupes: track a per-character constellation counter (C0–C6). Past C6 → 25 Starglitter. Weapon dupes → refinement R1–R5.
- Add a debug "+10000 primogems" button behind a settings toggle.

### Result shape
`Gacha.pull(banner: BannerDef, state: Dictionary, count: int, rng) -> Array[PullResult]` where each `PullResult` carries: item id, rarity, `is_new`, `constellation_after`, `won_5050`, `pity_at_pull`. The UI reads these; it does not recompute anything.

---

## 4. Relic system

Relics are **not** in the wish banners — they come from a separate free "Domain Run" button (instant, no cost, gives 1–3 relics). Keep the two systems fully independent.

### Structure
- 5 slots: `flower`, `plume`, `sands`, `goblet`, `circlet`.
- Rarity 4★ and 5★.
- `flower` main stat is always flat HP; `plume` always flat ATK. `sands` / `goblet` / `circlet` roll a main stat from a weighted pool defined in `relic_stats.json`.
- Substats: 5★ starts with 3 substats (80%) or 4 (20%). 4★ starts with 2 or 3.
- Substats roll from the pool minus the main stat, no duplicates, weighted.
- Each substat roll value is one of 4 tiers (70% / 80% / 90% / 100% of the stat's max roll), uniform.
- Max level: 5★ → 20, 4★ → 16. Every 4 levels: add a 4th substat if only 3, otherwise upgrade a random existing substat with another tiered roll.
- Sets: define 5 fake sets in `relic_sets.json`, each with a 2-piece and 4-piece bonus expressed as data (`{"stat": "atk_pct", "value": 0.18}` or `{"type": "special", "text": "..."}` for ones that aren't pure stats). Only implement stat bonuses mechanically; special ones just display their text.

### Equipping
- One relic per slot per character. Equipping a relic already on another character moves it and shows a confirm.
- `CharacterDetail.tscn` shows: base stats → relic main stats → substats → set bonuses → **final totals**, recalculated live. Show a diff preview (green/red delta) when hovering a candidate relic in the swap list.
- Inventory: filter by slot / set / rarity, sort by level or by a simple crit-value score (`crit_rate*2 + crit_dmg`). Lock flag on relics.

---

## 5. Save system (web-safe)

- Save to `user://save.json` as JSON (not binary, so I can inspect it).
- Autosave after every pull, every equip, and on `NOTIFICATION_WM_CLOSE_REQUEST` / `NOTIFICATION_APPLICATION_PAUSED`.
- On web, `user://` is IndexedDB and writes are async. After each save call `OS.is_userfs_persistent()`; if false, warn once in the UI that progress may not persist.
- Include a `save_version` int and a migration stub so old saves don't hard-crash.
- Export/Import save as a base64 string in a text field — cheap backup for a web build.

---

## 6. UI

Functional and readable, not pretty. Dark background, clean layout, rarity-colored borders. Use `Control` nodes with anchors so it scales; no absolute pixel positions.

Flow: `BannerSelect` → `WishScreen` (shows current pity, guarantee flag, fate count, 1-pull and 10-pull buttons) → `PullResult` (reveal one at a time, tap/click to advance, hold or press Skip to jump to the grid summary) → back to `WishScreen`.

- Pull animation is a simple tween (flash → card slide in). Rarity determines flash color. A **Skip Animation** setting must fully bypass it — I will be spamming pulls while testing.
- `HistoryScreen`: last 500 pulls, per banner type, with pity number and 50/50 outcome. Plus a stats block: total pulls, 5★ count, average 5★ pity, 50/50 win rate.

---

## 7. Web export

- Add a **Web** export preset named `web`, export mode Release, and verify `godot --headless --export-release "web" build/index.html` succeeds.
- No threads (single-threaded web build), no `Thread` usage anywhere.
- Audio: don't autoplay anything before a user input event.
- Add `build/` to `.gitignore` and write a `README.md` note that itch.io needs SharedArrayBuffer headers off for a non-threaded build.

---

## 8. Test harness — do this, don't skip it

Write `tools/simulate.gd`, runnable as `godot --headless --script tools/simulate.gd`, that runs **1,000,000** pulls per banner type with a fixed seed and prints:

- Observed 5★ rate vs expected consolidated ~1.6% (character/standard) and ~1.85% (weapon)
- Observed 4★ rate vs expected ~13%
- Max pity ever hit (must be exactly 90 / 80, never more)
- 50/50 win rate (must land near 50%) and Epitomized Path correctness (chosen weapon must always arrive within 2 five-stars)
- Distribution of 5★ pulls by pity number, as a text histogram

Assert on the first three and exit non-zero on failure. Also add a second run that rolls 100,000 relics and prints substat count distribution and average substat rolls at max level, to sanity-check `RelicFactory`.

---

## 9. Do not

- Do not use any real Genshin Impact names, art, audio, or copyrighted assets. All content is invented placeholder data.
- Do not add a backend, accounts, analytics, or networking. Everything is local.
- Do not build monetization or real-currency anything.
- Do not put game logic in `_process`. Pulls are event-driven.
- Do not use `randi()` / `randf()` global RNG in the engines — only the injected `RandomNumberGenerator`.

---

## 10. Deliver

When done, print: the file tree, how to run in-editor, how to run the headless simulation, how to export web, and a short list of exactly which JSON fields I edit to add a new character, a new relic set, and a new banner.