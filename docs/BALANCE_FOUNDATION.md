# Balance foundation (draft)

Living reference for **10 tower archetypes**, **12 enemy archetypes**, **10 bosses**, scaled across **levels 1–100**. Numbers are **normalized single-target DPS equivalents** where splash/utility is folded into **eff. DPS** so you can compare rows.

**Design intent**

- One **global level multiplier** drives PvE scaling so tuning is centralized.
- **Rewards** rise with difficulty but slightly **sublinear** vs HP so late waves are harder per dollar than early (pressure to optimize).
- **Tower costs** use a **power budget**: higher cost ⇒ higher baseline output or utility (not strictly linear—utility tax).

---

## 1. Global formulas

### Level multiplier (use for wave / stage index `L`, integer 1…100)

```
M(L) = 1.035 ^ (L - 1)
```

| L | M(L) ≈ |
|---|--------|
| 1 | 1.00 |
| 10 | 1.31 |
| 25 | 2.21 |
| 50 | 5.32 |
| 75 | 12.8 |
| 100 | 31.5 |

Roughly **~31×** enemy bulk from L1→L100 at this curve (adjust exponent 1.035 if you want gentler/steeper).

### Grunt baseline (reference enemy)

```
HP_grunt(L)   = round(100 * M(L))
Reward_grunt(L) = round(22 * M(L) ^ 0.88)
```

`^` = power. Reward exponent **below 1** keeps income from exploding as fast as HP.

**Sample (grunt only)**

| L | HP | Reward |
|---|-----|--------|
| 1 | 100 | 22 |
| 25 | 221 | 44 |
| 50 | 532 | 99 |
| 100 | 3152 | 491 |

### Generic enemy

```
HP_e(L)     = round(HP_grunt(L) * hp_mul_e)
Reward_e(L) = round(Reward_grunt(L) * reward_mul_e * balance_tag_e)
```

`balance_tag_e` is optional (default **1.0**) for types that are annoying (flying, phases)—bump reward slightly so frustration has payout.

### Boss (on boss level `L`)

```
HP_boss(L) = round(HP_grunt(L) * boss_hp_mul * (1 + 0.012 * (L - 1)))
Reward_boss(L) = round(Reward_grunt(L) * boss_reward_mul * (1 + 0.008 * (L - 1)))
```

Extra `(1 + k*(L-1))` term makes **later** bosses slightly punchier than linear grunt scaling. Tune `k` down if bosses feel spongy.

---

## 2. Ten tower archetypes (baseline at “stock” placement)

**Columns**

- **ID** — stable key for data files.
- **Role** — gameplay tag.
- **Base cost** — first placement gold (foundation; your shop may use tiers).
- **Base DPS** — single-target sustained equivalent at **L=1** reference (no map modifiers).
- **Eff. DPS** — approximate power vs mixed waves (splash/utility folded in).
- **RPM visual** — optional display target if you keep “RPM = power” language.
- **Notes** — implementation stand‑ins until art exists.

| ID | Tower | Role | Base cost | Base DPS | Eff. DPS | RPM (visual ref) | Notes |
|----|--------|------|-----------|----------|----------|------------------|--------|
| T1 | Machine Gunner | Single-target sustain | 150 | 9.0 | 9.0 | 350–650 by upgrade | Matches current design; RPM carries scaling. |
| T2 | Rail Sniper | Burst / priority | 220 | 6.5 | 8.5 | 45 | High alpha; long cooldown; eff. high vs elites. |
| T3 | Flak Battery | Small splash | 280 | 5.5 | 7.8 | 90 | 0.35 tile splash; 2 targets eff. when clumped. |
| T4 | Cryo Projector | Slow + chip | 240 | 4.0 | 7.0 | 120 | 35% slow; eff. DPS from time-on-path. |
| T5 | Tesla Coil | Chain (3) | 320 | 4.5 | 8.0 | 75 | Chains decay 70%/hop; strong vs packs. |
| T6 | Minigun Nest | High RPM single | 260 | 10.5 | 10.5 | 800 | Glass cannon; +heat / spread optional. |
| T7 | Mortar | Delayed AoE | 340 | 3.8 | 8.5 | 18 | Shell DPS budget in splash radius. |
| T8 | Focus Laser | Ramp beam | 300 | 7.0 (ramp max 14) | 9.5 | N/A | 2s ramp to max; bursty sustained. |
| T9 | Relay Hub | Aura support | 400 | 0 | +15% allies | N/A | No direct DPS; budget as **+15% ROF** in radius. |
| T10 | Piercing Rail | Line pierce | 360 | 7.0 | 10.0 | 55 | Hits up to 3; falloff 80%/step. |

**Suggested in-run upgrade curve (per tower family, 3 tiers)**

- **Damage/RPM tier:** `stat × 1.12` per tier (stacks with your level-specific RPM steps).
- **Range tier:** +0.5 tile equivalent per tier (separate track).

**Cost scaling (when you sell “tower level” in shop meta)**

```
Shop_cost_T(L_meta) = round(Base_cost_T * (1 + 0.04 * (L_meta - 1)))
```
(Optional; keeps early roster cheap.)

---

## 3. Twelve enemy archetypes

**Relative to grunt at same L.** Speed is **multiplier vs grunt “1.0”** reference worm speed.

