# RollingForMagnify

A gacha wish simulator built in Godot 4 (GDScript only, no addons, no external
dependencies). All content is invented placeholder data; all art is generated at
runtime until real images are dropped in.

Systems first: the pull engine and relic factory are pure, headless-testable
logic with a verification harness that runs a million pulls per banner type.

---

## Running

**In the editor:** open the project folder in Godot 4.7 and press Play.
`scenes/main.tscn` is the main scene.

**Asset checklist** - which art slots are filled and which still fall back to placeholders:

```
godot --headless --script tools/asset_report.gd
```

**Headless verification:**

```
godot --headless --script tools/simulate.gd
```

Runs 1,000,000 pulls per banner type with a fixed seed and prints observed 5★/4★
rates, max pity, featured-item coin-flip rates, Epitomized Path correctness, and
a pity histogram. Then rolls 100,000 relics per rarity and prints substat
distributions. **Exits non-zero if any asserted invariant fails**, so it drops
straight into CI.

**Web export:**

```
godot --headless --export-release "web" build/index.html
```

Requires the matching export templates (Godot editor → Editor → Manage Export
Templates → Download and Install). The `web` preset is single-threaded
(`variant/thread_support=false`) and excludes `tools/`.

---

## itch.io note

The web build is **non-threaded**, so it does **not** need SharedArrayBuffer.
When uploading to itch.io, leave **"SharedArrayBuffer support"** switched **off**
in the project settings. Turning it on adds cross-origin isolation headers that
this build does not need and that can break embedding.

---

## Layout

```
project.godot
data/                      JSON content - the only files you edit to add content
  characters.json
  weapons.json
  relic_sets.json
  relic_stats.json         main-stat pools, substat pools + weights + roll tiers
  banners.json
scripts/
  autoload/
    Database.gd            loads + validates all JSON at boot, builds pools, placeholder art
    PlayerData.gd          wallet, pity state, inventory, history, settings
    Gacha.gd               pull engine (pure logic, zero UI/node deps)
    RelicFactory.gd        relic rolling + upgrade logic (pure)
    SaveManager.gd         save/load, web-safe
  models/                  plain RefCounted classes
    CharacterDef.gd  WeaponDef.gd  RelicDef.gd
    RelicInstance.gd  BannerDef.gd  PullResult.gd
  ui/                      one script per scene, plus UITheme.gd and SettingsPanel.gd
scenes/
  main.tscn                root, handles scene swapping
  wish_screen.tscn         banner wheel, key art, pity, 1-pull / 10-pull
  pull_result.tscn         meteor -> element sigil -> splash -> grid summary
  inventory.tscn           characters / weapons / relics, Domain Run
  character_detail.tscn    equip/unequip relics, live stat totals
  history_screen.tscn
assets/                    every file here is optional - see "Dropping in art"
  characters/              {id}.png          small portrait tiles
  splash/                  {id}.png          full-screen reveal art
  relics/                  {id}.png          weapon / relic icons
  banners/                 {banner_id}.png   wish screen key art
  ui/                      element_*.png, weapon_*.png chips
  animations/
    meteor_3star/          numbered frames for the 3-star cutscene
    meteor_4star/
    meteor_5star/
tools/
  simulate.gd              headless rate verification
  asset_report.gd          lists which art slots are filled
```

### Purity rule

`Gacha.gd` and `RelicFactory.gd` never call `get_node`, never emit signals to
the UI, never write to `PlayerData`, and never touch the global `randi()` /
`randf()`. They take state plus an injected `RandomNumberGenerator` and return
result objects; the caller applies them. That is what lets `tools/simulate.gd`
drive them from a bare script with nothing but JSON and a seed.

---

## Using this as a template

Everything you would want to change lives in two places: **`data/*.json`** for
who exists and what their numbers are, and **`assets/`** for what they look
like. You never have to touch a script to add a person, a weapon, or a banner.

The game runs fine with **zero image files**. Every missing asset falls back to a
generated placeholder - an element-tinted gradient with the name drawn on it - so
you can get all the characters in first and add art later, one file at a time.
Run `tools/asset_report.gd` to see what is still missing.

### Adding a person

Add one object to the `characters` array in `data/characters.json`:

