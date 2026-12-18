#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILL_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

PROFILES_DIR=""
ACTIVE_FILE=""
ACTION=""
PROFILE=""

usage() {
  cat <<'EOF'
Usage: ./alfred.sh [--profiles-dir <dir>] [--active-file <file>] [list | status | switch <profile>]

Manage Antigravity skills.json profiles.

Actions:
  list                   List saved profiles and mark the active one
  status                 Show active profile and loaded entries (default)
  switch <profile>       Switch active skills.json to <profile>

Options:
  --profiles-dir <dir>   Override saved profiles directory (default: ~/.gemini/config/skill-profiles)
  --active-file <file>   Override active skills.json path (default: ~/.gemini/config/skills.json)
  -h, --help             Show this help message
EOF
}

expand_home() {
  local p="$1"
  case "$p" in
    "~")
      printf '%s\n' "${HOME}"
      ;;
    "~/"*)
      printf '%s/%s\n' "${HOME}" "${p#~/}"
      ;;
    "~\\"*)
      printf '%s/%s\n' "${HOME}" "${p#~\\}"
      ;;
    *)
      printf '%s\n' "$p"
      ;;
  esac
}

resolve_config_path() {
  local p="$1"
  local base="$2"
  p="$(expand_home "$p")"
  case "$p" in
    /*|[A-Za-z]:[/\\]*)
      printf '%s\n' "$p"
      ;;
    *)
      p="${p#./}"
      printf '%s/%s\n' "${base%/}" "$p"
      ;;
  esac
}

detect_python() {
  local candidate out
  for candidate in python3 python; do
    if command -v "$candidate" >/dev/null 2>&1; then
      out="$("$candidate" - "${SKILL_ROOT}/SKILL.md" <<'PY' 2>/dev/null | tr -d '\r' || true
import json, sys
if len(sys.argv) > 1 and sys.argv[1]:
    print('ok')
PY
)"
      if [[ "$out" == "ok" ]]; then
        printf '%s\n' "$candidate"
        return 0
      fi
    fi
  done
  return 1
}

detect_node() {
  if command -v node >/dev/null 2>&1; then
    local out
    out="$(node -e "process.stdout.write(process.argv[1] || '')" "ok" 2>/dev/null | tr -d '\r' || true)"
    if [[ "$out" == "ok" ]]; then
      return 0
    fi
  fi
  return 1
}

PYTHON_BIN=""
if PYTHON_BIN="$(detect_python)"; then
  :
else
  PYTHON_BIN=""
fi

HAS_JQ=false
if command -v jq >/dev/null 2>&1; then
  HAS_JQ=true
fi

HAS_NODE=false
if detect_node; then
  HAS_NODE=true
fi

find_local_config() {
  local candidate
  for candidate in "${SKILL_ROOT}/config.local.json" "${HOME}/.gemini/config/alfred.local.json"; do
    if [[ -f "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

read_config_field() {
  local config_file="$1"
  local field="$2"
  if [[ -n "${PYTHON_BIN}" ]]; then
    "${PYTHON_BIN}" - "$config_file" "$field" <<'PY' 2>/dev/null | tr -d '\r' || true
import json, sys
with open(sys.argv[1], 'r', encoding='utf-8') as f:
    data = json.load(f)
val = data.get('antigravity', {}).get(sys.argv[2], '')
if isinstance(val, str) and val:
    print(val)
PY
  elif [[ "${HAS_JQ}" == true ]]; then
    jq -r --arg k "$field" '.antigravity[$k] // empty' "$config_file" 2>/dev/null | tr -d '\r' || true
  elif [[ "${HAS_NODE}" == true ]]; then
    node -e "
const fs = require('fs');
const data = JSON.parse(fs.readFileSync(process.argv[1], 'utf8'));
const val = (data.antigravity || {})[process.argv[2]];
if (typeof val === 'string' && val) process.stdout.write(val + '\n');
" "$config_file" 2>/dev/null | tr -d '\r' || true
  fi
}

sha256_file() {
  local file="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$file" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$file" | awk '{print $1}'
  else
    echo "Error: neither sha256sum nor shasum is available." >&2
    exit 1
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --profiles-dir)
      if [[ $# -lt 2 ]]; then
        echo "Error: --profiles-dir requires a directory argument." >&2
        exit 1
      fi
      PROFILES_DIR="$2"
      shift 2
      ;;
    --active-file)
      if [[ $# -lt 2 ]]; then
        echo "Error: --active-file requires a file argument." >&2
        exit 1
      fi
      ACTIVE_FILE="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    list|status|switch)
      if [[ -n "${ACTION}" ]]; then
        echo "Error: unexpected argument '$1'." >&2
        usage >&2
        exit 1
      fi
      ACTION="$1"
      shift
      if [[ "${ACTION}" == "switch" && $# -gt 0 && "$1" != -* ]]; then
        PROFILE="$1"
        shift
      fi
      ;;
    -*)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
    *)
      echo "Unexpected argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

ACTION="${ACTION:-status}"

LOCAL_CONFIG=""
if LOCAL_CONFIG="$(find_local_config)"; then
  :
else
  LOCAL_CONFIG=""
fi

if [[ -n "${PROFILES_DIR}" ]]; then
  PROFILES_DIR="$(resolve_config_path "${PROFILES_DIR}" "$(pwd)")"
else
  if [[ -n "${LOCAL_CONFIG}" ]]; then
    PROFILES_DIR="$(read_config_field "${LOCAL_CONFIG}" "profilesDir")"
  fi
  if [[ -n "${PROFILES_DIR}" ]]; then
    PROFILES_DIR="$(resolve_config_path "${PROFILES_DIR}" "$(dirname "${LOCAL_CONFIG}")")"
  else
    has_repo_profiles=false
    if [[ -d "${SKILL_ROOT}/profiles" ]]; then
      for f in "${SKILL_ROOT}/profiles"/*.json; do
        if [[ -f "$f" && "$f" != *.example.json ]]; then
          has_repo_profiles=true
          break
        fi
      done
    fi
    if [[ "${has_repo_profiles}" == true ]]; then
      PROFILES_DIR="${SKILL_ROOT}/profiles"
    else
      PROFILES_DIR="${HOME}/.gemini/config/skill-profiles"
    fi
  fi
fi

if [[ -n "${ACTIVE_FILE}" ]]; then
  ACTIVE_FILE="$(resolve_config_path "${ACTIVE_FILE}" "$(pwd)")"
else
  if [[ -n "${LOCAL_CONFIG}" ]]; then
    ACTIVE_FILE="$(read_config_field "${LOCAL_CONFIG}" "skillsJson")"
  fi
  if [[ -n "${ACTIVE_FILE}" ]]; then
    ACTIVE_FILE="$(resolve_config_path "${ACTIVE_FILE}" "$(dirname "${LOCAL_CONFIG}")")"
  else
    ACTIVE_FILE="${HOME}/.gemini/config/skills.json"
  fi
fi

get_saved_profiles() {
  if [[ ! -d "${PROFILES_DIR}" ]]; then
    return 0
  fi
  local file
  for file in "${PROFILES_DIR}"/*.json; do
    [[ -f "$file" && "$file" != *.example.json ]] && printf '%s\n' "$file"
  done | sort
}

get_matching_profile_names() {
  if [[ ! -f "${ACTIVE_FILE}" ]]; then
    return 0
  fi
  local active_hash p p_hash base
  active_hash="$(sha256_file "${ACTIVE_FILE}")"
  while IFS= read -r p; do
    [[ -z "$p" ]] && continue
    p_hash="$(sha256_file "$p")"
    if [[ "$p_hash" == "$active_hash" ]]; then
      base="$(basename "$p" .json)"
      printf '%s\n' "$base"
    fi
  done < <(get_saved_profiles)
}

validate_json_file() {
  local file="$1"
  if [[ -n "${PYTHON_BIN}" ]]; then
    "${PYTHON_BIN}" -m json.tool "$file" >/dev/null
  elif [[ "${HAS_JQ}" == true ]]; then
    jq empty "$file" >/dev/null
  elif [[ "${HAS_NODE}" == true ]]; then
    node -e "JSON.parse(require('fs').readFileSync(process.argv[1], 'utf8'));" "$file" >/dev/null
  fi
}

print_status_entries() {
  if [[ -n "${PYTHON_BIN}" ]]; then
    "${PYTHON_BIN}" - "${ACTIVE_FILE}" <<'PY'
import json, sys
with open(sys.argv[1], 'r', encoding='utf-8') as f:
    data = json.load(f)
entries = data.get('entries') or []
inherits = data.get('inherits') or []
print(f"Entries ({len(entries)}), Inherits ({len(inherits)}):")
for e in entries:
    inc = len(e.get('include_only') or [])
    exc = len(e.get('exclude') or [])
    print(f"  - path: {e.get('path', '')} | include_only: {inc} | exclude: {exc}")
for i in inherits:
    inc = len(i.get('include_only') or [])
    exc = len(i.get('exclude') or [])
    print(f"  - inherits: {i.get('path', '')} | include_only: {inc} | exclude: {exc}")
PY
  elif [[ "${HAS_JQ}" == true ]]; then
    jq -r '
      (.entries // []) as $e |
      (.inherits // []) as $i |
      "Entries (\($e | length)), Inherits (\($i | length)):",
      ($e[] | "  - path: \(.path // "") | include_only: \((.include_only // []) | length) | exclude: \((.exclude // []) | length)"),
      ($i[] | "  - inherits: \(.path // "") | include_only: \((.include_only // []) | length) | exclude: \((.exclude // []) | length)")
    ' "${ACTIVE_FILE}"
  elif [[ "${HAS_NODE}" == true ]]; then
    node -e "
const fs = require('fs');
const data = JSON.parse(fs.readFileSync(process.argv[1], 'utf8'));
const entries = Array.isArray(data.entries) ? data.entries : [];
const inherits = Array.isArray(data.inherits) ? data.inherits : [];
console.log('Entries (' + entries.length + '), Inherits (' + inherits.length + '):');
for (const e of entries) {
  const inc = Array.isArray(e.include_only) ? e.include_only.length : 0;
  const exc = Array.isArray(e.exclude) ? e.exclude.length : 0;
  console.log('  - path: ' + (e.path || '') + ' | include_only: ' + inc + ' | exclude: ' + exc);
}
for (const i of inherits) {
  const inc = Array.isArray(i.include_only) ? i.include_only.length : 0;
  const exc = Array.isArray(i.exclude) ? i.exclude.length : 0;
  console.log('  - inherits: ' + (i.path || '') + ' | include_only: ' + inc + ' | exclude: ' + exc);
}
" "${ACTIVE_FILE}"
  else
    echo "Entries: (install python3, jq, or node to inspect entry details)"
  fi
}

case "${ACTION}" in
  list)
    mapfile -t profiles < <(get_saved_profiles)
    if [[ ${#profiles[@]} -eq 0 ]]; then
      echo "No saved profiles found in ${PROFILES_DIR}"
      exit 0
    fi
    mapfile -t active_names < <(get_matching_profile_names)
    for p in "${profiles[@]}"; do
      base="$(basename "$p" .json)"
      is_active=false
      for a in "${active_names[@]:-}"; do
        if [[ "$a" == "$base" ]]; then
          is_active=true
          break
        fi
      done
      if [[ "$is_active" == true ]]; then
        echo "* ${base} (active)"
      else
        echo "  ${base}"
      fi
    done
    ;;

  status)
    if [[ ! -f "${ACTIVE_FILE}" ]]; then
      echo "Active profile: none (skills.json missing at ${ACTIVE_FILE})"
      exit 0
    fi
    mapfile -t active_names < <(get_matching_profile_names)
    if [[ ${#active_names[@]} -gt 0 ]]; then
      label="$(IFS=', '; echo "${active_names[*]}")"
    else
      label="custom (does not match any saved profile)"
    fi
    echo "Active profile: ${label}"
    print_status_entries
    ;;

  switch)
    if [[ -z "${PROFILE}" ]]; then
      echo "Error: a <profile> name is required for 'switch'." >&2
      exit 1
    fi
    profile_name="${PROFILE%.json}"
    source_path="${PROFILES_DIR}/${profile_name}.json"
    if [[ ! -f "${source_path}" ]]; then
      available=""
      while IFS= read -r p; do
        [[ -z "$p" ]] && continue
        base="$(basename "$p" .json)"
        available="${available:+${available}, }${base}"
      done < <(get_saved_profiles)
      echo "Error: Profile '${profile_name}' not found at ${source_path}. Available: ${available}" >&2
      exit 1
    fi

    validate_json_file "${source_path}"

    mkdir -p "$(dirname "${ACTIVE_FILE}")"
    cp "${source_path}" "${ACTIVE_FILE}"

    src_hash="$(sha256_file "${source_path}")"
    dst_hash="$(sha256_file "${ACTIVE_FILE}")"
    if [[ "${src_hash}" != "${dst_hash}" ]]; then
      echo "Error: Hash mismatch after copying '${source_path}' to '${ACTIVE_FILE}'." >&2
      exit 1
    fi

    echo "Switched active skills.json to profile '${profile_name}' (SHA256=${dst_hash})."
    echo "Antigravity will load the updated skills on the next turn."
    ;;
esac
