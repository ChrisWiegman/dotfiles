# Shared helpers for setup scripts. Source this file; it defines no top-level
# behavior of its own.

# Report a non-fatal problem now and again in the end-of-setup summary, so one
# bad step (a renamed cask, an App Store sign-in) doesn't abort the whole run.
# shared/setup.sh exports DOTFILES_WARNINGS as the file collecting these.
warn() {
    echo "  ⚠️  $*" >&2
    if [ -n "$DOTFILES_WARNINGS" ]; then
        echo "$*" >>"$DOTFILES_WARNINGS"
    fi
}

# Succeed if the machine at path $1 is licensed for MonoLisa, which it marks
# with a MonoLisa file in its folder (machines/<m>/MonoLisa).
uses_monolisa() {
    [ -f "$1/MonoLisa" ]
}

# Succeed if apps can use the MonoLisa font right now. This asks macOS for the
# font families it has loaded, so a font file copied into ~/Library/Fonts that
# macOS hasn't registered yet doesn't count.
monolisa_available() {
    osascript -l JavaScript -e 'ObjC.import("AppKit");
        ObjC.deepUnwrap($.NSFontManager.sharedFontManager.availableFontFamilies).join("\n")' \
        2>/dev/null | grep -qx 'MonoLisaCode'
}

# Symlink a repo file into place, replacing whatever is there. Backs up a real
# (non-symlink) file once so nothing is lost the first time we take ownership.
# $3 = optional permissions for the linked file (chmod follows the symlink to
# the repo source); defaults to 0644 when omitted.
link_config() {
    src="$1"
    dest="$2"
    perms="${3:-0644}"

    [ -e "$src" ] || {
        echo "  skip (missing in repo): $src"
        return 0
    }

    mkdir -p "$(dirname "$dest")"

    if [ -e "$dest" ] && [ ! -L "$dest" ]; then
        mv "$dest" "$dest.pre-dotfiles"
        echo "  backed up existing $(basename "$dest") -> $(basename "$dest").pre-dotfiles"
    fi

    rm -f "$dest"
    ln -s "$src" "$dest"
    chmod "$perms" "$dest"
}
