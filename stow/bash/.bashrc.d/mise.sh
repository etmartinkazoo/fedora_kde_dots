# mise: per-project and global tool versions (node, ruby, rust, ...)
if [[ -x "$HOME/.local/bin/mise" ]]; then
  eval "$("$HOME/.local/bin/mise" activate bash)"
fi
