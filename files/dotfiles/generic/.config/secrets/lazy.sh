# On-demand secrets. Nothing here talks to 1Password until a value is asked for,
# and every read goes through from_secrets, so the `secrets` TTL cache applies.
#
# Sourced from the shell config that sets SECRETS_DEFAULT_REF, and through
# $BASH_ENV for non-interactive bash (scripts, agents). The variable -> field
# map lives in $SECRETS_MAP and stays out of this repository.
#
#   se VAR                     print a value, do not export
#   se-export VAR [VAR...]     export values into the current shell
#   se-export-all              export every variable in the map
#   se-run VAR[,VAR] -- cmd    export the named variables, then run cmd

: "${SECRETS_MAP:=$HOME/.config/secrets/map}"
: "${SECRETS_TTL:=3600}"
export SECRETS_MAP SECRETS_TTL

if ! type from_secrets >/dev/null 2>&1; then
  [ -f "$HOME/.config/direnv/direnvrc" ] && source "$HOME/.config/direnv/direnvrc"
fi

_se_ref() {
  local field
  field=$(awk -F= -v k="$1" '$1==k { print $2; exit }' "$SECRETS_MAP" 2>/dev/null)
  [ -n "$field" ] || return 1
  case "$field" in
    *://*) printf '%s' "$field" ;;
    *) printf '%s/%s' "${SECRETS_DEFAULT_REF%/}" "$field" ;;
  esac
}

se() {
  local ref
  ref=$(_se_ref "$1") || {
    printf 'se: no mapping for %s in %s\n' "$1" "$SECRETS_MAP" >&2
    return 1
  }
  ( from_secrets __se_value "$ref" && printf '%s' "$__se_value" )
}

se-export() {
  local v cur ref
  for v in "$@"; do
    eval "cur=\${$v-}"
    [ -n "$cur" ] && continue
    ref=$(_se_ref "$v") || {
      printf 'se: no mapping for %s in %s\n' "$v" "$SECRETS_MAP" >&2
      return 1
    }
    from_secrets "$v" "$ref" || return 1
  done
}

se-export-all() {
  local line v
  while IFS= read -r line; do
    case "$line" in ''|'#'*) continue ;; esac
    v=${line%%=*}
    se-export "$v"
  done < "$SECRETS_MAP"
}

se-run() {
  local names="$1" oldifs
  shift
  [ "${1-}" = "--" ] && shift
  oldifs=$IFS
  IFS=,
  se-export $names || { IFS=$oldifs; return 1; }
  IFS=$oldifs
  "$@"
}

# Tools that read their token from the environment, resolved on first call.
jira() {
  se-export JIRA_API_TOKEN || return 1
  export JIRA_TOKEN="$JIRA_API_TOKEN"
  command jira "$@"
}

glab() {
  se-export GITLAB_TOKEN || return 1
  command glab "$@"
}

terraform() {
  se-export TF_TOKEN_app_terraform_io || return 1
  command terraform "$@"
}
