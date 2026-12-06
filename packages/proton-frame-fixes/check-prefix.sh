set -euo pipefail

tool=$1
export USER=steamuser
export STEAM_COMPAT_DATA_PATH="$NIX_BUILD_TOP/test-compat"
export STEAM_COMPAT_CLIENT_INSTALL_PATH="$NIX_BUILD_TOP/test-steam"
export WINESERVER="$tool/files/bin-arm64/wineserver"
mkdir -p "$STEAM_COMPAT_DATA_PATH" "$STEAM_COMPAT_CLIENT_INSTALL_PATH"
previous="$NIX_BUILD_TOP/previous-tool"
ln -s "$tool" "$previous"

# Exercise Proton's actual fresh-prefix setup, then switch the tool path as
# Steam/UMU would when upgrading and check that user data survives.
"$previous/proton" getcompatpath /tmp
prefix="$STEAM_COMPAT_DATA_PATH/pfx"
test -s "$prefix/drive_c/windows/syswow64/d3d8.dll"
echo saved > "$prefix/drive_c/saved.txt"
rm "$prefix/drive_c/windows/syswow64/d3d8.dll"
"$tool/proton" getcompatpath /tmp
test -s "$prefix/drive_c/windows/syswow64/d3d8.dll"
grep -qx saved "$prefix/drive_c/saved.txt"

# A distinctive exit status proves the actual 32-bit Windows process ran.
status=0
"$tool/proton" runinprefix 'C:\windows\syswow64\cmd.exe' /d /c 'exit /b 42' || status=$?
if [ "$status" != 42 ]; then
  echo "WoW64 cmd.exe returned $status, expected 42" >&2
  exit 1
fi
