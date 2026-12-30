if (( _awesome_has_dir )); then
  export ZDOTDIR=$_awesome_user_dir
else
  unset ZDOTDIR
fi
# macOS /etc/zshrc derives HISTFILE before we restore ZDOTDIR.
if [[ $HISTFILE == "$_awesome_boot/.zsh_history" ]]; then
  HISTFILE=${ZDOTDIR:-$HOME}/.zsh_history
fi
if [[ -n $AWESOME_SELFTEST_DIR ]]; then
  HISTFILE="$AWESOME_SELFTEST_DIR/.zsh_history"
  unset AWESOME_SELFTEST_DIR
fi
typeset -g _awesome_calc=$_awesome_boot/calc.py
unset _awesome_user_dir _awesome_has_dir _awesome_boot
[[ ! -r ${ZDOTDIR-$HOME}/.zshrc ]] || source "${ZDOTDIR-$HOME}/.zshrc"

# Inspect the complete edited buffer before zsh parses any wildcards.
_awesome_accept_line() {
  local numeric='^[[:blank:]]*([0-9]|[.][0-9]|[(+-])[[:blank:]0-9.()+*/%_-]*$'
  if [[ $CONTEXT == start && -z $PREBUFFER && $BUFFER =~ $numeric &&
        $BUFFER == *[0-9]* && $BUFFER =~ '[+*/%()-]' ]]; then
    # Submit an empty line, keeping the original expression visible and recallable.
    local expression=$BUFFER
    if [[ ! -o histignorespace || $expression != ' '* ]]; then
      print -s -- "$expression"
    fi
    BUFFER=''
    typeset -g _awesome_pending="$expression"
    local PS1="$PS1${expression//\%/%%}"
    zle reset-prompt
    zle .accept-line
    return 0
  fi
  if [[ $CONTEXT == start && -z $PREBUFFER && $BUFFER != *$'\n'* && $BUFFER == *'$'[1-9]* ]]; then
    if ! _awesome_reference_args; then
      zle -M '没有对应的输出行，请检查编号'
      return 0
    fi
  fi
  zle _awesome_original_accept
}
zle -A accept-line _awesome_original_accept
zle -N accept-line _awesome_accept_line

_awesome_do_math() {
  if (( ${+_awesome_pending} )); then
    local expression=$_awesome_pending
    unset _awesome_pending
    _awesome_begin
    command python3 -IS "$_awesome_calc" "$expression" </dev/null
    _awesome_finish
  fi
  return 0
}
precmd_functions=(_awesome_do_math ${precmd_functions[@]})

# Login shells may rebuild PATH, so restore our app-local entries last.
path=("$AWESOME_BIN" "$AWESOME_SCRIPTS" "${(@)${(@)path:#$AWESOME_BIN}:#$AWESOME_SCRIPTS}")

# Set up temporary argument aliases ONLY while parsing a simple interactive
# command. Their expansion is fixed syntax; captured text never becomes source.
typeset -ga _awesome_rows _awesome_keys
_awesome_unalias_rows() {
  local key
  for key in "${_awesome_keys[@]}"; do unalias -- "$key"; done
  _awesome_keys=()
}
_awesome_begin() {
  _awesome_unalias_rows
  builtin printf '\033]780;%s:B\a' "$AWESOME_NONCE"
}
_awesome_finish() {
  builtin printf '\033]780;%s:E\a' "$AWESOME_NONCE"
  _awesome_unalias_rows
  _awesome_rows=()
}
_awesome_reference_args() {
  emulate -L zsh
  local -a words keys indexes
  local word key idx i fd result
  local pattern='^\$([1-9][0-9]{0,5})$'
  words=("${(@z)BUFFER}")
  (( $#words>=2 )) || return 0
  [[ $words[1] =~ '^[[:alnum:]_./+-]+$' ]] || return 0
  case $words[1] in
    function|for|if|while|until|case|repeat|select|do|then|eval|exec|builtin|command|source|.|sudo|env|noglob|time|coproc|trap|alias|typeset|export|local|declare|set) return 0;;
  esac
  for word in "${words[@]:1}"; do
    case $word in
      '()'|'{'|'}'|'('|')'|';'|'|'|'||'|'&&'|'&'|'|&'|'[['|']]') return 0;;
    esac
    key=$word
    if [[ $key == \"*\" ]]; then key=${key[2,-2]}; fi
    if [[ $key =~ $pattern ]]; then
      keys+=("$word")
      indexes+=("$match[1]")
    fi
  done
  (( $#keys )) || return 0
  [[ -p $AWESOME_DIR/lines ]] || return 1
  exec {fd}<>"$AWESOME_DIR/lines" || return 1
  builtin printf '\033]780;%s:R\a' "$AWESOME_NONCE"
  IFS= read -r -d '' -t 2 -u $fd result
  local rc=$?
  exec {fd}>&-
  (( rc==0 )) || return 1
  _awesome_rows=()
  if [[ -n $result ]]; then _awesome_rows=("${(@f)result}"); fi
  for idx in "${indexes[@]}"; do
    (( idx <= $#_awesome_rows )) || return 1
  done
  for (( i=1; i<=$#keys; i++ )); do
    key=$keys[i]
    idx=$indexes[i]
    if (( ! ${+galiases[$key]} && ! ${+aliases[$key]} )); then
      alias -g -- "$key="'"${_awesome_rows['"$idx"']}"'
      _awesome_keys+=("$key")
    fi
  done
}
zmodload zsh/parameter
preexec_functions+=( _awesome_begin )
precmd_functions=( _awesome_finish ${precmd_functions[@]} )
source "${_awesome_calc:h}/folders.zsh"
