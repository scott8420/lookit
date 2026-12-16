cmake_minimum_required(VERSION 3.20)
project(lookit VERSION 0.1.0 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Debug CACHE STRING "Build type" FORCE)
endif()

# GCC on ARM / some ABIs prints a -Wpsabi note for every std::pair passed by
# value ("parameter passing ... changed in GCC 10.1"). It only matters when
# mixing objects built by GCC < 10.1, which Lookit never does: silence it.
if(CMAKE_CXX_COMPILER_ID STREQUAL "GNU")
    add_compile_options($<$<COMPILE_LANGUAGE:CXX>:-Wno-psabi>)
endif()

find_package(PkgConfig REQUIRED)
find_package(Threads REQUIRED)   # s014.2: the thumbnail thread
# s013: (a macro, not a function, so the <PREFIX>_* variables reach this scope.)
# Each library is looked up WITHOUT REQUIRED, then a missing one stops
# the build with the exact install command (Fedora first, Ubuntu after) instead
# of pkg-config's bare "Package 'x' not found".
macro(lookit_need prefix module fedora ubuntu what)
    pkg_check_modules(${prefix} ${module})
    if(NOT ${prefix}_FOUND)
        message(FATAL_ERROR
            "\nLookit needs ${what} (pkg-config module '${module}') and it is not installed.\n"
            "  Fedora:  sudo dnf install ${fedora}\n"
            "  Ubuntu:  sudo apt install ${ubuntu}\n"
            "Then run ./build.sh (or ./install.sh) again.\n")
    endif()
endmacro()
lookit_need(GTKMM   gtkmm-4.0   gtkmm4.0-devel      libgtkmm-4.0-dev     "gtkmm 4 (the GUI toolkit)")
lookit_need(POPPLER poppler-glib poppler-glib-devel libpoppler-glib-dev  "poppler-glib (PDFs)")
lookit_need(QPDF    libqpdf     qpdf-devel          libqpdf-dev          "qpdf (saving edited PDFs)")
lookit_need(DJVU    ddjvuapi    djvulibre-devel     libdjvulibre-dev     "djvulibre (DjVu books)")
# s015.2: CBR / CB7 / CBT comics (RAR, 7-Zip, tar).
lookit_need(ARCHIVE libarchive  libarchive-devel    libarchive-dev       "libarchive (CBR, CB7 and CBT comics)")
find_package(spdlog QUIET)
if(NOT spdlog_FOUND)
    message(FATAL_ERROR "\nLookit needs spdlog (logging) and it is not installed.\n"
        "  Fedora:  sudo dnf install spdlog-devel\n"
        "  Ubuntu:  sudo apt install libspdlog-dev\n"
        "Then run ./build.sh (or ./install.sh) again.\n")
endif()

# ── lookit_core -- the GTK-free core (the model side of the one real seam) ──────
# No gtkmm on this library's link line, BY DESIGN: a stray UI include under
# core/ fails to compile, so the seam is enforced by the build graph and the
# core stays headless-testable. (docs/two-layer-seam.md.)
add_library(lookit_core STATIC
    src/core/Recents.cpp
    src/core/TextMap.cpp
    # The SHORTCUT-REGISTRY paradigm: one list, two consumers (App wires accels
    # from it, ShortcutsDialog renders from it) so a key and its advertised row
    # can't drift. GTK-free, so it lives in core and the selftest guards it
    # headless -- a pure test proves no two chords collide.
    src/core/Shortcuts.cpp
    # The UNDO paradigm (s046): core/Undo.hpp is the journal (header-only, a
    # template over the app's store); Stones is the demo model + its verbs +
    # the verb table the selftest gate walks. docs/undo.md.
    src/core/Stones.cpp
    # The QUICK-SETTINGS-TILE stone: the app side of what the tile sends --
    # cleaned and capped on arrival, the C++ twin of the tile's lib.js.
    # docs/quick-settings-tile.md.
    src/core/TileText.cpp
    # Lookit: where pages sit + the zoom ladder; what a file is.
    src/core/Layout.cpp
    src/core/FileKind.cpp
    src/core/Search.cpp
    src/core/Pages.cpp
    # s008: signatures (where a stamp sits, its moves, ink from a scan) and
    # the export arithmetic (pixel formats, file names).
    src/core/Sign.cpp
    # s009: marks -- signatures and markup on a page, and their geometry.
    src/core/Marks.cpp
    src/core/Picture.cpp
    # s011: form fields -- their shape, value encoding, and the fill verb.
    src/core/Forms.cpp
    # s012: ZIP reading (CBZ, EPUB) and books -- comic pages, EPUB package and
    # chapter text, DjVu word search.
    src/core/Zip.cpp
    src/core/Book.cpp
    # s014: the skin's base colour -- every literal turned in OKLCH, lightness kept.
    src/core/Tint.cpp
    # s015: thumbnail sizes (Small / Medium / Large), remembered next to the colour.
    src/core/ThumbSize.cpp
)
target_include_directories(lookit_core PUBLIC include)
# Vendored nlohmann/json (header-only, MIT), PRIVATE -- an implementation detail
# of the pump, no consumer inherits the include (CANON: surprise-free build).
target_include_directories(lookit_core PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/third_party)

