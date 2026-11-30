# Starship prompt (loaded after mise.sh, so it can show tool versions)
if command -v starship >/dev/null 2>&1; then
  eval "$(starship init bash)"
fi
