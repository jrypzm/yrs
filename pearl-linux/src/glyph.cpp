#include "glyph.h"
#include <QHash>
#include <QPainter>
#include <QPainterPath>

Glyph::Glyph(QQuickItem *parent) : QQuickPaintedItem(parent) {
    setAntialiasing(true);
    connect(this, &Glyph::changed, this, [this] { update(); });
}

void Glyph::paint(QPainter *p) {
    p->setRenderHint(QPainter::Antialiasing);
    const qreal w = width(), h = height();
    if (m_shape == "play") {
        // two bars as far apart as they are wide, that lean together into a triangle; the right edge stays put
        const qreal u = h / 120, t = m_lean, right = w, cy = h / 2;
        auto part = [&](std::initializer_list<qreal> c) {
            QPolygonF s;
            for (auto i = c.begin(); i != c.end(); i += 4) s << QPointF(right - (i[0] + (i[2] - i[0]) * t) * u, cy + (i[1] + (i[3] - i[1]) * t) * u);
            p->drawPolygon(s);
        };
        p->setPen(Qt::NoPen);
        p->setBrush(m_color);
        const qreal W = 93.5, H = 54;
        part({60, -60, W, -H, 40, -60, W / 2 - .3, -H / 2, 40, 60, W / 2 - .3, H / 2, 60, 60, W, H});
        part({20, -60, W / 2 + .3, -H / 2, 0, -60, 0, 0, 0, 60, 0, 0, 20, 60, W / 2 + .3, H / 2});
        return;
    }
    struct Line { qreal w, h, width; QList<QList<QPointF>> strokes; };
    static const QHash<QString, Line> lines{
        {"down", {17.17, 10.3, 2, {{{.707, .707}, {8.583, 8.583}, {16.46, .707}}}}},
        {"back", {10.3, 17.17, 2, {{{9.29, .707}, {1.414, 8.583}, {9.29, 16.46}}}}},
        {"plus", {14, 14, 1.8, {{{7, 0}, {7, 14}}, {{0, 7}, {14, 7}}}}},
        {"check", {15, 11.4, 1.8, {{{.65, 5.3}, {5.4, 10.05}, {14.35, .65}}}}},
        {"grip", {12.6, 6, 1.4, {{{0, .7}, {12.6, .7}}, {{0, 5.3}, {12.6, 5.3}}}}},
        {"close", {11, 11, 1.4, {{{.6, .6}, {10.4, 10.4}}, {{10.4, .6}, {.6, 10.4}}}}},
        {"min", {11, 11, 1.4, {{{0, 5.5}, {11, 5.5}}}}},
        {"max", {11, 11, 1.4, {{{.7, .7}, {10.3, .7}, {10.3, 10.3}, {.7, 10.3}, {.7, .7}}}}}};
    if (m_shape == "more") {
        const qreal k = w / 17.167;
        p->scale(k, k);
        p->setPen(Qt::NoPen);
        p->setBrush(m_color);
        for (qreal x : {1.717, 8.583, 15.45}) p->drawEllipse(QPointF(x, h / k / 2), 1.717, 1.717);
    } else if (m_shape == "heart") {
        const qreal k = w / 17.167;
        p->scale(k, k);
        QPainterPath s;
        s.moveTo(8.58, 14.61);
        s.lineTo(2.2, 8.24);
        s.cubicTo(.6, 6.63, .6, 4.01, 2.2, 2.4);
        s.cubicTo(3.82, .79, 6.43, .79, 8.04, 2.4);
        s.lineTo(8.58, 2.95);
        s.lineTo(9.13, 2.4);
        s.cubicTo(10.74, .79, 13.35, .79, 14.96, 2.4);
        s.cubicTo(16.57, 4.01, 16.57, 6.63, 14.96, 8.24);
        s.closeSubpath();
        p->setPen(QPen(m_color, 2, Qt::SolidLine, Qt::FlatCap, Qt::MiterJoin));
        p->setBrush(m_filled ? QBrush(m_color) : Qt::NoBrush);
        p->drawPath(s);
    } else if (const auto l = lines.constFind(m_shape); l != lines.constEnd()) {
        const qreal k = qMin(w / l->w, h / l->h);
        p->translate((w - l->w * k) / 2, (h - l->h * k) / 2);
        p->scale(k, k);
        p->setPen(QPen(m_color, l->width, Qt::SolidLine, Qt::FlatCap, Qt::MiterJoin));
        for (const auto &s : l->strokes) p->drawPolyline(s.constData(), s.size());
    }
}
