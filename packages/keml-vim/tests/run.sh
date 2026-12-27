#!/usr/bin/env bash
# Runs tests/test.vim in Vim and Neovim. From the plugin root.
set -euo pipefail
root=$PWD
status=0
for editor in vim nvim; do
  work=$(mktemp -d)
  cp tests/*.keml "$work"
  sed 's/$/\r/' tests/reply.keml > "$work/crlf.keml"
  case $editor in
    vim) args=(-Nu NONE -i NONE -es) ;;
    nvim) args=(--clean --headless) ;;
  esac
  if (cd "$work" && timeout 60 "$editor" "${args[@]}" \
      --cmd "set rtp^=$root" -c 'filetype plugin indent on' -c 'syntax on' \
      -c "source $root/tests/test.vim" < /dev/null > log 2>&1); then
    echo "$editor: ok"
  else
    echo "$editor: FAILED"
    cat "$work/log" "$work/errors" 2> /dev/null || true
    status=1
  fi
  rm -r "$work"
done
exit $status
