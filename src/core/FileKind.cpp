#include "core/FileKind.hpp"

#include <algorithm>
#include <cctype>
#include <fstream>

namespace lookit::core {

namespace {
bool starts(const std::string& s, const std::string& p) { return s.compare(0, p.size(), p) == 0; }

std::string ext_of(const std::string& path) {
    const auto slash = path.find_last_of('/');
    const auto dot = path.find_last_of('.');
    if (dot == std::string::npos || (slash != std::string::npos && dot < slash)) return "";
    std::string e = path.substr(dot + 1);
    std::transform(e.begin(), e.end(), e.begin(), [](unsigned char c) { return char(std::tolower(c)); });
    return e;
}
}  // namespace

bool is_comic(Kind k) { return k == Kind::Cbz || k == Kind::Cbr || k == Kind::Cb7 || k == Kind::Cbt; }

Kind comic_box(const std::string& h) {
    if (starts(h, "PK\x03\x04")) return Kind::Cbz;
    if (starts(h, std::string("Rar!\x1a\x07", 6))) return Kind::Cbr;           // RAR 4 and RAR 5
    if (starts(h, std::string("7z\xbc\xaf\x27\x1c", 6))) return Kind::Cb7;
    if (h.size() >= 262 && h.compare(257, 5, "ustar") == 0) return Kind::Cbt;  // POSIX / GNU tar
    return Kind::Unknown;
}

Kind kind_from_magic(const std::string& h) {
    if (starts(h, "%PDF")) return Kind::Pdf;
    if (starts(h, "AT&TFORM")) return Kind::DjVu;
    if (starts(h, "\x89PNG") || starts(h, "\xFF\xD8\xFF") || starts(h, "GIF8") ||
        starts(h, "BM") || starts(h, std::string("II*\0", 4)) || starts(h, std::string("MM\0*", 4)))
        return Kind::Image;
    if (starts(h, "RIFF") && h.size() >= 12 && h.compare(8, 4, "WEBP") == 0) return Kind::Image;
    if (h.size() >= 12 && h.compare(4, 4, "ftyp") == 0) {   // HEIF / AVIF
        const std::string brand = h.substr(8, 4);
        if (brand == "heic" || brand == "heix" || brand == "mif1" || brand == "avif") return Kind::Image;
    }
    if (starts(h, "PK\x03\x04") && h.size() >= 58 &&
        h.compare(30, 28, "mimetypeapplication/epub+zip") == 0)
        return Kind::Epub;
    return Kind::Unknown;   // a plain zip is decided by its name (CBZ)
}

Kind kind_from_name(const std::string& path) {
    const std::string e = ext_of(path);
    if (e == "pdf") return Kind::Pdf;
    if (e == "djvu" || e == "djv") return Kind::DjVu;
    if (e == "epub") return Kind::Epub;
    if (e == "cbz") return Kind::Cbz;
    if (e == "cbr") return Kind::Cbr;
    if (e == "cb7") return Kind::Cb7;
    if (e == "cbt") return Kind::Cbt;
    for (const char* x : {"png", "jpg", "jpeg", "gif", "bmp", "tif", "tiff", "webp", "svg",
                          "heic", "heif", "avif", "ico", "tga", "jxl"})
        if (e == x) return Kind::Image;
    return Kind::Unknown;
}

Kind detect(const std::string& path) {
    std::ifstream f(path, std::ios::binary);
    std::string head(512, '\0');   // tar's "ustar" sits at 257
    if (f) {
        f.read(head.data(), std::streamsize(head.size()));
        head.resize(std::size_t(f.gcount()));
    } else {
        head.clear();
    }
    const Kind m = kind_from_magic(head);
    const Kind n = kind_from_name(path);
    if (is_comic(n)) {
        // A comic's name, so the box by its bytes first (a tar starts with a
        // file name, which could look like anything). An EPUB stays an EPUB.
        const Kind box = comic_box(head);
        if (box != Kind::Unknown) return m == Kind::Epub ? m : box;
        if (m != Kind::Unknown) return m;   // a .cbr that is really a PNG
        // An old (pre-POSIX) tar has no magic: a .cbt with none is tried as tar.
        return n == Kind::Cbt && head.size() >= 512 ? Kind::Cbt : Kind::Unknown;
    }
    if (m != Kind::Unknown) return m;
    return n;
}

const char* kind_label(Kind k) {
    switch (k) {
        case Kind::Pdf:   return "PDF";
        case Kind::Image: return "Picture";
        case Kind::DjVu:  return "DjVu";
        case Kind::Epub:  return "EPUB";
        case Kind::Cbz:   return "Comic (CBZ)";
        case Kind::Cbr:   return "Comic (CBR)";
        case Kind::Cb7:   return "Comic (CB7)";
        case Kind::Cbt:   return "Comic (CBT)";
        default:          return "Unknown";
    }
}

}  // namespace lookit::core
