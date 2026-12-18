# toybox-42

> The cat's ultimate toy box — a collection of AI toys and skills for life, the universe, and software development, sponsored and created by The Coding Cat.  
> *Play with them at your own risk.*

Don't panic. Inside this toy box are reusable AI skills crafted to handle the parts of software engineering that usually make you want to throw your laptop into orbit.

## The Toybox

| Toy | Catchphrase | What it does |
| --- | --- | --- |
| [**alfred**](./skills/alfred/README.md) | *"Keeping the Batcave in order, Master Bruce."* | Manages the local multi-IDE skill and plugin architecture across Antigravity, Android Studio, and other Agent Skills tools — including profile switching, symlinks/NTFS junctions, and keeping local setups out of Git. |

## Unboxing the Toys

Clone the toybox and run [`install.sh`](./install.sh) (macOS / Linux / Git Bash) or [`install.ps1`](./install.ps1) (Windows PowerShell) to install or update specific (or all) toys into `~/.agents/skills/` (or `$SKILLS_DIR`):

```sh
git clone <repo-url>
cd toybox-42

# See what's in the toy box and what's already installed
./install.sh --list

# Install or update specific toys (symlinked by default)
./install.sh alfred

# Install or update every toy at once
./install.sh --all

# Prefer isolated copies instead of live symlinks?
./install.sh --copy --all

# Install to a different skills directory (or set $SKILLS_DIR)
./install.sh --target ~/.claude/skills alfred

# Put a toy back in the box
./install.sh --uninstall alfred
```

On Windows PowerShell (creates NTFS junctions by default):

```powershell
# See what's in the toy box and what's already installed
.\install.ps1 -List

# Install or update specific toys (junctioned by default)
.\install.ps1 alfred

# Install or update every toy at once
.\install.ps1 -All

# Prefer isolated copies instead of live junctions?
.\install.ps1 -Copy -All

# Install to a different skills directory (or set $env:SKILLS_DIR)
.\install.ps1 -Target ~/.claude/skills alfred

# Put a toy back in the box
.\install.ps1 -Uninstall alfred
```

Symlinked and junctioned toys stay automatically up to date whenever you `git pull`. For copied toys, re-run `./install.sh --copy` (or `.\install.ps1 -Copy`) to update them.

> **Note for Antigravity on Windows:** Antigravity skips NTFS junctions inside `skills/` folders, so either install with `-Copy` or register `toybox-42/skills` in `~/.gemini/config/skills.json` (or your saved profile via `alfred`'s `alfred.ps1`).

## Building New Toys

Each toy lives in its own folder under `skills/`:

```text
skills/
└── <toy-name>/
    ├── SKILL.md             # The instruction manual (frontmatter + rules)
    ├── README.md            # Optional human-friendly lore
    ├── config.example.json  # Optional template for machine-specific settings
    └── scripts/             # Optional helper scripts or supporting assets
```

Machine-specific overrides (`*.local.json`, `*.local.md`) are ignored by [`.gitignore`](./.gitignore) so you can keep personal paths and configs local without leaking them into Git.

## Disclaimer

No cats were harmed in the making of these prompts. Always inspect your diffs, double-check your junctions, and remember where your towel is.
