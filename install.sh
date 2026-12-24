#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# install.sh -- install Lookit for this user: the app, its desktop entry and
# D-Bus service, and the quick-settings tile. No root; all under ~/.local.
# (Fowler's shape.)
#
#   ~/.local/lib/lookit/lookit   the binary (+ lookit-peek, Files' spacebar preview)
#   ~/.local/bin/lookit         a link to it, for the command line
#   ~/.local/share/...         desktop entry, D-Bus service, icons (install-desktop.sh)
#   ~/.local/share/gnome-shell/extensions/lookit-tile@...   the tile (install-extension.sh)
#   ~/.config/mimeapps.list    only with --default: Lookit opens PDFs, pictures,
#                              DjVu, comics and books (install-defaults.sh);
#                              what you had is recorded and put back on uninstall
#
# Builds first (./build.sh is incremental). Re-run after pulling changes.
# Safe while Lookit runs: the binary is replaced, not overwritten; quit and
# reopen Lookit to use the new one. A new tile needs a log out / in.
#
# ./install.sh --release  build an optimised copy in build-release/, install that
# ./install.sh --uninstall  takes all of it out and gives your previous default
# apps back. Recents stay (~/.local/share/lookit).
# ─────────────────────────────────────────────────────────────────────────────
set -e
cd "$(dirname "${BASH_SOURCE[0]}")"

# --release (see above) may go anywhere on the line: note it, drop it from the
# options the rest of this script reads.
RELEASE=0
BUILD_TREE=build
rel_args=()
for a in "$@"; do
    if [ "$a" = --release ]; then RELEASE=1; BUILD_TREE=build-release; else rel_args+=("$a"); fi
done
set -- ${rel_args[@]+"${rel_args[@]}"}

# A build-release/ made in another folder (the project moved) makes CMake refuse.
# It is only a build folder: start it fresh.
if [ "$RELEASE" = 1 ] && [ -f build-release/CMakeCache.txt ]; then
    was="$(sed -n 's/^CMAKE_HOME_DIRECTORY:INTERNAL=//p' build-release/CMakeCache.txt)"
    if [ "$(realpath -m "$was")" != "$(realpath .)" ]; then
        echo "build-release/ was made for $was -- starting it fresh"
        rm -rf build-release
    fi
fi

LIB="$HOME/.local/lib/lookit"
BIN="$HOME/.local/bin"

usage() {
    cat <<'HELP'
Usage: ./install.sh [--release] [--default | --uninstall | --help]

  ./install.sh              build, then install Lookit for this user (~/.local)
  ./install.sh --release    the same with an optimised build (build-release/)
  ./install.sh --default    the same, then make Lookit the default app for
                            PDF, DjVu, comics (CBZ/CBR/CB7/CBT), EPUB and
                            pictures (what you had is written down;
                            ./install-defaults.sh --help)
  ./install.sh --uninstall  take it all out again (app, desktop entry, quick
                            look, tile) and put your previous defaults back;
                            your recents and signature stay in
                            ~/.local/share/lookit, your colour in ~/.config/lookit
  ./install.sh --help       this text
HELP
}

# What to do with it, printed at the end of every install.
how_to_use() {
    cat <<HELP
----------------------------------------------------------------------
Lookit is installed. How to use it:

  lookit                    open the window (or find Lookit in the app grid)
  lookit FILE.pdf           open a PDF or a picture
  Space in Files            quick look (Lookit's preview instead of Sushi)
  Ctrl+? in the window      every keyboard shortcut
  Pages menu (pencil icon)  rotate, delete, insert, combine, extract,
                            Password..., Add Signature, Markup, Export
  A PDF form                click a field to fill it (Tab: next field);
                            Ctrl+S saves the values into the PDF
  A locked PDF              Lookit asks for its password; Pages menu ->
                            Password... adds, changes or removes one
  DjVu, comics, EPUB        open like PDFs (read-only): pages, thumbnails,
                            Book view (Ctrl+B), find (Ctrl+F) where there's text
  Ctrl+Shift+A              markup: highlight, note, box, ellipse, line,
                            arrow, text
  A picture                 Left / Right walk its folder; the picture bar
                            rotates, flips, crops, resizes, adjusts light;
                            Ctrl+S saves, Ctrl+Shift+S saves as PNG / JPEG /
                            TIFF / BMP / PDF
  Menu -> Colour...         the window's base colour: teal, six presets, or
                            Custom...; remembered in ~/.config/lookit
  lookit --help             command-line options

Default app:  $(pwd)/install-defaults.sh            (Lookit opens PDFs, pictures, books)
              $(pwd)/install-defaults.sh --restore  (your previous apps back)
              $(pwd)/install-defaults.sh --status   (who opens what)

Uninstall:  $(pwd)/install.sh --uninstall
----------------------------------------------------------------------
HELP
}

case "${1:-}" in
    -h|--help) usage; exit 0 ;;
    ""|--uninstall|--default) ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
esac

if [ "${1:-}" = "--uninstall" ]; then
    # Defaults first, while Lookit's entry still exists: your old apps come back.
    ./install-defaults.sh --restore
    ./install-extension.sh --uninstall
    ./install-desktop.sh --uninstall
    rm -f "$BIN/lookit"
    rm -rf "$LIB"
    echo ""
    echo "Lookit uninstalled. Kept: ~/.local/share/lookit (recents, your signature)"
    echo "                      and ~/.config/lookit (your colour)."
    echo "To remove those too:  rm -rf ~/.local/share/lookit ~/.config/lookit"
    echo "To install again:     $(pwd)/install.sh"
    exit 0
fi

if [ "$RELEASE" = 1 ]; then
    [ "${SKIP_DEPS:-0}" = 1 ] || ./build.sh --deps
    cmake -S . -B build-release -DCMAKE_BUILD_TYPE=Release
    cmake --build build-release --target lookit lookit-peek -j"$(nproc)"
else
    ./build.sh
fi
for f in $BUILD_TREE/lookit $BUILD_TREE/lookit-peek; do
    [ -f "$f" ] || { echo "Missing $f after the build." >&2; exit 1; }
done

mkdir -p "$LIB" "$BIN"
# Copy beside, then rename: a running Lookit keeps its old file, nothing is
# half-written ("Text file busy" never happens).
install -m 755 $BUILD_TREE/lookit "$LIB/.lookit.new" && mv -f "$LIB/.lookit.new" "$LIB/lookit"
install -m 755 $BUILD_TREE/lookit-peek "$LIB/.lookit-peek.new" && mv -f "$LIB/.lookit-peek.new" "$LIB/lookit-peek"
ln -sfn "$LIB/lookit" "$BIN/lookit"
echo "Installed: $LIB/lookit, linked from $BIN/lookit"
case ":$PATH:" in *":$BIN:"*) ;; *) echo "Note: $BIN is not on your PATH -- the tile and app grid don't need it." ;; esac
echo ""

APP_EXEC="$LIB/lookit" LOOKIT_QUIET_HELP=1 ./install-desktop.sh
echo ""
LOOKIT_QUIET_HELP=1 ./install-extension.sh
echo ""
if [ "${1:-}" = "--default" ]; then
    ./install-defaults.sh
    echo ""
fi
how_to_use
