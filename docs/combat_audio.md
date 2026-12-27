# Combat audio

All combat sounds belong to the live player scene. The original V4 Ion Blaster
recording remains at `assets/audio/primary1_shot.wav`; Godot imports it as mono
so the spatial mixer, rather than the recording's original stereo bias,
determines the left/right balance.

- `scripts/audio/combat_audio.gd` keeps the listener centered on the player
  and aligned with the screen, regardless of the ship's rotation.
- Ion Blaster shots each have their own aim-offset source, pitch (±3.5%) and
  gain (±1 dB). A shot's direction is held during its tail while the source
  follows player translation. Existing recoil is independent of audio.
- Each successful Ion Blaster shot also triggers a reusable, blue-white
  muzzle flash (`scripts/visuals/primary1_muzzle_flash.gd`) lasting 105 ms.
  The barrel glow follows the moving muzzle, while forward sparks retain
  their original world direction. Glow/particle preferences are respected;
  the flash is independent of damage, recoil and projectile creation.
- Dash uses the approved V1 charge and a V5 immediate-attack edit of the V4 spring release
  (`assets/audio/alternate1_charge.wav` and `alternate1_launch.wav`).
  The charge is centered, boosted by 7 dB compared with its initial mix, plays
  once at its original pitch, and stops on full charge (including upgrades),
  early release or cancellation. Full-charge holds do not repeat the buildup.
  The release starts only on a successful dash: its trimmed attack peaks within
  the first 20 ms and its resonance falls away during travel. It pans along the
  committed movement direction, follows the ship, and gets louder with charge.
  Separate reserved voices allow primary/world audio to continue independently.
- Railgun discharges follow their projectile. Tanks use the same authored Ion
  Blaster recording at a quieter world-relative gain. The simultaneous two-shot
  volley uses the existing sound dispatch and rate limiter, with no warning
  sound. Each cockpit antenna reuses the same 105 ms flash with a purple
  palette; each bullet adds the usual 27 px/s backward recoil to Tank glide. Impact effects play at the
  actual contact point, ship blasts stay at the destroyed hull's location,
  and mine blasts follow the mine. Freed emitters leave a tail at the last
  position rather than cutting it off.
- World effects fade over 1,700 arena pixels. Mid-distance and far-distance
  low-pass buses route through SFX, as do the clear and primary sounds;
  the existing master and sound-effects sliders still control them.
- Four primary, two Dash and sixteen shared world voices are reserved. World
  effects are rate-limited and prioritized to avoid a wall of noise in
  crowded waves. No audio RNG is shared with gameplay. The pools stop on
  sandbox clear/reset and player death, and are destroyed with the arena.

The railgun, hull/shield impact and explosion clips are new original effects.
Remaining primary/alternate firing sounds, music and looping ambience are not authored yet.
The campaign prologue remains silent.
Tune the named constants and event gains in the audio script after listening
in stereo headphones. Headless integration tests cover positions, independent
voices, playback guards, distance routing, source lifecycle and game mechanics.
