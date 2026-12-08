#!/bin/bash
# "Install Xe.app" (built by tools/release.xe from this file): copies the Xe package inside the app bundle into
# ~/.local (or a folder the user picks), removes the download quarantine, adds <prefix>/bin to PATH and offers to
# install Rosetta 2 on Apple Silicon. The windows are standard macOS dialogs (AppleScript), so no Terminal opens.
set -u
version="@VERSION@"
title="Xe $version Setup"
here="$(cd -- "$(dirname -- "$0")/../Resources/xe" && pwd)"
record="$HOME/Library/Application Support/Xe"

# ask MESSAGE BUTTON...  -> prints the button that was clicked ("" when the dialog was closed)
ask() {
    osascript - "$title" "$@" <<'APPLESCRIPT'
on run argv
    set theTitle to item 1 of argv
    set theMessage to item 2 of argv
    set theButtons to items 3 thru -1 of argv
    try
        set answer to display dialog theMessage buttons theButtons default button (item -1 of theButtons) cancel button (item 1 of theButtons) with title theTitle with icon note
        return button returned of answer
    on error
        return ""
    end try
end run
APPLESCRIPT
}

# tell note|stop MESSAGE
tell() {
    osascript - "$title" "$1" "$2" <<'APPLESCRIPT' >/dev/null
on run argv
    set theTitle to item 1 of argv
    if item 2 of argv is "stop" then
        display dialog (item 3 of argv) buttons {"OK"} default button "OK" with title theTitle with icon stop
    else
        display dialog (item 3 of argv) buttons {"OK"} default button "OK" with title theTitle with icon note
    end if
end run
APPLESCRIPT
}

choose() {
    osascript <<'APPLESCRIPT'
try
    return POSIX path of (choose folder with prompt "Choose where to install Xe (it goes into the bin, lib and share folders there):" default location (path to home folder))
on error
    return ""
end try
APPLESCRIPT
}

fail() {
    tell stop "Xe could not be installed.

$1"
    exit 1
}

prefix="$HOME/.local"
while true; do
    message="Xe $version will be installed for your account in:

    $prefix

(bin/xe, lib/xelang and share/xe; $prefix/bin is added to your PATH.) No administrator password is needed."
    answer="$(ask "$message" "Cancel" "Change Location…" "Install")"
    case "$answer" in
        Install) break ;;
        "Change Location…")
            picked="$(choose)"
            if [ -n "$picked" ]; then prefix="${picked%/}"; fi ;;
        *) exit 0 ;;
    esac
done

errors="$(
    {
        mkdir -p "$prefix/bin" "$prefix/lib" "$prefix/share" &&
        rm -rf "$prefix/lib/xelang" "$prefix/share/xe" &&
        cp -R "$here/lib/xelang" "$prefix/lib/xelang" &&
        cp -R "$here/share/xe" "$prefix/share/xe" &&
        cp "$here/bin/xe" "$prefix/bin/xe" &&
        chmod 0755 "$prefix/bin/xe"
    } 2>&1
)" || fail "$errors"
xattr -dr com.apple.quarantine "$prefix/bin/xe" "$prefix/lib/xelang" "$prefix/share/xe" 2>/dev/null || true
mkdir -p "$record" && printf '%s\n' "$prefix" > "$record/prefix"

# PATH for new Terminal windows (zsh is the default shell; bash users get it in ~/.bash_profile too)
line="export PATH=\"$prefix/bin:\$PATH\""
for profile in "$HOME/.zprofile" "$HOME/.bash_profile"; do
    if [ "$profile" = "$HOME/.zprofile" ] || [ -f "$profile" ]; then
        grep -qsxF "$line" "$profile" || printf '%s\n' "$line" >> "$profile"
    fi
done

# Apple Silicon runs the x86-64 xe through Rosetta 2
if [ "$(uname -m)" = arm64 ] && ! /usr/bin/pgrep -q oahd; then
    answer="$(ask "Xe is an Intel (x86-64) program. Apple Silicon Macs run it through Rosetta 2, which is not installed yet.

Install Rosetta 2 now? macOS asks for your password." "Not Now" "Install Rosetta")"
    if [ "$answer" = "Install Rosetta" ]; then
        osascript -e 'do shell script "/usr/sbin/softwareupdate --install-rosetta --agree-to-license" with administrator privileges' >/dev/null 2>&1 ||
            tell stop "Rosetta 2 could not be installed. Run this in Terminal later:

    softwareupdate --install-rosetta"
    fi
fi

tell note "Xe $version is installed in $prefix.

Open a new Terminal window and run:
    xe --version

Building programs needs llvm-mc and ld64.lld:
    brew install llvm lld

To remove Xe, open \"Uninstall Xe\" from the disk image."
