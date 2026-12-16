#pragma once
#include <string>

// core/FileKind -- what a file is, by its first bytes first and its name second
// (a .pdf that is really a PNG opens as a picture). GTK-free.
namespace lookit::core {

// Comics come in four boxes (s015.2): CBZ (ZIP, read by core/Zip), and
// CBR (RAR), CB7 (7-Zip) and CBT (tar), read with libarchive. The name says
// "comic"; the bytes say which box -- a .cbr that is really a ZIP (common)
// opens as Cbz, and a .cbz that is really a RAR opens as Cbr.
enum class Kind { Unknown, Pdf, Image, DjVu, Epub, Cbz, Cbr, Cb7, Cbt };

bool is_comic(Kind k);                            // Cbz, Cbr, Cb7 or Cbt
Kind comic_box(const std::string& head);          // the archive in the first 512 bytes, or Unknown

Kind kind_from_magic(const std::string& head);   // the first 64 bytes or so (512 for tar)
Kind kind_from_name(const std::string& path);    // by extension, case-blind
Kind detect(const std::string& path);            // reads the head, then the name
const char* kind_label(Kind k);                  // "PDF", "Picture", ...

}  // namespace lookit::core
