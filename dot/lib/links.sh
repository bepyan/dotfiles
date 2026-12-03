# shellcheck shell=bash
# Link manifest engine. Manifest lines are `SOURCE -> TARGET`.
# Manifest paths use a literal `~/`, so quoted tildes are intended.
# shellcheck disable=SC2088

# Parses FILE into DOT__L_* arrays. Returns 1 if any line is invalid.
dot::_links_parse() {
  local file=$1 line n=0 bad=0 src tgt exp path i
  DOT__L_SRC=() DOT__L_TGT=() DOT__L_EXP=() DOT__L_PATH=()
  if [ ! -f "$file" ]; then
    dot::_err "manifest not found: $file"
    return 1
  fi
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    line=${line%$'\r'}
    line=${line#"${line%%[![:space:]]*}"}
    line=${line%"${line##*[![:space:]]}"}
    case $line in '' | '#'*) continue ;; esac
    case $line in
      *' -> '*' -> '*)
        dot::_err "$file:$n: more than one ' -> '"
        bad=1
        continue
        ;;
      *' -> '*) ;;
      *)
        dot::_err "$file:$n: expected 'SOURCE -> TARGET'"
        bad=1
        continue
        ;;
    esac
    src=${line%% -> *}
    tgt=${line#* -> }
    case $src in
      '~/'?*) exp=$HOME/${src:2} ;;
      '' | /* | '~'*)
        dot::_err "$file:$n: SOURCE must be relative to the root or start with ~/: $src"
        bad=1
        continue
        ;;
      *) exp=$DOT_ROOT/$src ;;
    esac
    case $tgt in
      */)
        dot::_err "$file:$n: TARGET must not end with /: $tgt"
        bad=1
        continue
        ;;
      '~/'?*) path=$HOME/${tgt:2} ;;
      *)
        dot::_err "$file:$n: TARGET must start with ~/: $tgt"
        bad=1
        continue
        ;;
    esac
    i=0
    while [ "$i" -lt "${#DOT__L_PATH[@]}" ]; do
      if [ "${DOT__L_PATH[i]}" = "$path" ]; then
        dot::_err "$file:$n: duplicate TARGET: $tgt"
        bad=1
        continue 2
      fi
      i=$((i + 1))
    done
    DOT__L_SRC+=("$src")
    DOT__L_TGT+=("$tgt")
    DOT__L_EXP+=("$exp")
    DOT__L_PATH+=("$path")
  done <"$file"
  return "$bad"
}