```json
{
  "id": "your_friend",
  "name": "Your Friend",
  "title": "Whatever You Want Under The Name",
  "rarity": 5,
  "element": "pyro",
  "weapon_type": "claymore",
  "base_hp": 14200,
  "base_atk": 342,
  "base_def": 784,
  "standard_pool": false
}
```

| field | meaning |
| --- | --- |
| `id` | unique slug, and the filename all their art is looked up by |
| `name` | shown on the reveal screen and everywhere else |
| `title` | optional flavour line under the name; omit or leave `""` for none |
| `rarity` | `5` or `4` |
| `element` | one of `pyro`, `hydro`, `anemo`, `electro`, `dendro`, `cryo`, `geo` - drives the chip colour and the placeholder tint |
| `weapon_type` | `sword`, `claymore`, `polearm`, `bow`, `catalyst` |
| `base_hp`, `base_atk`, `base_def` | base stats before relics |
| `standard_pool` | `true` = appears in the standard banner and when you lose a 50/50; `false` = only obtainable from a banner that features them |

New elements or weapon types are fine - anything not in the colour table gets a
neutral grey chip, and everything else keeps working.

### Dropping in art

All optional, all keyed by the `id` you chose. PNG.

| file | where it shows up | best shape | recommended |
| --- | --- | --- | --- |
| `assets/characters/{id}.png` | portrait tiles on the wish screen, inventory, summary grid | square | 256 x 256 |
| `assets/splash/{id}.png` | full-screen reveal after the element sigil | square or portrait | 1200 x 1200 |
| `assets/relics/{id}.png` | weapon and relic icons | square | 256 x 256 |
| `assets/banners/{banner_id}.png` | wish screen key art behind everything | wide, 2:1 | 1920 x 1080 |
| `assets/ui/element_{element}.png` | element chip, and the big reveal sigil | square, transparent | 256 x 256 |
| `assets/ui/weapon_{type}.png` | weapon chip, and the sigil for weapons | square, transparent | 256 x 256 |

**Aspect ratio is forgiving.** Portraits, icons and splash art are all *fitted
inside* their frame over the generated gradient, so nothing is ever stretched or
cropped - an image with the wrong ratio just leaves a little gradient showing at
the edges. Only banner key art is cropped to fill, because it is a background.

The reveal frame is landscape (about 1256 x 641), so a square or portrait splash
is scaled to the frame height and centred - the whole character stays visible.

If a banner has no key art of its own, the featured 5-star's splash is used.

**`assets/incoming/`** is a scratch folder. Drop files there with descriptive
names and sort them into the folders above; nothing loads from it.

### The reveal sequence

Every wish batch plays out in three beats:

1. **Meteor cutscene**, once per batch. Its tier is the **best rarity in that
   batch** - a 10-pull containing a 5-star gets the 5-star meteor.
2. **Element sigil**, once per item. The element (or weapon type for weapons)
   appears first and is held, so you know the flavour before you know who it is.
3. **Splash art**, with the name, title, stars and category chips.

**A click always advances exactly one beat**: skip the cutscene, then reveal the
character, then move to the next item. 3-star and 4-star sigils flash past;
5-star sigils are bigger, brighter and linger for about 1.35s. Any of them can be
clicked through early - you are never forced to wait.

All of that pacing lives in one table, `PACING` at the top of
`scripts/ui/PullResultScreen.gd`:

| key | what it controls |
| --- | --- |
| `sigil_in` / `sigil_hold` | how long the element sigil grows in, and how long it holds |
| `scale_from` | how small the sigil starts before growing to full size |
| `sigil_px` / `wash` | sigil size and how strong the rarity-coloured glow behind it is |
| `splash_in` | how slowly the character splash fades in |

Drop `assets/ui/element_{element}.png` in and it replaces the generated sigil.

### The meteor cutscene

Drop numbered frames into the matching folder and they are used verbatim, played
in filename order:

```
assets/animations/meteor_3star/frame_00.png, frame_01.png, ...
assets/animations/meteor_4star/
assets/animations/meteor_5star/
```