# ── Headless selftest -- exercises the core with no display ────────────────────
add_executable(lookit_selftest src/selftest.cpp)
target_link_libraries(lookit_selftest PRIVATE lookit_core)

# ── App resources (gresource) -- the RESOURCE-PIPELINE paradigm ────────────────
# glib-compile-resources embeds resources/lookit.gresource.xml into a C source;
# App::on_activate registers it and points the icon theme at the bundle so
# set_icon_name("lookit-logo-symbolic") resolves out of the binary. The generated
# .c compiles as C (project enables C above) so lookit_resources_get_resource()
# has C linkage, matching the extern "C" prototype in App.cpp. Adding an icon:
# drop the .svg in resources/icons/scalable/apps/, list it in the .xml, rebuild.
# (docs/resources-and-dialog-lifetime.md)
find_program(GLIB_COMPILE_RESOURCES glib-compile-resources REQUIRED)
set(LOOKIT_GRESOURCE_XML "${CMAKE_CURRENT_SOURCE_DIR}/resources/lookit.gresource.xml")
set(LOOKIT_RESOURCES_C   "${CMAKE_CURRENT_BINARY_DIR}/lookit-resources.c")
file(GLOB LOOKIT_RESOURCE_FILES
     "${CMAKE_CURRENT_SOURCE_DIR}/resources/icons/scalable/apps/*.svg")
add_custom_command(
    OUTPUT  "${LOOKIT_RESOURCES_C}"
    COMMAND "${GLIB_COMPILE_RESOURCES}"
            --target "${LOOKIT_RESOURCES_C}"
            --generate-source
            --c-name lookit_resources
            lookit.gresource.xml
    WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/resources"
    DEPENDS "${LOOKIT_GRESOURCE_XML}" ${LOOKIT_RESOURCE_FILES}
    COMMENT "Compiling gresource bundle (lookit-resources.c)"
    VERBATIM)

# ── lookit -- the GTK app ───────────────────────────────────────────────────────
# The Shell is a SPLIT CLASS across TUs by category (see the index in
# include/Shell.hpp); all parts compile into the one lookit::Shell.
add_executable(lookit
    ${LOOKIT_RESOURCES_C}
    src/Shell_colour.cpp
    src/ColourDialog.cpp
    src/main.cpp
    src/App.cpp
    # Follows the desktop's light/dark preference (GTK4 will not do it for us
    # and we do not link libadwaita). Needs no new dependency: the D-Bus and
    # GSettings calls are GIO, which gtkmm-4.0 already brings in.
    src/Appearance.cpp
    src/Document.cpp
    src/Books.cpp
    src/DocView.cpp
    src/ThumbStrip.cpp
    src/Save.cpp
    src/MarkArt.cpp
    src/PictureArt.cpp
    src/Export.cpp
    src/SignatureDialog.cpp
    src/Shell.cpp
    src/Shell_zones.cpp
    src/Shell_bindings.cpp
    src/Shell_handlers.cpp
    src/Shell_helpers.cpp
    src/Shell_edit.cpp
    src/Shell_sign.cpp
    src/Shell_markup.cpp
    src/Shell_picture.cpp
    src/Shell_forms.cpp
    src/PasswordDialog.cpp
    src/AboutWindow.cpp
    src/ShortcutsDialog.cpp
    src/Registry.cpp
    src/Log.cpp
)
target_include_directories(lookit PRIVATE include ${GTKMM_INCLUDE_DIRS} ${POPPLER_INCLUDE_DIRS} ${DJVU_INCLUDE_DIRS} ${ARCHIVE_INCLUDE_DIRS} ${QPDF_INCLUDE_DIRS})
target_link_libraries(lookit     PRIVATE ${GTKMM_LIBRARIES} ${POPPLER_LIBRARIES} ${DJVU_LIBRARIES} ${ARCHIVE_LIBRARIES} ${QPDF_LIBRARIES} lookit_core spdlog::spdlog Threads::Threads)
target_link_directories(lookit   PRIVATE ${GTKMM_LIBRARY_DIRS} ${POPPLER_LIBRARY_DIRS} ${DJVU_LIBRARY_DIRS} ${ARCHIVE_LIBRARY_DIRS} ${QPDF_LIBRARY_DIRS})
target_compile_options(lookit    PRIVATE ${GTKMM_CFLAGS_OTHER})

