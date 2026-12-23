NON_INTERACTIVE=false

load_dotenv() {
  [ -f .env ] || return 0
  local line key value
  while IFS= read -r line || [ -n "${line}" ]; do
    line="${line#export }"
    [[ "${line}" =~ ^[[:space:]]*([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]] || continue
    key="${BASH_REMATCH[1]}"
    value="${BASH_REMATCH[2]}"
    if [[ "${value}" =~ ^\"(.*)\"$ ]] || [[ "${value}" =~ ^\'(.*)\'$ ]]; then
      value="${BASH_REMATCH[1]}"
    fi
    [ -n "${!key+x}" ] || export "${key}=${value}"
  done < .env
}

need() {
  local var="$1" question="$2" default="${3:-}" answer
  [ -n "${!var:-}" ] && return 0
  if [ "${NON_INTERACTIVE}" = true ]; then
    if [ -z "${default}" ]; then
      echo "${var} is required (argument or environment variable)" >&2
      exit 1
    fi
    printf -v "${var}" '%s' "${default}"
    return 0
  fi
  if [ -n "${default}" ]; then
    read -r -p "${question} [${default}]: " answer
  else
    read -r -p "${question}: " answer
  fi
  answer="${answer:-${default}}"
  if [ -z "${answer}" ]; then
    echo "${var} is required" >&2
    exit 1
  fi
  printf -v "${var}" '%s' "${answer}"
}

confirm() {
  local answer
  if [ "${NON_INTERACTIVE}" = true ]; then
    echo "$1 yes (--non-interactive)"
    return 0
  fi
  read -r -p "$1 [y/N]: " answer
  if [[ ! "${answer}" =~ ^[Yy]$ ]]; then
    echo "Aborted"
    exit 1
  fi
}
