# alfred

> "Keeping the Batcave in order, Master Bruce." — Alfred Pennyworth (kinda)

A portable multi-IDE skill and plugin management skill for **Antigravity**, **Android Studio**, and other Agent Skills tools. Alfred keeps reusable skills in a single source of truth, switches Antigravity skill profiles cleanly across workspaces, wires IDE links (symlinks on macOS/Linux, NTFS junctions on Windows), and keeps personal skill setups out of your project's Git history.

## Setup (Local Config & Profiles)

Alfred separates general instructions ([`SKILL.md`](./SKILL.md)) from your machine-specific paths (`config.local.json`) and saved Antigravity presets (`./profiles/*.json`), both of which are gitignored.

1. **Quickest way:** Invoke `/alfred` and ask it to set up your local config — it will inspect your OS, skill folders, and profiles, then generate `config.local.json` for you.
2. **Manual way:** Copy [`config.example.json`](./config.example.json) to `config.local.json` and [`profiles/default.example.json`](./profiles/default.example.json) to `profiles/<name>.json`, then update them with your library paths, repos, projects, and profile entries.

> **Using `--copy` installs?** Place your local config at `~/.gemini/config/alfred.local.json` and set `antigravity.profilesDir` to `~/.gemini/config/skill-profiles` so re-running `./install.sh --copy` or `.\install.ps1 -Copy` never overwrites your settings or profiles.

## Profile Switching

Switch Antigravity's active `~/.gemini/config/skills.json` from your saved presets in `./profiles/` (or your configured `antigravity.profilesDir`) using the bundled helper scripts:

**Windows (PowerShell):**

```powershell
# List saved profiles (marks the active one)
.\scripts\alfred.ps1 list

# Inspect active profile and loaded entries
.\scripts\alfred.ps1 status

# Switch to another profile
.\scripts\alfred.ps1 switch <name>
```

**macOS / Linux / Git Bash:**

```sh
# List saved profiles (marks the active one)
./scripts/alfred.sh list

# Inspect active profile and loaded entries
./scripts/alfred.sh status

# Switch to another profile
./scripts/alfred.sh switch <name>
```

Both scripts automatically read `antigravity.profilesDir` and `antigravity.skillsJson` from `config.local.json` (or `~/.gemini/config/alfred.local.json`) if present, or fall back to `./profiles/` (if populated) and `~/.gemini/config/`.

## Skill Instructions

See [`SKILL.md`](./SKILL.md) for the full architecture, platform constraints (NTFS junctions vs. symlinks), and runbooks.
