#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS_SRC="${SCRIPT_DIR}/skills"
TARGET_DIR="${SKILLS_DIR:-${HOME}/.agents/skills}"

MODE="symlink"
ACTION="install"
FORCE=false
SELECT_ALL=false
SELECTED=()

usage() {
  cat <<'EOF'
Usage: ./install.sh [options] [skill ...]

Install or update skills from toybox-42 into your local skills directory.

Options:
  -a, --all            Install or update all skills
  -l, --list           List available skills and their install status
  -c, --copy           Copy skill files instead of symlinking
  -t, --target <dir>   Target skills directory (default: ~/.agents/skills or $SKILLS_DIR)
  -f, --force          Replace existing real directories when symlinking
  -u, --uninstall      Remove selected (or --all) skills from the target directory
  -h, --help           Show this help message

Examples:
  ./install.sh --list
  ./install.sh --all
  ./install.sh alfred
  ./install.sh --copy --all
  ./install.sh --target ~/.claude/skills alfred
  ./install.sh --uninstall alfred
EOF
}

discover_skills() {
  local dir
  for dir in "${SKILLS_SRC}"/*/; do
    [[ -f "${dir}SKILL.md" ]] && basename "${dir}"
  done | sort
}

skill_exists() {
  local name="$1"
  [[ -n "${name}" && "${name}" != *"/"* && -f "${SKILLS_SRC}/${name}/SKILL.md" ]]
}

list_skills() {
  echo "Available skills in ${SKILLS_SRC} (target: ${TARGET_DIR}):"
  local skill dest status
  while IFS= read -r skill; do
    [[ -z "${skill}" ]] && continue
    dest="${TARGET_DIR}/${skill}"
    if [[ -L "${dest}" ]]; then
      status="installed (symlink -> $(readlink "${dest}"))"
    elif [[ -d "${dest}" ]]; then
      status="installed (copy)"
    else
      status="not installed"
    fi
    printf "  %-28s %s\n" "${skill}" "${status}"
  done < <(discover_skills)
}

install_skill() {
  local skill="$1"
  local src="${SKILLS_SRC}/${skill}"
  local dest="${TARGET_DIR}/${skill}"

  if [[ "${MODE}" == "symlink" ]]; then
    if [[ -e "${dest}" && ! -L "${dest}" ]]; then
      if [[ "${FORCE}" == true ]]; then
        rm -rf "${dest}"
      else
        echo "Skip ${skill}: ${dest} already exists and is not a symlink (re-run with --force to replace)." >&2
        return 1
      fi
    fi
    ln -sfn "${src}" "${dest}"
    echo "Linked   ${skill} -> ${dest}"
  else
    rm -rf "${dest}"
    cp -R "${src}" "${dest}"
    echo "Copied   ${skill} -> ${dest}"
  fi
}

uninstall_skill() {
  local skill="$1"
  local dest="${TARGET_DIR}/${skill}"

  if [[ -L "${dest}" || -e "${dest}" ]]; then
    rm -rf "${dest}"
    echo "Removed  ${skill} (${dest})"
  else
    echo "Absent   ${skill} (not installed in ${TARGET_DIR})"
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -a|--all)
      SELECT_ALL=true
      shift
      ;;
    -l|--list)
      ACTION="list"
      shift
      ;;
    -c|--copy)
      MODE="copy"
      shift
      ;;
    -t|--target)
      if [[ $# -lt 2 ]]; then
        echo "Error: --target requires a directory argument." >&2
        exit 1
      fi
      TARGET_DIR="$2"
      shift 2
      ;;
    -f|--force)
      FORCE=true
      shift
      ;;
    -u|--uninstall|--remove)
      ACTION="uninstall"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
    *)
      SELECTED+=("$1")
      shift
      ;;
  esac
done

if [[ ! -d "${SKILLS_SRC}" ]]; then
  echo "Error: skills directory not found at ${SKILLS_SRC}" >&2
  exit 1
fi

if [[ "${ACTION}" == "list" ]]; then
  list_skills
  exit 0
fi

if [[ "${SELECT_ALL}" == true ]]; then
  SELECTED=()
  while IFS= read -r s; do
    [[ -n "${s}" ]] && SELECTED+=("${s}")
  done < <(discover_skills)
fi

if [[ ${#SELECTED[@]} -eq 0 ]]; then
  usage
  echo ""
  list_skills
  exit 0
fi

for skill in "${SELECTED[@]}"; do
  if ! skill_exists "${skill}"; then
    echo "Error: unknown skill '${skill}'." >&2
    echo "" >&2
    list_skills >&2
    exit 1
  fi
done

if [[ "${ACTION}" == "install" ]]; then
  mkdir -p "${TARGET_DIR}"
fi

STATUS=0
for skill in "${SELECTED[@]}"; do
  if [[ "${ACTION}" == "install" ]]; then
    install_skill "${skill}" || STATUS=1
  else
    uninstall_skill "${skill}" || STATUS=1
  fi
done

exit "${STATUS}"
