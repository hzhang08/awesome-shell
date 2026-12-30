if (( _awesome_has_dir )); then
  export ZDOTDIR=$_awesome_user_dir
else
  unset ZDOTDIR
fi
[[ ! -r ${ZDOTDIR-$HOME}/.zprofile ]] || source "${ZDOTDIR-$HOME}/.zprofile"
_awesome_user_dir=${ZDOTDIR-$HOME}
_awesome_has_dir=${+ZDOTDIR}
export ZDOTDIR=$_awesome_boot
