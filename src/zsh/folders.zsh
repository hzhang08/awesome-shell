# Check explicit write targets only. Do not scan the cwd or replay shell text.
zmodload -F zsh/stat b:zstat || return
typeset -ga _aw_targets _aw_before _aw_directories

_aw_stamp() {
  local -A details
  if zstat -H details -F '%s.%N' -- "$1" 2>/dev/null; then
    REPLY="$details[device]:$details[inode]:$details[mtime]:$details[ctime]:$details[size]"
  else
    REPLY=missing
  fi
}
_aw_watch() {
  local target=${1:a} REPLY
  [[ -n $1 && $target != /dev/* && $target != *$'\n'* ]] || return 0
  _aw_stamp "$target"
  _aw_targets+=("$target")
  _aw_before+=("$REPLY")
  if [[ $2 == mkdir || ( -d $target && $2 == edit ) ]]; then
    _aw_directories+=("$target")
  else
    _aw_directories+=("${target:h}")
  fi
}
_aw_group() {
  local cmd=$1; shift
  local src dest target
  case $cmd in
    touch|tee|rm|unlink|rmdir|mkdir|chmod|chown|chgrp|chflags|nano|vi|vim|nvim|emacs|truncate)
      for target in "$@"; do _aw_watch "$target" "$cmd"; done;;
    cp|mv|ln|install)
      (( $# >= 2 )) || return 0
      dest=$argv[-1]
      for src in "${argv[1,-2]}"; do
        [[ $cmd == mv ]] && _aw_watch "$src" mv
        if [[ -d $dest ]]; then _aw_watch "$dest/${src:t}" edit
        else _aw_watch "$dest" edit; fi
      done;;
    sed)
      [[ $_aw_inplace == yes && $# -gt 1 ]] && _aw_watch "$argv[-1]" edit;;
  esac
  return 0
}
_aw_begin_dirs() {
  emulate -L zsh
  _aw_targets=() _aw_before=() _aw_directories=()
  local -a tokens operands
  local cmd token val var redirect='' _aw_inplace=no
  local varpat='^\$([a-zA-Z_][a-zA-Z_0-9]*)(/.*)?$'
  local refpat='^\$([1-9][0-9]*)$'
  local redirpat='^[0-9]*>>?[!|]?$'
  tokens=("${(@z)1}" ';')
  for token in "${tokens[@]}"; do
    case $token in
      ';'|'&&'|'||'|'|'|'|&'|'&'|$'\n')
        _aw_group "$cmd" "${operands[@]}"
        cmd='' operands=() redirect='' _aw_inplace=no
        continue;;
      '<'|'<<<'|'>&'|'>>&') redirect=skip; continue;;
    esac
    if [[ $token =~ $redirpat ]]; then redirect=write; continue; fi
    if [[ -z $cmd && -z $redirect ]]; then
      case $token in command|builtin|noglob|sudo|*=*) continue;; esac
      cmd=${token:t}
      continue
    fi
    if [[ -z $redirect && $token == -* ]]; then
      [[ $token == -i* ]] && _aw_inplace=yes
      continue
    fi
    val=${(Q)token}
    if [[ $token != \'* ]]; then
      if [[ $val =~ $refpat ]]; then
        val=${_awesome_rows[$match[1]]}
      elif [[ $val =~ $varpat ]]; then
        var=$match[1]
        if [[ ${(tP)var} == scalar* && ${(P)var} == /* ]]; then
          val="${(P)var}$match[2]"
        else val=''; fi
      elif [[ $token == '~/'* ]]; then val="$HOME/${val#\~/}"
      elif [[ $val == *'$'* || $val == *'`'* ]]; then val=''; fi
    fi
    if [[ $redirect == write ]]; then _aw_watch "$val" edit
    elif [[ -z $redirect ]]; then operands+=("$val"); fi
    redirect=''
  done
  return 0
}
_aw_finish_dirs() {
  emulate -L zsh
  local -a changed
  local i REPLY
  for ((i=1;i<=$#_aw_targets;i++)); do
    _aw_stamp "$_aw_targets[i]"
    if [[ $REPLY != $_aw_before[i] && -d $_aw_directories[i] ]]; then
      changed+=("$_aw_directories[i]")
    fi
  done
  _aw_targets=() _aw_before=() _aw_directories=()
  if (( $#changed )); then
    print -rl -- "${changed[@]}" | /usr/bin/python3 -ISB "$AWESOME_BIN/../folders.py" --record
  fi
  return 0
}
preexec_functions=(_aw_begin_dirs ${preexec_functions[@]})
precmd_functions+=(_aw_finish_dirs)

# A function in this application's interactive zsh only. Do not install a
# global binary, change yt-dlp configuration or observe other processes.
if [[ -o interactive && -n $AWESOME_NONCE && -d $AWESOME_DIR ]] &&
   (( ! ${+functions[yt-dlp]} && ! ${+aliases[yt-dlp]} )); then
  function yt-dlp {
    local report rc
    local -A started
    report=$(/usr/bin/mktemp "$AWESOME_DIR/download.XXXXXXXX") || {
      command yt-dlp "$@"
      return $?
    }
    zstat -H started -F '%s%N' -- "$report"
    {
      command yt-dlp --print-to-file 'after_move:%(filepath)j' "$report" "$@"
      rc=$?
      if [[ -s $report ]]; then
        /usr/bin/python3 -ISB "$AWESOME_BIN/../folders.py" --download "$started[ctime]" < "$report"
      fi
    } always {
      /bin/rm -f -- "$report"
    }
    return $rc
  }
fi
