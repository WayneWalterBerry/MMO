# Sound Plans Moved From Architecture Docs

Plans removed from `docs/architecture/engine/`, in their original wording. Each section is headed with its source path.

---

## Source: docs/architecture/engine/sound-system.md

### File Format & Assets

**Format:** OGG Opus at 48 kbps, mono (not stereo)  
**Extension:** `.opus` (OGG Opus container)  
**Directory:** `assets/sounds/{category}/{name}.opus`  
**Size:** ~6 KB/sec; MVP ~230 KB total (all 24 files)  
**License:** CC0 or CC-BY (no CC-BY-NC for commercial flexibility)

#### Categories

- `creatures/` — Creature vocalizations
- `objects/` — Object interaction sounds
- `combat/` — Impact and hit sounds
- `ambient/` — Room atmospheres
- `ui/` — UI confirmations (phase 2)

### Rollback & Recovery

If sound system fails:

1. **Code revert:** `git revert HEAD~N` to undo sound commits
2. **Redeploy:** Run `web/deploy.ps1` without sound directory
3. **Game continues:** All bridge calls are `pcall()`-wrapped; missing sounds cause silent fails, never crashes
4. **Verify:** Load game, confirm no JS errors, no sound-related logs

Sound system is designed to be completely removable without breaking the game. Text-canonical design ensures this invariant.

### Sound-Specific Logs

Debug mode (TODO: implement in Phase 2) will log:
- `SOUND_LOAD: {filename} → {handle}`
- `SOUND_PLAY: {play_id} {filename}`
- `SOUND_STOP: {play_id}`
- `SOUND_EVICT: {old_id} (capacity reached)`

### Future Directions (Phase 2+)

- **Time-of-day ambients:** Different room sounds at day vs. night
- **Spatial audio:** Sound panning based on object location
- **UI sounds:** Button clicks, error beeps
- **Music tracks:** Background themes (separate from SFX)
- **Volume presets:** Sound vs. ambient independently controllable
- **Speech synthesis:** Text-to-speech for narration (accessibility)
