# Conventions (`roblox-video-skills`)

1. **Workspace Marker Isolation:** Every episode workspace uses `.rbv_episode.json` (never `.episode.json`) so `hooks/rv_guard.py` and `story-video-skills/hooks/sv_guard.py` coexist globally with zero cross-triggering.
2. **Single Source of Truth:** Numeric corridors live exclusively in `standards/*.json`. Never hardcode episode-specific characters, lore, or user filesystem paths inside `skills/`, `engine/`, or `rules/`.
3. **Lint Code Parity:** Every `XX-NN` lint code (`SC-*`, `VO-*`, `WD-*`, `SH-*`, `AU-*`, `DL-*`, `LG-*`) cited in markdown must exist in `engine/scripts/rv_lint.py` and is verified by `tools/validate_skills.py`.
