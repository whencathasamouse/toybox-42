---
name: alfred
description: >-
  Portable multi-IDE skill and plugin architecture for Antigravity, Android
  Studio, and other Agent Skills tools. Use when adding, moving, enabling,
  disabling, switching profiles, or troubleshooting skills across projects
  without polluting unrelated workspaces or Git history.
---

# Alfred — Local Skill Management Architecture

Keeping the Batcave in order. Follow this guide whenever installing, organizing, toggling, or switching skill profiles across IDEs and Agent Skills tools.

## Local Config & First-Time Setup

Machine-specific paths, libraries, profiles, and project mappings live outside this guide in a gitignored JSON file. Before inspecting or modifying a setup, load the user's local config in this order:

1. `<alfred-dir>/config.local.json` (gitignored inside the skill directory; preferred when `alfred` is installed via symlink, junction, or `skills.json`)
2. `~/.gemini/config/alfred.local.json` (optional fallback for `--copy` installs so re-running copy updates does not overwrite local settings)

If neither file exists yet, bootstrap one with the user:
1. Detect the user's OS (`windows`, `macos`, or `linux`) and inspect existing directories (`~/.gemini/config/skills.json`, `~/.gemini/config/skill-profiles/`, `~/.agents/skills/`, `~/.android-studio/skills/`).
2. Ask the user which skill library folders, git-backed skill repos, and active project workspaces they want Alfred to manage.
3. Copy [config.example.json](./config.example.json) to `config.local.json` (or `~/.gemini/config/alfred.local.json` for copied installs) and populate it with their paths, profiles, and exclusions.

## Core Principles

1. **Single source of truth:** Store reusable domain skills in un-discovered library directories (`<skill-library>/`) and repo-backed skill collections (`<skill-repo>/skills/`) listed in `config.local.json`. Store Antigravity profile presets in `<alfred-dir>/profiles/` (gitignored, with [default.example.json](./profiles/default.example.json) as a starter template; `--copy` installs can use `~/.gemini/config/skill-profiles/`), and wire Android Studio via links (NTFS junctions on Windows; symlinks on macOS/Linux) in `~/.android-studio/skills/` or `<project>/.agents/skills/`.
2. **Project skills (`<project>/.agents/skills/`):** Keep standalone project-specific skills (without an external repo) as real directories inside `<project>/.agents/skills/` so both Antigravity and Android Studio discover them. For repo-backed skills needed in a specific project, register them in the matching Antigravity profile (with `include_only`) and link them into `<project>/.agents/skills/` for Android Studio.
3. **Keep local setups out of Git:** When `<project>/.agents/` or `config.local.json` is for personal machine configuration rather than shared team config, ignore it locally (`.git/info/exclude` for project `.agents/` folders; `.gitignore` for `*.local.json` / `*.local.md` in skill repos).

## Standard Directory Layout

| Path | Purpose | Discovered By |
| :--- | :--- | :--- |
| `<skill-library>/` | Single source of truth for reusable domain skills (listed under `libraries` in `config.local.json`) | Only via global `skills.json` or Android Studio links |
| `<skill-repo>/skills/` | Single source of truth for repo-backed skill collections | Antigravity via saved profiles in `skills.json`; Android Studio & other agents via links |
| `<alfred-dir>/profiles/` | Saved `skills.json` presets (gitignored; starter template at [default.example.json](./profiles/default.example.json); `--copy` installs can point `antigravity.profilesDir` to `~/.gemini/config/skill-profiles/`) | Managed via [alfred.ps1](./scripts/alfred.ps1) / [alfred.sh](./scripts/alfred.sh) |
| `~/.gemini/config/skills.json` | Active global manifest (replaced from a profile when switching workspaces) | Antigravity |
| `<project>/.agents/skills/<skill>/` | Cross-IDE project-specific skills (real folders for standalone skills; links for Android Studio when backed by a central repo) | Antigravity (real folders), Android Studio (real folders + links) |
| `~/.android-studio/skills/` | Symlinks or NTFS junctions pointing to active skills in `<skill-library>/` | Android Studio |
| `~/.agents/skills/` | Universal cross-agent global skills (plus any tool-managed links listed in `config.local.json`) | Android Studio, Gemini CLI, other agents (links + real folders); Antigravity (real folders on Windows) |
| `~/.gemini/config/skills/` | Antigravity global skills (keep free of domain duplicates) | Antigravity |
| `~/.gemini/antigravity/skills/` and `~/.gemini/skills/` | Keep empty / free of duplicate copies | Antigravity / Gemini CLI |
| `~/.gemini/config/plugins/` | Bundled plugins (managed through the Plugins UI, not by moving files) | Antigravity |

## Platform & IDE Constraints