Any of `.png`, `.webp`, `.jpg` works. An empty folder means the procedural
placeholder plays instead, so all three tiers always work. Per-tier speed, travel
time, trail length and flare live in `VARIANTS` at the top of
`scripts/ui/MeteorCutscene.gd` - tune them freely, it is presentation only.

`PullResultScreen` owns every click in the sequence and calls `skip()` on the
cutscene, so nothing else needs to compete for the same input.

### Adding a weapon

One object in the `weapons` array of `data/weapons.json`: `id`, `name`,
`rarity` (`5`/`4`/`3`), `weapon_type`, `base_atk`, `sub_stat`, `sub_value`,
`standard_pool`. 3-star weapons are the filler pool every banner draws from.

### Adding a relic set

One object in the `sets` array of `data/relic_sets.json`: `id`, `name`,
`rarities`, and `bonus_2pc` / `bonus_4pc`, each either

```json
{ "type": "stat", "stat": "atk_pct", "value": 0.18 }
{ "type": "special", "text": "Some effect described in words." }
```

Only `"stat"` bonuses apply mechanically. `"special"` ones display their text and
do nothing - that is deliberate, so you can write flavour without implementing it.

### Characters vs weapons

They are different kinds of thing and the UI keeps them apart:

|  | element | weapon type | shown as |
| --- | --- | --- | --- |
| **character** | yes | yes | element is the highlight - big coloured sigil, prominent chip. Weapon type is a small secondary chip. |
| **weapon** | none | yes | weapon type IS the identity - it gets the big sigil and the prominent chip, tinted by rarity. |

A weapon never has an `element` field. If you add one it is ignored.

### Banner kinds

There are three banner types and you can have any number of each:

- **character** - 5-star is always a character, with the 50/50 and Capturing Radiance
- **weapon** - 5-star is always a weapon, with the Epitomized Path and Fate Points
- **standard** - no featured items, no 50/50, mixes characters and weapons

What each type actually hands you, over 60,000 pulls of the seeded data:

| banner | 5-star | 4-star | 3-star |
| --- | --- | --- | --- |
| character | 100% characters | 86% characters | 100% weapons |
| weapon | 100% weapons | 79% weapons | 100% weapons |
| standard | ~48% characters | ~60% characters | 100% weapons |

**3-stars are ~85% of all pulls and are all weapons**, which is why a character
banner still shows you a lot of weapons. That matches the real thing, but if you
would rather not, it is a data change, not a code change - see below.

### Controlling which kinds a banner gives

Two keys per banner type in `data/banners.json`:

```json
"five_star_kinds": ["character"],
"four_star_kinds": ["character", "weapon"]
```

They filter the **non-featured** pool only - featured items are always exactly
what you listed. To make a weapon banner hand out nothing but weapons, set its
`four_star_kinds` to `["weapon"]`. To stop 3-star weapons appearing at all, give
some characters `"rarity": 3` - the 3-star pool is built from both kinds, it just
happens to contain only weapons in the seeded data.

Featured 4-stars on the weapon banner are all weapons because that is what is
listed in `featured_4star`, not because of any rule in the code.

### Adding a banner

One object in the `banners` array of `data/banners.json`:

| field | meaning |
| --- | --- |
| `id` | unique slug, and the key art filename |
| `name` | shown on the tab and above the key art |
| `type` | `character`, `weapon`, or `standard` - picks a block from `banner_types` and is also the pity key |
| `featured_5star` | exactly 1 id for character banners, exactly 2 for weapon banners, empty for standard |
| `featured_4star` | ids of the featured 4-stars |

Every banner you add shows up automatically in the wheel across the top of the
wish screen.

Rates, pity curves, 50/50 and Epitomized Path settings live once per type in
`banner_types` in the same file, shared by every banner of that type. **Pity is
tracked per banner type, not per banner** - two character banners share one pity
counter, exactly like the real thing.

## Save data

`user://save.json`, plain JSON so it can be inspected. Autosaves after every
pull, every equip, and on window close / application pause. Carries a
`save_version` with a migration stub so old saves never hard-crash. Settings has
export/import of the whole save as a base64 string, which is the practical backup
route for a web build - on web, `user://` is IndexedDB, and if
`OS.is_userfs_persistent()` is false the UI warns once that progress may not
persist.
