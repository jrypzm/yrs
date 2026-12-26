#include "colour.h"
#include <array>
#include <cmath>

static double gam(double v) { v = std::clamp(v, 0.0, 1.0); return v <= 0.0031308 ? 12.92 * v : 1.055 * std::pow(v, 1 / 2.4) - 0.055; }

/** The most colour up to chroma that a screen can show at this brightness (OKLab). */
static QColor onBlack(double hue, double c) {
    constexpr double L = 0.77;
    for (;; c -= 0.004) {
        const double a = c * std::cos(hue), b = c * std::sin(hue);
        const double l = std::pow(L + 0.3963377774 * a + 0.2158037573 * b, 3), m = std::pow(L - 0.1055613458 * a - 0.0638541728 * b, 3), s = std::pow(L - 0.0894841775 * a - 1.2914855480 * b, 3);
        const double r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s, g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s, u = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s;
        auto in = [](double v) { return v >= 0 && v <= 1; };
        if (c < 0.01 || (in(r) && in(g) && in(u))) return QColor::fromRgbF(float(gam(r)), float(gam(g)), float(gam(u)));
    }
}

QColor pickColour(const QImage &cover) {
    const QColor silver("#DCDCE0");
    if (cover.isNull()) return silver;
    const QImage im = cover.scaled(64, 64, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32);
    static const auto linear = [] { std::array<double, 256> t{}; for (int i = 0; i < 256; ++i) { const double v = i / 255.0; t[i] = v <= 0.04045 ? v / 12.92 : std::pow((v + 0.055) / 1.055, 2.4); } return t; }();
    constexpr int bins = 36;
    double w[bins]{}, sa[bins]{}, sb[bins]{}, sc[bins]{};
    for (int y = 0; y < 64; ++y) {
        const auto *line = reinterpret_cast<const QRgb *>(im.constScanLine(y));
        for (int x = 0; x < 64; ++x) {
            const double r = linear[qRed(line[x])], g = linear[qGreen(line[x])], b = linear[qBlue(line[x])];
            const double l = std::cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b), m = std::cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b), s = std::cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
            const double L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s, B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
            const double c = std::hypot(A, B);
            if (L < 0.2 || c < 0.013) continue;
            const int i = std::clamp(int(std::fmod(std::atan2(B, A) * 180 / M_PI + 360, 360) / (360.0 / bins)), 0, bins - 1);
            const double k = (c - 0.008) * (c - 0.008);
            w[i] += k; sa[i] += A / c * k; sb[i] += B / c * k; sc[i] += c * k;
        }
    }
    auto near = [](const double *v, int i) { return v[(i + bins - 1) % bins] + v[i] + v[(i + 1) % bins]; };
    int best = 0;
    for (int i = 1; i < bins; ++i) if (near(w, i) > near(w, best)) best = i;
    const double total = near(w, best);
    if (total < 64 * 64 * 0.00001) return silver;
    return onBlack(std::atan2(near(sb, best), near(sa, best)), std::clamp(near(sc, best) / total * 1.5, 0.075, 0.17));
}