| ID | Enemy | hp_mul | speed_mul | reward_mul | balance_tag | Notes |
|----|--------|--------|-----------|------------|-------------|--------|
| E1 | Grunt Worm | 1.00 | 1.00 | 1.00 | 1.00 | Baseline; all formulas keyed here. |
| E2 | Runner | 0.45 | 1.65 | 0.85 | 1.00 | Harder to pin; slightly lower $/HP. |
| E3 | Brute | 2.80 | 0.75 | 1.35 | 1.00 | Soaks single-target; rewards splash/chain. |
| E4 | Armored | 1.40 | 0.90 | 1.15 | 1.00 | Treat as **effective HP ×1.35** vs non-anti-armor until you add armor stat. |
| E5 | Swarm Mite | 0.12 | 1.40 | 0.25 | 1.00 | Spawn many; reward per kill low, total wave $ similar. |
| E6 | Specter | 0.90 | 1.10 | 1.05 | 1.12 | Phases / untarget windows folded into tag. |
| E7 | Siege Mass | 3.50 | 0.55 | 1.55 | 1.00 | Mini-boss pace; weak to %HP or mortar. |
| E8 | Harrier | 0.85 | 1.25 | 1.10 | 1.08 | Flying path placeholder; small reward bump. |
| E9 | Brood Mother | 2.00 | 0.85 | 1.40 | 1.00 | On death spawns mites—account in wave budget, not single HP row. |
| E10 | Corrosive | 1.15 | 0.95 | 1.20 | 1.05 | Debuff tower ROF—effective HP bump in AI, not table. |
| E11 | Elite | 1.75 | 1.15 | 1.65 | 1.00 | Wave spice; priority for sniper/beam. |
| E12 | Summoner | 2.20 | 0.80 | 1.80 | 1.00 | Spawns adds—wave composer should reduce count elsewhere. |

**Example at L = 50 (M ≈ 5.32, grunt HP ≈ 532, reward ≈ 99)**

| ID | HP ≈ | Reward ≈ |
|----|------|----------|
| E1 | 532 | 99 |
| E2 | 239 | 74 |
| E3 | 1490 | 134 |
| E5 | 64 | 25 |
| E11 | 931 | 163 |

---

## 4. Ten bosses (spawn waves — design targets)

Spawn at stages **10, 20, 30, 40, 50, 60, 70, 80, 90, 100** (one per row). Boss index `b = 1…10`.

| Boss ID | Name (placeholder) | Spawn L | boss_hp_mul | boss_reward_mul | Notes |
|---------|-------------------|---------|-------------|-----------------|--------|
| B1 | The Segment | 10 | 18 | 14 | Tutorial boss; lower relative mul. |
| B2 | Coil Tyrant | 20 | 22 | 16 | Introduces adds (mites). |
| B3 | Glass Matriarch | 30 | 26 | 18 | Periodic shields—bump eff. HP in script. |
| B4 | Rust Colossus | 40 | 30 | 20 | Armored windows. |
| B5 | Storm Wurm | 50 | 34 | 22 | Speed phases. |
| B6 | Hollow Chorus | 60 | 38 | 24 | Summoner adds. |
| B7 | Cinder Maw | 70 | 42 | 26 | Ground AoE denial zones. |
| B8 | Starving Crown | 80 | 46 | 28 | Enrage timer. |
| B9 | Unmade Coil | 90 | 50 | 30 | Two-phase. |
| B10 | Final Spiral | 100 | 55 | 35 | Long fight; checkpoint rewards. |

Apply **§1 boss formulas** with these multipliers.

**Example — B5 at L = 50**

- `HP_grunt(50) ≈ 532`
- `HP_boss ≈ round(532 * 34 * (1 + 0.012*49)) ≈ 532 * 34 * 1.588 ≈ 28,700`
- `Reward_grunt(50) ≈ 99` → `Reward_boss ≈ round(99 * 22 * (1 + 0.008*49)) ≈ 99 * 22 * 1.392 ≈ 3,030`

(If that reward feels huge, **lower `boss_reward_mul`** or the exponent on `M` for bosses only.)

---

## 5. One-minute “is this fair?” check

At **L=1**, grunt **100 HP**, T1 gunner **9 DPS** ⇒ ~**11 s** solo kill (ignores range/movement). That matches the earlier RPM-first tuning goal.

At **L=100**, grunt **3152 HP**. Same tower without meta scaling needs **~350 s** if DPS stayed 9—so you **must** either:

- scale **tower output** with wave/tech (`DPS_player(L)`), and/or  
- **meta upgrades** between runs, and/or  
- **multiple towers** and **composite DPS** (intended).

**Suggested player power curve (foundation)**

```
DPS_effective(L_player) = DPS_base * (1 + 0.022 * (L_player - 1))
```
with `L_player` = account/tech tier 1…100 parallel to content (tune 0.022).

Align roughly:

`DPS_effective(L) ≈ 0.09 * HP_grunt(L)` at parity (9 vs 100 at L1).  
At L100: need **~283 DPS** effective vs 3152 HP → ~11 s again if solo—so **0.09 × M(L)** on gunner baseline tracks grunt scaling if you multiply baseline DPS by `M(L)` or equivalent upgrades.

---

## 6. Implementation hints (Godot)

- Keep **grunt (E1)** as the **only** row that uses `HP_grunt` / `Reward_grunt` directly; others use multipliers.
- Store **boss rows** as `{ spawn_level, hp_mul, reward_mul }` and compute at runtime from `L`.
- When assets arrive, only change **presentation** (VFX, hitbox), not the **ID** and **multipliers** unless you rebalance.

---

## 7. Revision log

- v0.1 — Initial foundation (formulas + tables). Expect everything to move.
