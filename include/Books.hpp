#pragma once
#include "Document.hpp"

#include <memory>
#include <string>

// Books -- the Document kinds of s012 (src/Books.cpp): DjVu (djvulibre),
// CBZ comics and EPUB books (ZIP via core/Zip), and since s015.2 CBR / CB7 /
// CBT comics (libarchive). Document::
// open calls these; nothing else needs to know they exist.
namespace lookit::books {

std::unique_ptr<Document> open_djvu(const std::string& path, std::string& error);
std::unique_ptr<Document> open_cbz(const std::string& path, std::string& error);
// s015.2: CBR (RAR), CB7 (7-Zip) and CBT (tar) comics, through libarchive.
std::unique_ptr<Document> open_comic_archive(const std::string& path, core::Kind kind, std::string& error);
std::unique_ptr<Document> open_epub(const std::string& path, std::string& error);

}  // namespace lookit::books
