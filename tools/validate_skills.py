#!/usr/bin/env python3
"""validate_skills.py — Structural & cross-reference validator for roblox-video-skills v1.0.0."""
from __future__ import annotations

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parents[1])
errors: list[str] = []
warns: list[str] = []

REQ_TOP_DIRS = {"skills", "standards", "engine", "tools", "rules", "hooks", "roles", "schemas", "tests", "assets", ".claude-plugin"}
REQ_TOP_FILES = {"plugin.json", "hooks.json", "README.md", "CHANGELOG.md", "CONVENTIONS.md"}

for d in REQ_TOP_DIRS:
    if not (ROOT / d).is_dir():
        errors.append(f"E01 missing top-level directory: {d}/")
for f in REQ_TOP_FILES:
    if not (ROOT / f).is_file():
        errors.append(f"E01 missing top-level file: {f}")

# 1. Validate skills/rbv-*
NAME_RE = re.compile(r"^rbv-[a-z0-9]+(?:-[a-z0-9]+)*$")
skill_dirs = sorted(p for p in (ROOT / "skills").iterdir() if p.is_dir()) if (ROOT / "skills").is_dir() else []
if len(skill_dirs) < 7:
    errors.append(f"E02 expected >= 7 rbv-* skills, found {len(skill_dirs)}")

docs: dict[pathlib.Path, str] = {}
for sd in skill_dirs:
    if not NAME_RE.match(sd.name):
        errors.append(f"E03 invalid skill directory name: {sd.name}")
    sk = sd / "SKILL.md"
    if not sk.is_file():
        errors.append(f"E04 {sd.name}: missing SKILL.md")
        continue
    txt = sk.read_text(encoding="utf-8")
    m = re.match(r"^---\r?\n(.*?)\r?\n---\r?\n", txt, re.S)
    if not m:
        errors.append(f"E05 {sd.name}: missing YAML frontmatter")
        continue
    fm = dict(re.findall(r"^(\w+):\s*(.*)$", m.group(1), re.M))
    if fm.get("name") != sd.name:
        errors.append(f"E06 {sd.name}: frontmatter name '{fm.get('name')}' != directory")
    desc = fm.get("description", "").strip()
    if not (150 <= len(desc) <= 1024):
        errors.append(f"E07 {sd.name}: description length {len(desc)} outside [150, 1024]")
    if "<" in desc or ">" in desc:
        errors.append(f"E08 {sd.name}: description contains forbidden < or >")
    if not desc.startswith("Use when "):
        errors.append(f"E09 {sd.name}: description must start with 'Use when '")
    if txt.count("\n") > 500:
        errors.append(f"E10 {sd.name}: SKILL.md exceeds 500 lines")
    ref_dir = sd / "references"
    if ref_dir.is_dir():
        for rf in sorted(ref_dir.glob("*.md")):
            if rf.name not in txt:
                errors.append(f"E11 {sd.name}: reference '{rf.name}' not cited in SKILL.md")
            docs[rf] = rf.read_text(encoding="utf-8")
    docs[sk] = txt

for extra in ("README.md", "CONVENTIONS.md", "rules/AGENTS.md"):
    ep = ROOT / extra
    if ep.is_file():
        docs[ep] = ep.read_text(encoding="utf-8")

# 2. Verify every lint code XX-NN cited in docs exists in engine/scripts/rv_lint.py
lint_src = (ROOT / "engine" / "scripts" / "rv_lint.py").read_text(encoding="utf-8") if (ROOT / "engine" / "scripts" / "rv_lint.py").is_file() else ""
impl_codes = set(re.findall(r"\b(SC|VO|WD|SH|AU|DL|LG)-\d{2}\b", ""))
impl_full = set(re.findall(r"\b(?:SC|VO|WD|SH|AU|DL|LG)-\d{2}\b", lint_src))

# Expand ranges like SC-01..SC-10 in docs and verify endpoints exist in rv_lint.py
LINT_TOK_RE = re.compile(r"\b(?:SC|VO|WD|SH|AU|DL|LG)-\d{2}\b")
for dp, dtxt in docs.items():
    for code in set(LINT_TOK_RE.findall(dtxt)):
        if code not in impl_full:
            errors.append(f"E12 {dp.relative_to(ROOT)}: cites unimplemented lint ID '{code}'")

# 3. Verify scripts/<name>.py and tools/<name>.py references exist
for dp, dtxt in docs.items():
    for sm in re.findall(r"\bscripts/([a-z0-9_]+\.py)\b", dtxt):
        if not (ROOT / "engine" / "scripts" / sm).is_file():
            errors.append(f"E13 {dp.relative_to(ROOT)}: missing engine/scripts/{sm}")
    for tm in re.findall(r"\btools/([a-z0-9_]+\.py)\b", dtxt):
        if not (ROOT / "tools" / tm).is_file():
            errors.append(f"E14 {dp.relative_to(ROOT)}: missing tools/{tm}")

# 4. Version parity
p1 = json.loads((ROOT / "plugin.json").read_text(encoding="utf-8")).get("version")
p2 = json.loads((ROOT / ".claude-plugin" / "plugin.json").read_text(encoding="utf-8")).get("version")
chg = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8") if (ROOT / "CHANGELOG.md").is_file() else ""
m_chg = re.search(r"^##\s+`?v(\d+\.\d+\.\d+)`?", chg, re.M)
v_chg = m_chg.group(1) if m_chg else None
if len({p1, p2, v_chg}) != 1:
    errors.append(f"E15 version mismatch: plugin.json={p1}, .claude-plugin={p2}, CHANGELOG.md={v_chg}")

if errors:
    for e in errors:
        print(f"ERROR: {e}")
    sys.exit(1)

print(f"validate_skills: {len(skill_dirs)} skills, {len(impl_full)} lint rules implemented, 0 errors, {len(warns)} warnings")
