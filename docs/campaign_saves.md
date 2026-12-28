# Campaign saves and endless mode

The three slots are independent local files in `user://campaigns`. Start
resumes the most recently opened valid slot, while Saves always opens the selector.
The most recent slot is remembered separately from settings; a missing, corrupt,
deleted or ended last slot falls back to the selector. Deletion requires explicit
confirmation; invalid or
unsupported-version saves are not silently overwritten. Settings are still global.
Godot's existing .gitignore already excludes .godot and generated translations,
while retaining resource UID and import metadata.

## Snapshot rules

A new slot saves wave 1 immediately. Autosaves store the next wave, hull, shield,
energy, cash, score, mode, purchased levels, recovery timing and run counters.
Each multiplied credit reward is rounded once to the nearest whole credit; both
the HUD and shop read the same integer balance. Completed waves save after the
last enemy's reward is credited. Confirmed shop
transactions save after the whole selection is applied. Closing without purchasing
discards the selection. Mid-wave exit resumes the last autosave.

## Difficulty

Choose Easy, Normal or Hard when creating a slot. The selection is locked for
that campaign, displayed beside its wave and score, and persisted in the slot.
Older slots default to Normal. Tutorial and sandbox damage remain unchanged.

- Easy stores the exact pre-wave resources and run counters when combat begins.
  Death restores the current wave's start snapshot, including during endless.
  Purchases before starting the wave are retained; progress during it is lost.
- Normal preserves the independent checkpoints at the beginning and after
  waves 10, 20, 30 and 40. Death on waves 1–50 replaces autosave with the latest
  checkpoint. Death during endless permanently ends the slot.
- Hard stores the start-of-wave snapshot for normal save/resume, doubles incoming
  hull and shield damage, and permanently ends the slot on the first death.
  The Harvester still destroys the entire active shield without spillover.
  No mode changes enemy hull, rosters or reward multipliers.

All death outcomes are persisted before the death screen, including final wave,
score, killer, attack and stats. Ended slots show read-only final statistics and
cannot be resumed. Deleting one makes the slot available for a new campaign.
Wave 50 completion saves wave 51 and displays a victory/continue screen.
Endless waves retain the deterministic wave-number seed, capped 40-enemy live
budget, bounded roster and rising enemy hull HP.

## Statistics and UI

The result screen displays the actual enemy frame (including the procedural R.U.I.N.
hull), enhancement status and fatal attack. Actual hull/shield damage and recovered
points, enemy kills, earned credits, collected energy and active combat time are
tracked. Run statistics rewind with the checkpoint; settings and sandbox are
independent. Sandbox retains free testing and refunds.

### Score and additional statistics

Each enemy retains its base score. Dash-blade kills, stunned kills and kills
inside active gravity wells each add 50% of the base; enhanced targets add 100%.
A kill within three seconds extends the streak; three kills add 25%, and six
or more add 50%. The combined multiplier is capped at 3x. Each completed wave
awards five points per wave number, plus up to that amount for damage avoidance
(relative to hull and shield capacity at wave start), plus half that amount for
a completely damage-free wave. Wave 50 grants another 500 points. These values
are initial tuning targets.

Confirmed spending, energy consumption, successful shots by weapon, successful
alternate activations, ability-assisted kills, best streak, bonus score and
flawless waves are recorded. Older slots retain their original statistics and
score; newly introduced counters start at zero. The Upgrade Bay previews tiers
without spending and animates the displayed balance only on confirmation.
Each tier fills and retracts with the same response as the hull/shield display;
queued tiers remain gold until purchase, then transition to blue.

All main, campaign and sandbox scenes instance the same viewport-covering
background. Save selection, results, settings, confirmation panels and
the Upgrade Bay use clipped holographic materialization (the content never
stretches); the sandbox control panel docks under the left HUD and automatic
enemies enter from the right. All menus use the common three-pixel theme with
responsive text padding. Settings tab content fades/reveals independently of
the outer panel, and animated slider values never write preferences.

Returning to main menu closes the modal, retracts the HUD and counts the
displayed resources and score down to zero without mutating the saved run.
The same background remains during a short intermission before the navigation
buttons materialize from their centers and the settings gear drops into place.

## Validation

Slot records use versioned, object-disabled Godot Variant storage and same-directory
temporary-file replacement. A failed write leaves the previous save intact and
reports an error. No cloud synchronization or anti-tamper protection is provided.
Tests use isolated temporary user directories and exercise the real campaign scene.

## Stable IDs and compatibility

Version-two saves write snake_case statistic IDs and numbered weapon/ability
upgrade IDs. Version-one saves are migrated in memory before validation, including
both autosave and rollback checkpoint. Original mode numbers and all purchased
levels and statistics are preserved. Version three persists difficulty and rounds legacy cash balances to whole credits.
The next successful save writes version three.
Settings binding and preference names likewise accept the prior keys.
