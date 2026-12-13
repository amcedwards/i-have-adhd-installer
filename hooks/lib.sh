# Shared helpers, sourced by install.sh and always-on.sh. POSIX sh.

# True for a full 40-character lowercase hex sha.
is_sha() {
  [ "${#1}" -eq 40 ] || return 1
  case "$1" in *[!0-9a-f]*) return 1 ;; esac
  return 0
}

is_int() {
  case "$1" in '' | *[!0-9]*) return 1 ;; esac
  return 0
}

# with_timeout SECONDS CMD...  Runs CMD with a time limit when `timeout` exists.
with_timeout() {
  _secs=$1
  shift
  if command -v timeout >/dev/null 2>&1; then
    timeout "$_secs" "$@"
  else
    "$@"
  fi
}

# Reads stdin, prints it escaped for use inside a JSON string.
json_escape() {
  tab=$(printf '\t')
  tr -d '\000-\010\013-\037' |
    sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e "s/$tab/\\\\t/g" |
    awk 'BEGIN { ORS = "" } NR > 1 { print "\\n" } { print }'
}