# True if the real path of TARGET's parent is inside DOT_ROOT.
dot::_links_in_root() {
  local d
  d=$(dirname "$1")
  while [ ! -d "$d" ]; do d=$(dirname "$d"); done
  d=$(cd -P "$d" && pwd -P)
  case $d/ in "$DOT_ROOT"/*) return 0 ;; esac
  return 1
}

# Sets DOT__S to the state of manifest entry $1.
dot::_links_state() {
  local i=$1
  local src=${DOT__L_SRC[i]} exp=${DOT__L_EXP[i]} path=${DOT__L_PATH[i]}
  case $src in
    '~/'*) ;;
    *)
      if [ ! -e "$DOT_ROOT/$src" ]; then
        DOT__S=NO_SOURCE
        return 0
      fi
      ;;
  esac
  if dot::_links_in_root "$path"; then
    DOT__S=IN_ROOT
  elif [ -L "$path" ]; then
    if [ "$(readlink "$path")" = "$exp" ]; then DOT__S=OK; else DOT__S=WRONG; fi
  elif [ -e "$path" ]; then
    DOT__S=CONFLICT
  else
    DOT__S=MISSING
  fi
}

# Sets DOT__ORPHANS to links in manifest target directories that point into
# DOT_ROOT or below a manifest target but are not declared.
dot::_links_orphans() {
  local dirs=() d i l v p known
  DOT__ORPHANS=()
  for p in ${DOT__L_PATH[@]+"${DOT__L_PATH[@]}"}; do
    d=$(dirname "$p")
    known=0
    for i in ${dirs[@]+"${dirs[@]}"}; do
      if [ "$i" = "$d" ]; then known=1; fi
    done
    if [ "$known" = 0 ]; then dirs+=("$d"); fi
  done
  for d in ${dirs[@]+"${dirs[@]}"}; do
    if [ ! -d "$d" ]; then continue; fi
    # 레포 안의 링크는 원본이다. IN_ROOT 항목의 부모를 따라 들어가 지우지 않게 한다.
    case "$(cd -P "$d" && pwd -P)/" in "$DOT_ROOT"/*) continue ;; esac
    while IFS= read -r l; do
      known=0
      for p in "${DOT__L_PATH[@]}"; do
        if [ "$p" = "$l" ]; then known=1; fi
      done
      if [ "$known" = 1 ]; then continue; fi
      v=$(readlink "$l")
      case $v in "$DOT_ROOT"/*) known=2 ;; esac
      for p in "${DOT__L_PATH[@]}"; do
        case $v in "$p"/*) known=2 ;; esac
      done
      if [ "$known" = 2 ]; then DOT__ORPHANS+=("$l"); fi
    done < <(find -H "$d" -mindepth 1 -maxdepth 1 -type l 2>/dev/null | sort)
  done
}

dot::_links_op() {
  if [ "${DOT_DRY_RUN:-0}" = 1 ]; then return 0; fi
  "$@"
}

dot::_links_say() {
  local pre=''
  if [ "${DOT_DRY_RUN:-0}" = 1 ]; then pre="${DOT__DIM}[dry-run]${DOT__RESET} "; fi
  printf '  %s%s\n' "$pre" "$*"
}

dot::_links_tilde() {
  case $1 in
    "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;;
    *) printf '%s' "$1" ;;
  esac
}

dot::links_apply() {
  local file=$DOT_ROOT/$1 i fail=0 ok=0 tgt exp path dest l
  local backup=${DOT__BACKUP_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/dot/backup/$(date +%Y%m%d-%H%M%S)}
  if ! dot::_links_parse "$file"; then
    dot::_err "$1: invalid manifest, nothing changed"
    return 1
  fi
  i=0
  while [ "$i" -lt "${#DOT__L_PATH[@]}" ]; do
    tgt=${DOT__L_TGT[i]} exp=${DOT__L_EXP[i]} path=${DOT__L_PATH[i]}
    dot::_links_state "$i"
    case $DOT__S in
      NO_SOURCE)
        dot::_mark fail "$tgt: source not found: ${DOT__L_SRC[i]}"
        fail=1
        ;;
      IN_ROOT)
        dot::_mark fail "$tgt: parent directory resolves inside $DOT_ROOT"
        fail=1
        ;;
      OK) ok=$((ok + 1)) ;;
      WRONG)
        dot::_links_say "~ $tgt -> $exp (was $(readlink "$path"))"
        if ! dot::_links_op rm "$path" ||
          ! dot::_links_op ln -s "$exp" "$path"; then fail=1; fi
        ;;
      MISSING)
        dot::_links_say "+ $tgt -> $exp"
        if ! dot::_links_op mkdir -p "$(dirname "$path")" ||
          ! dot::_links_op ln -s "$exp" "$path"; then fail=1; fi
        ;;
      CONFLICT)
        dest=$backup/${path#"$HOME"/}
        dot::_links_say "! $tgt -> $exp (existing moved to $(dot::_links_tilde "$dest"))"
        if ! dot::_links_op mkdir -p "$(dirname "$dest")" ||
          ! dot::_links_op mv "$path" "$dest" ||
          ! dot::_links_op ln -s "$exp" "$path"; then fail=1; fi
        ;;
    esac
    i=$((i + 1))
  done
  dot::_links_orphans
  for l in ${DOT__ORPHANS[@]+"${DOT__ORPHANS[@]}"}; do
    if [ "${DOT_PRUNE:-0}" = 1 ]; then
      dot::_links_say "- $(dot::_links_tilde "$l") (orphan removed)"
      if ! dot::_links_op rm "$l"; then fail=1; fi
    else
      dot::warn "orphan link: $(dot::_links_tilde "$l") -> $(readlink "$l") (--prune removes it)"
    fi
  done
  dot::_links_say "$ok/${#DOT__L_PATH[@]} links already in place"
  return "$fail"
}

dot::links_check() {
  local file=$DOT_ROOT/$1 i bad=0 tgt path l
  if ! dot::_links_parse "$file"; then
    dot::_mark fail "$1: invalid manifest"
    return 0
  fi
  i=0
  while [ "$i" -lt "${#DOT__L_PATH[@]}" ]; do
    tgt=${DOT__L_TGT[i]} path=${DOT__L_PATH[i]}
    dot::_links_state "$i"
    case $DOT__S in
      OK)
        if [ ! -e "$path" ]; then
          dot::_mark fail "$tgt: dangling link"
          bad=$((bad + 1))
        fi
        ;;
      NO_SOURCE) dot::_mark fail "$tgt: source not found: ${DOT__L_SRC[i]}" ;;
      IN_ROOT) dot::_mark fail "$tgt: parent directory resolves inside $DOT_ROOT" ;;
      WRONG) dot::_mark fail "$tgt: points to $(readlink "$path")" ;;
      MISSING) dot::_mark fail "$tgt: missing" ;;
      CONFLICT) dot::_mark fail "$tgt: not a symlink" ;;
    esac
    if [ "$DOT__S" != OK ]; then bad=$((bad + 1)); fi
    i=$((i + 1))
  done
  dot::_links_orphans
  for l in ${DOT__ORPHANS[@]+"${DOT__ORPHANS[@]}"}; do
    dot::warn "orphan link: $(dot::_links_tilde "$l") -> $(readlink "$l")"
  done
  if [ "$bad" -eq 0 ]; then
    dot::_mark ok "$1: ${#DOT__L_PATH[@]} links"
  fi
  return 0
}
