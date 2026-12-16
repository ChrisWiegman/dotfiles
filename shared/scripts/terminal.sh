#!/bin/sh

set -e
trap 'echo "terminal.sh failed at line $LINENO" >&2' ERR

# Sets up the Terminal.app theme stored in the repo's `apps/` folder. This is
# opt-in: call it from a machine's setup.sh only on computers that use
# Terminal.app, e.g.
#   sh "$SHAREDPATH/scripts/terminal.sh" "$(dirname "$SHAREDPATH")" "$MACHINEPATH"
# $1 = path to the dotfiles root (parent of `shared`).
# $2 = path to the machine's folder, which decides the profile's font.
DOTFILES_ROOT="$1"
MACHINEPATH="$2"
APPS_DIR="$DOTFILES_ROOT/apps"

. "$DOTFILES_ROOT/shared/scripts/lib.sh"

echo "Setting up Terminal.app theme"

# Import the profile (if not already known to Terminal) and make it the default.
TERMINAL_PROFILE="Kana Dark"
TERMINAL_FILE="$APPS_DIR/Terminal/$TERMINAL_PROFILE.terminal"
if [ -f "$TERMINAL_FILE" ]; then
    if ! /usr/libexec/PlistBuddy -c "Print :'Window Settings':'$TERMINAL_PROFILE'" \
        "$HOME/Library/Preferences/com.apple.Terminal.plist" >/dev/null 2>&1; then
        echo "  importing Terminal profile '$TERMINAL_PROFILE'"
        open "$TERMINAL_FILE"
        # Give Terminal a moment to register the imported profile.
        sleep 1
    fi
    # Option as Meta, so tmux's Option bindings (M-j / M-k) reach tmux instead of
    # typing ∆ and ˚. The profile is only imported once, so also set it on a
    # profile that's already there. Writes go through `defaults` so the rest of
    # the profile (colors, fonts) is kept as is.
    if [ "$(/usr/libexec/PlistBuddy -c "Print :'Window Settings':'$TERMINAL_PROFILE':useOptionAsMetaKey" \
        "$HOME/Library/Preferences/com.apple.Terminal.plist" 2>/dev/null)" != "true" ]; then
        # The pipeline fails if Terminal hasn't registered a just-imported
        # profile yet. Without the `||`, set -e would end this script (and the
        # machine setup calling it) here.
        PROFILE_XML="$(defaults export com.apple.Terminal - |
            plutil -extract "Window Settings.$TERMINAL_PROFILE" xml1 -o - - 2>/dev/null |
            plutil -replace useOptionAsMetaKey -bool YES -o - - 2>/dev/null)" || PROFILE_XML=""
        if [ -n "$PROFILE_XML" ]; then
            defaults write com.apple.Terminal "Window Settings" -dict-add "$TERMINAL_PROFILE" "$PROFILE_XML"
            echo "  turned on Option as Meta key (restart Terminal to use it)"
        else
            warn "Couldn't turn on Option as Meta key for the '$TERMINAL_PROFILE' Terminal profile yet. Re-run setup to try again."
        fi
    fi

    # The profile in the repo uses SF Mono, which Terminal ships with. A machine
    # licensed for MonoLisa switches it to MonoLisa once macOS has loaded the
    # font; any other machine is set back to SF Mono, in case its profile was
    # imported while setup still installed MonoLisa everywhere.
    if uses_monolisa "$MACHINEPATH"; then
        TERMINAL_FONT="MonoLisaCode-Regular"
    else
        TERMINAL_FONT="SFMonoTerminal-Regular"
    fi
    if [ "$TERMINAL_FONT" = "MonoLisaCode-Regular" ] && ! monolisa_available; then
        warn "The Terminal theme is on SF Mono for now: macOS hasn't loaded the MonoLisa font yet. Log out and back in, then re-run setup."
    else
        CURRENT_FONT="$(osascript -e "tell application \"Terminal\" to get font name of settings set \"$TERMINAL_PROFILE\"" 2>/dev/null)" || CURRENT_FONT=""
        if [ "$CURRENT_FONT" != "$TERMINAL_FONT" ]; then
            if osascript -e "tell application \"Terminal\" to set font name of settings set \"$TERMINAL_PROFILE\" to \"$TERMINAL_FONT\"" >/dev/null 2>&1; then
                echo "  set the '$TERMINAL_PROFILE' Terminal profile's font to $TERMINAL_FONT"
            else
                warn "Couldn't set the '$TERMINAL_PROFILE' Terminal profile's font to $TERMINAL_FONT. Re-run setup to try again."
            fi
        fi
    fi

    defaults write com.apple.Terminal "Default Window Settings" -string "$TERMINAL_PROFILE"
    defaults write com.apple.Terminal "Startup Window Settings" -string "$TERMINAL_PROFILE"
fi