# ── lookit-peek -- the spacebar quick look for Files (s005) ─────────────────────
# Its own small program: it owns org.gnome.NautilusPreviewer (Sushi's name) and
# answers Nautilus's org.gnome.NautilusPreviewer2 calls. Shares the page view,
# the documents and the skin with Lookit. See src/peek/main.cpp.
add_executable(lookit-peek
    src/peek/main.cpp
    src/Document.cpp
    src/Books.cpp
    src/MarkArt.cpp
    src/DocView.cpp
    src/Log.cpp
)
target_include_directories(lookit-peek PRIVATE include ${GTKMM_INCLUDE_DIRS} ${POPPLER_INCLUDE_DIRS} ${DJVU_INCLUDE_DIRS} ${ARCHIVE_INCLUDE_DIRS})
target_link_libraries(lookit-peek     PRIVATE ${GTKMM_LIBRARIES} ${POPPLER_LIBRARIES} ${DJVU_LIBRARIES} ${ARCHIVE_LIBRARIES} lookit_core spdlog::spdlog Threads::Threads)
target_link_directories(lookit-peek   PRIVATE ${GTKMM_LIBRARY_DIRS} ${POPPLER_LIBRARY_DIRS} ${DJVU_LIBRARY_DIRS} ${ARCHIVE_LIBRARY_DIRS})
target_compile_options(lookit-peek    PRIVATE ${GTKMM_CFLAGS_OTHER})

# ── lookit_savecheck -- does a saved signature land where it was seen? (s008) ──
# Headless (no display): signs plain, /Rotate'd and cropped pages at every turn,
# saves with qpdf, and compares poppler's render of the saved file with Lookit's
# own render from before the save. tools/save_check.cpp.
add_executable(lookit_savecheck
    tools/save_check.cpp
    src/Document.cpp
    src/Books.cpp
    src/MarkArt.cpp
    src/PictureArt.cpp
    src/Export.cpp
    src/Save.cpp
    src/Log.cpp
)
target_include_directories(lookit_savecheck PRIVATE include ${GTKMM_INCLUDE_DIRS} ${POPPLER_INCLUDE_DIRS} ${DJVU_INCLUDE_DIRS} ${ARCHIVE_INCLUDE_DIRS} ${QPDF_INCLUDE_DIRS})
target_link_libraries(lookit_savecheck     PRIVATE ${GTKMM_LIBRARIES} ${POPPLER_LIBRARIES} ${DJVU_LIBRARIES} ${ARCHIVE_LIBRARIES} ${QPDF_LIBRARIES} lookit_core spdlog::spdlog Threads::Threads)
target_link_directories(lookit_savecheck   PRIVATE ${GTKMM_LIBRARY_DIRS} ${POPPLER_LIBRARY_DIRS} ${DJVU_LIBRARY_DIRS} ${ARCHIVE_LIBRARY_DIRS} ${QPDF_LIBRARY_DIRS})
target_compile_options(lookit_savecheck    PRIVATE ${GTKMM_CFLAGS_OTHER})
