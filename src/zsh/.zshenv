typeset -g _awesome_boot=$ZDOTDIR
if (( ${+AWESOME_ORIGINAL_ZDOTDIR} )); then
  export ZDOTDIR=$AWESOME_ORIGINAL_ZDOTDIR
  unset AWESOME_ORIGINAL_ZDOTDIR
else
  unset ZDOTDIR
fi
[[ ! -r ${ZDOTDIR-$HOME}/.zshenv ]] || source "${ZDOTDIR-$HOME}/.zshenv"
typeset -g _awesome_user_dir=${ZDOTDIR-$HOME}
typeset -g _awesome_has_dir=${+ZDOTDIR}
export ZDOTDIR=$_awesome_boot
