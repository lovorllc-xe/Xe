#!/bin/bash
# "Uninstall Xe.app" (built by tools/release.xe from this file): removes what "Install Xe.app" installed and the
# PATH line it added. The windows are standard macOS dialogs (AppleScript).
set -u
title="Uninstall Xe"
record="$HOME/Library/Application Support/Xe"
prefix="$HOME/.local"
if [ -f "$record/prefix" ]; then prefix="$(cat "$record/prefix")"; fi

say() {
    osascript - "$title" "$@" <<'APPLESCRIPT'
on run argv
    set theButtons to items 3 thru -1 of argv
    try
        set answer to display dialog (item 2 of argv) buttons theButtons default button (item -1 of theButtons) with title (item 1 of argv) with icon note
        return button returned of answer
    on error
        return ""
    end try
end run
APPLESCRIPT
}

if [ ! -e "$prefix/bin/xe" ] && [ ! -d "$prefix/lib/xelang" ]; then
    say "Xe is not installed in $prefix." "OK" >/dev/null
    exit 0
fi
[ "$(say "Remove Xe from $prefix?

This deletes bin/xe, lib/xelang and share/xe there and the PATH line Xe added." "Cancel" "Remove")" = Remove ] || exit 0

rm -rf "$prefix/bin/xe" "$prefix/lib/xelang" "$prefix/share/xe"
line="export PATH=\"$prefix/bin:\$PATH\""
for profile in "$HOME/.zprofile" "$HOME/.bash_profile"; do
    if grep -qsxF "$line" "$profile"; then
        # grep -v exits with 1 when nothing is left, so its status is ignored
        { grep -vxF "$line" "$profile" || true; } > "$profile.xe-tmp" && mv "$profile.xe-tmp" "$profile"
    fi
done
rm -rf "$record"
say "Xe has been removed." "OK" >/dev/null
