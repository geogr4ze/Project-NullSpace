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
- Railgun discharges follow their projectile, impact effects play at the
  actual contact point, ship blasts stay at the destroyed hull's location,
  and mine blasts follow the mine. Freed emitters leave a tail at the last
  position rather than cutting it off.
- World effects fade over 1,700 arena pixels. Mid-distance and far-distance
  low-pass buses route through SFX, as do the clear and primary sounds;
  the existing master and sound-effects sliders still control them.
- Four primary voices and sixteen shared world voices are reserved. World
  effects are rate-limited and prioritized to avoid a wall of noise in
  crowded waves. No audio RNG is shared with gameplay. The pools stop on
  sandbox reset and player death, and are destroyed with the arena.

The railgun, hull/shield impact and explosion clips are new original effects.
Other primary/alternate firing sounds and looping ambience are not authored yet.
Tune the named constants and event gains in the audio script after listening
in stereo headphones. Headless integration tests cover positions, independent
voices, playback guards, distance routing, source lifecycle and game mechanics.
