#include "typingview.h"

#include "typingengine.h"

#include <QFontMetricsF>
#include <QPainter>
#include <QVector>
#include <algorithm>

namespace {
struct Placement {
    int word = 0;
    qreal x = 0;
    qreal width = 0;
};
} // namespace

TypingView::TypingView(QQuickItem *parent)
    : QQuickPaintedItem(parent)
{
    setAntialiasing(true);
    setOpaquePainting(false);
    m_blink.setInterval(530);
    connect(&m_blink, &QTimer::timeout, this, [this] {
        m_caretOn = !m_caretOn;
        update();
    });
    m_blink.start();
}

void TypingView::setSource(QObject *source)
{
    if (m_source == source)
        return;
    if (m_engine)
        disconnect(m_engine, nullptr, this, nullptr);
    m_source = source;
    m_engine = qobject_cast<TypingEngine *>(source);
    if (m_engine) {
        connect(m_engine, &TypingEngine::changed, this, qOverload<>(&QQuickItem::update));
        connect(m_engine, &TypingEngine::wordsChanged, this, qOverload<>(&QQuickItem::update));
        connect(m_engine, &TypingEngine::stateChanged, this, qOverload<>(&QQuickItem::update));
    }
    update();
    emit sourceChanged();
}

void TypingView::setAccent(const QString &color)
{
    if (m_accent == color)
        return;
    m_accent = color;
    update();
    emit styleChanged();
}

void TypingView::setTextColor(const QString &color)
{
    if (m_textColor == color)
        return;
    m_textColor = color;
    update();
    emit styleChanged();
}

void TypingView::setDimColor(const QString &color)
{
    if (m_dimColor == color)
        return;
    m_dimColor = color;
    update();
    emit styleChanged();
}

void TypingView::setErrorColor(const QString &color)
{
    if (m_errorColor == color)
        return;
    m_errorColor = color;
    update();
    emit styleChanged();
}

void TypingView::setFontFamily(const QString &family)
{
    if (m_fontFamily == family)
        return;
    m_fontFamily = family;
    update();
    emit styleChanged();
}

void TypingView::setFontSize(int size)
{
    if (m_fontSize == size)
        return;
    m_fontSize = qBound(14, size, 64);
    update();
    emit styleChanged();
}

void TypingView::paint(QPainter *painter)
{
    if (!m_engine)
        return;

    const QStringList words = m_engine->words();
    const QStringList typed = m_engine->typedWords();
    if (words.isEmpty())
        return;

    QFont font(m_fontFamily);
    font.setPixelSize(m_fontSize);
    font.setStyleHint(QFont::Monospace);
    font.setFixedPitch(true);
    switch (m_engine->state()) {
    case TypingEngine::State::Running:
    case TypingEngine::State::Paused:
        font.setWeight(QFont::Medium);
        break;
    default:
        break;
    }
    painter->setFont(font);
    painter->setRenderHint(QPainter::Antialiasing, true);
    painter->setRenderHint(QPainter::TextAntialiasing, true);

    const QFontMetricsF fm(font);
    const qreal space = fm.horizontalAdvance(QLatin1Char(' '));
    const qreal leftPad = 12.0;
    const qreal available = qMin(width() - 2 * leftPad, qreal(940));
    const qreal lineHeight = fm.height() * 1.85;
    const qreal left = (width() - available) / 2.0;

    QVector<QVector<Placement>> lines;
    QVector<int> lineOf(words.size(), 0);
    lines.append(QVector<Placement>());
    qreal x = 0.0;
    for (int i = 0; i < words.size(); ++i) {
        const qreal wordWidth = fm.horizontalAdvance(words.at(i));
        if (x > 0.0 && x + wordWidth > available) {
            lines.append(QVector<Placement>());
            x = 0.0;
        }
        lineOf[i] = lines.size() - 1;
        lines.last().append(Placement{i, x, wordWidth});
        x += wordWidth + space;
    }

    const int currentWord = qBound(0, m_engine->currentWord(), words.size() - 1);
    const int currentLine = lineOf.at(currentWord);
    int firstLine = qMax(0, currentLine - 1);
    if (lines.size() > 3)
        firstLine = qMin(firstLine, lines.size() - 3);

    const int visible = qMin(3, lines.size());
    const qreal blockTop = (height() - visible * lineHeight) / 2.0;
    const QColor text(m_textColor);
    const QColor dim(m_dimColor);
    const QColor error(m_errorColor);
    const QColor accent(m_accent);
    const bool showCaret = m_engine->state() != TypingEngine::State::Finished && m_caretOn;
    const bool paused = m_engine->state() == TypingEngine::State::Paused;

    painter->setPen(Qt::NoPen);
    for (int line = firstLine; line < firstLine + visible && line < lines.size(); ++line) {
        const qreal baseline = blockTop + (line - firstLine) * lineHeight + fm.ascent() + lineHeight * 0.22;

        if (showCaret && line == currentLine) {
            // A soft accent wash behind the active line, quiet enough to read.
            QColor wash(accent);
            wash.setAlpha(10);
            painter->fillRect(QRectF(left - 8, baseline - fm.ascent() - 4, available + 16, lineHeight),
                              wash);
        }

        for (const Placement &place : lines.at(line)) {
            const QString &target = words.at(place.word);
            const QString passed = typed.value(place.word);
            const bool active = place.word == currentWord;
            const bool done = place.word < currentWord;

            qreal cx = left + place.x;
            const qreal charWidth = fm.horizontalAdvance(QLatin1Char('M'));

            for (int j = 0; j < target.size(); ++j) {
                const bool typedYet = j < passed.size();
                const bool correct = typedYet && passed.at(j) == target.at(j);
                QColor color;
                if (typedYet)
                    color = correct ? text : error;
                else if (active)
                    color = QColor(text.red(), text.green(), text.blue(), 165);
                else if (done)
                    color = dim;
                else
                    color = QColor(dim.red(), dim.green(), dim.blue(), 205);

                painter->setPen(color);
                painter->drawText(QPointF(cx, baseline), QString(target.at(j)));
                cx += fm.horizontalAdvance(target.at(j));
            }

            // Extra characters typed past the end of a word stay visible so the
            // mistake is obvious without hiding the next word.
            if (passed.size() > target.size()) {
                const QString extra = passed.mid(target.size());
                painter->setPen(error);
                painter->drawText(QPointF(cx, baseline), extra);
                painter->drawLine(QPointF(cx, baseline + fm.descent() * 0.8),
                                  QPointF(cx + fm.horizontalAdvance(extra), baseline + fm.descent() * 0.8));
            }

            if (showCaret && active) {
                const int caretIndex = qBound(0, m_engine->currentChar(), target.size());
                const qreal caretX = left + place.x + caretIndex * charWidth;
                const QColor caretColor = paused ? dim : accent;
                painter->fillRect(QRectF(caretX - 1.0, baseline - fm.ascent() - 3.0, 2.2,
                                         fm.ascent() + fm.descent() + 6.0),
                                  caretColor);
            }
        }
    }
}
