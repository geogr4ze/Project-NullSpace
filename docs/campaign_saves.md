# Campaign saves and endless mode

The three slots are independent local files in `user://campaigns`. Start and Saves
both open the slot selector. Deletion requires explicit confirmation; invalid or
unsupported-version saves are not silently overwritten. Settings are still global.
Godot's existing .gitignore already excludes .godot and generated translations,
while retaining resource UID and import metadata.

## Snapshot rules

A new slot saves wave 1 immediately. Autosaves store the next wave, hull, shield,
energy, cash, score, mode, purchased levels, recovery timing and run counters.
Completed waves save after the last enemy's reward is credited. Confirmed shop
transactions save after the whole selection is applied. Closing without purchasing
discards the selection. Mid-wave exit resumes the last autosave.

Death checkpoints are independent snapshots created at the beginning and after
waves 10, 20, 30 and 40. Death on waves 1–50 replaces the autosave with the latest
checkpoint before the death screen appears (so closing the game from that screen
cannot bypass rollback). Cash, upgrades, points and counters roll back together.
Wave 50 completion saves wave 51 and displays a victory/continue screen.

Endless waves use a deterministic wave-number seed, a capped 40-enemy live budget,
a bounded roster, and rising enemy hull HP. Death after wave 50 marks the slot ended
and stores the final wave, score, killer, attack and statistics. The slot cannot be
resumed; deletion makes it available for a new campaign.

## Statistics and UI

The result screen displays the actual enemy frame (including the procedural R.U.I.N.
hull), enhancement status and fatal attack. Actual hull/shield damage and recovered
points, enemy kills, earned credits, collected energy and active combat time are
tracked. Run statistics rewind with the checkpoint; settings and sandbox are
independent. Sandbox retains free testing and refunds.

## Validation

Slot records use versioned, object-disabled Godot Variant storage and same-directory
temporary-file replacement. A failed write leaves the previous save intact and
reports an error. No cloud synchronization or anti-tamper protection is provided.
Tests use isolated temporary user directories and exercise the real campaign scene.