- **Workspace `.agents/skills.json` cannot point outside the workspace root:** Paths pointing outside `<project>` in `<project>/.agents/skills.json` are rejected by Antigravity (`escapes workspace root`). External skill libraries must be registered in global `~/.gemini/config/skills.json` instead.
- **Windows:**
  - **Antigravity on Windows skips NTFS directory junctions:** Do not rely on `New-Item -ItemType Junction` inside `skills/` folders for Antigravity—Antigravity skips them. Use real directories for standalone `<project>/.agents/skills/` and global `skills.json` for external libraries and repos.
  - **Removing junctions safely:** Never run `Remove-Item -Recurse` on an NTFS junction in PowerShell—delete only the junction itself with `[System.IO.Directory]::Delete($path, $false)` so the target library is untouched.
- **macOS / Linux:**
  - Use standard symbolic links (`ln -s`) when wiring skills from `<skill-library>/` or `<skill-repo>/skills/` into `~/.android-studio/skills/`, `~/.agents/skills/`, or `<project>/.agents/skills/`.
  - Prefer global `skills.json` profiles for external libraries so Antigravity profile switching stays consistent across platforms.
- **Android Studio ignores `skills.json`:** Android Studio scans actual directories and links inside `<project>/.agents/skills/`, `~/.agents/skills/`, `<project>/.android-studio/skills/`, and `~/.android-studio/skills/`.
- **Global `skills.json` applies across open Antigravity windows:** Swapping `~/.gemini/config/skills.json` affects all active Antigravity conversations on their next turn.
- **Avoid plugin/skill duplication in Antigravity:** If a bundled Antigravity plugin already provides a skill (for example, `android-cli` via `android-cli-plugin`), keep the standalone skill in `<skill-library>/` for Android Studio and list its name under `"exclude"` inside relevant Antigravity profiles (record these in `pluginOverlapExclusions` in `config.local.json`).
- **Installer hygiene (CLI skill installers):** Skill installers often write duplicate copies into `~/.agents/skills/`, `~/.gemini/config/skills/`, `~/.gemini/antigravity/skills/`, and `~/.gemini/skills/`. After running any installer:
  1. Move new or updated skills into the appropriate `<skill-library>/` directory from `config.local.json`.
  2. Delete the duplicate copies from all global skill directories (preserving any `toolManagedLinks` configured in `config.local.json`).
  3. Update `~/.android-studio/skills/` links and any affected profiles in `<alfred-dir>/profiles/` (or your configured `antigravity.profilesDir`, re-running `switch` if active).

## Quick Runbooks

### Switching & Managing Skill Profiles (Antigravity)

Use [alfred.ps1](./scripts/alfred.ps1) (Windows PowerShell) or [alfred.sh](./scripts/alfred.sh) (macOS / Linux / Git Bash) to inspect and switch `~/.gemini/config/skills.json` from `<alfred-dir>/profiles/` (or `~/.gemini/config/skill-profiles/`). Both scripts automatically read `antigravity.profilesDir` and `antigravity.skillsJson` from `config.local.json` (or `~/.gemini/config/alfred.local.json`) when present.

**Windows (PowerShell):**
- **List saved profiles (marks active):**
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File "<alfred-dir>\scripts\alfred.ps1" list
  ```
- **Check active profile and loaded entries:**
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File "<alfred-dir>\scripts\alfred.ps1" status
  ```
- **Switch active profile (takes effect on the next turn across open Antigravity conversations):**
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File "<alfred-dir>\scripts\alfred.ps1" switch <name>
  ```

**macOS / Linux / Git Bash:**
- **List saved profiles:**
  ```sh
  <alfred-dir>/scripts/alfred.sh list
  ```
- **Check active profile and loaded entries:**
  ```sh
  <alfred-dir>/scripts/alfred.sh status
  ```
- **Switch active profile:**
  ```sh
  <alfred-dir>/scripts/alfred.sh switch <name>
  ```

**Create or customize a profile:**
1. Add or edit `<name>.json` in `<alfred-dir>/profiles/` (copying from [default.example.json](./profiles/default.example.json)) using the standard `skills.json` schema (`entries` with `path`, optional `include_only`, `exclude`, or `inherits`).
2. Validate JSON syntax (`ConvertFrom-Json` on Windows, or `python3 -m json.tool` / `jq .` on macOS/Linux).
3. Run `switch` for `<name>` to activate it (and re-run `switch` after editing an already-active profile so `~/.gemini/config/skills.json` gets the updated copy).

### Add a project-specific skill
1. Place `<skill>/SKILL.md` as a real directory in `<project>/.agents/skills/<skill>/`.
2. If local-only, add `<project-relative-path>/.agents/` to `<repo-root>/.git/info/exclude`.

### Enable or disable a skill in Android Studio
- **Windows (NTFS junction):**
  - Enable:
    ```powershell
    New-Item -ItemType Junction -Path "$HOME\.android-studio\skills\<skill>" -Target "<skill-library>\<skill>"
    ```
  - Disable (leaves `<skill-library>\<skill>` intact):
    ```powershell
    [System.IO.Directory]::Delete("$HOME\.android-studio\skills\<skill>", $false)
    ```
- **macOS / Linux (symlink):**
  - Enable:
    ```sh
    ln -sfn "<skill-library>/<skill>" "${HOME}/.android-studio/skills/<skill>"
    ```
  - Disable:
    ```sh
    rm "${HOME}/.android-studio/skills/<skill>"
    ```
