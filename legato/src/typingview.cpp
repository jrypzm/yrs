#include "typingview.h"

#include "typingengine.h"

#include <QFontMetricsF>
#include <QPainter>
#include <QPainterPath>
#include <QVector>
#include <QtMath>
#include <algorithm>

namespace {
struct Placement {
    int word = 0;
    qreal x = 0;
    qreal width = 0;
};

QColor withAlpha(const QColor &color, int alpha)
{
    QColor out = color;
    out.setAlpha(alpha);
    return out;
}

QColor mix(const QColor &a, const QColor &b, qreal t)
{
    return QColor::fromRgbF(a.redF() + (b.redF() - a.redF()) * t,
                            a.greenF() + (b.greenF() - a.greenF()) * t,
                            a.blueF() + (b.blueF() - a.blueF()) * t);
}
} // namespace

TypingView::TypingView(QQuickItem *parent)
    : QQuickPaintedItem(parent)
{
    setAntialiasing(true);
    setOpaquePainting(false);
    setRenderTarget(QQuickPaintedItem::FramebufferObject);

    m_clock.start();
    m_frame.setInterval(16);
    connect(&m_frame, &QTimer::timeout, this, &TypingView::tickAnimation);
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
        connect(m_engine, &TypingEngine::changed, this, &TypingView::onEngineChanged);
        connect(m_engine, &TypingEngine::wordsChanged, this, [this] {
            m_haveCaret = false; // a new drill: snap, do not slide across the screen
            onEngineChanged();
        });
        connect(m_engine, &TypingEngine::stateChanged, this, &TypingView::onEngineChanged);
    }
    onEngineChanged();
    emit sourceChanged();
}

void TypingView::onEngineChanged()
{
    if (m_engine && m_engine->state() == TypingEngine::State::Running && !m_frame.isActive())
        m_frame.start();
    update();
}

void TypingView::tickAnimation()
{
    const qreal now = m_clock.elapsed() / 1000.0;
    m_pulse = 0.5 + 0.5 * std::cos(now * 3.6);

    bool moving = false;
    if (m_targetX >= 0) {
        const qreal k = 0.38;
        if (!m_haveCaret || m_caretX < 0) {
            m_caretX = m_targetX;
            m_caretY = m_targetY;
            m_caretH = m_targetH;
            m_haveCaret = true;
        } else {
            m_caretX += (m_targetX - m_caretX) * k;
            m_caretY += (m_targetY - m_caretY) * k;
            m_caretH += (m_targetH - m_caretH) * k;
        }
        moving = qAbs(m_targetX - m_caretX) > 0.25 || qAbs(m_targetY - m_caretY) > 0.25;
    }

    const bool running = m_engine && m_engine->state() == TypingEngine::State::Running;
    update();
    if (!running && !moving)
        m_frame.stop(); // zero idle cost once the caret has settled
}

void TypingView::setAccent(const QString &color)
{
    const QColor c(color);
    if (m_accent == c)
        return;
    m_accent = c;
    update();
    emit styleChanged();
}

void TypingView::setTextColor(const QString &color)
{
    const QColor c(color);
    if (m_textColor == c)
        return;
    m_textColor = c;
    update();
    emit styleChanged();
}

void TypingView::setDimColor(const QString &color)
{
    const QColor c(color);
    if (m_dimColor == c)
        return;
    m_dimColor = c;
    update();
    emit styleChanged();
}

void TypingView::setFaintColor(const QString &color)
{
    const QColor c(color);
    if (m_faintColor == c)
        return;
    m_faintColor = c;
    update();
    emit styleChanged();
}

void TypingView::setErrorColor(const QString &color)
{
    const QColor c(color);
    if (m_errorColor == c)
        return;
    m_errorColor = c;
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
    size = qBound(14, size, 72);
    if (m_fontSize == size)
        return;
    m_fontSize = size;
    update();
    emit styleChanged();
}

void TypingView::setCaretBlock(bool block)
{
    if (m_caretBlock == block)
        return;
    m_caretBlock = block;
    update();
    emit styleChanged();
}

void TypingView::setPaceWpm(int wpm)
{
    wpm = qBound(0, wpm, 250);
    if (m_paceWpm == wpm)
        return;
    m_paceWpm = wpm;
    if (m_paceWpm > 0 && m_engine && m_engine->state() == TypingEngine::State::Running
        && !m_frame.isActive())
        m_frame.start();
    update();
    emit styleChanged();
}

void TypingView::paint(QPainter *painter)
{
    if (!m_engine) {
        m_targetX = -1;
        return;
    }

    const QStringList words = m_engine->words();
    const QStringList typed = m_engine->typedWords();
    if (words.isEmpty()) {
        m_targetX = -1;
        return;
    }

    QFont font(m_fontFamily);
    font.setPixelSize(m_fontSize);
    font.setStyleHint(QFont::Monospace);
    font.setFixedPitch(true);
    font.setWeight(QFont::Medium);
    painter->setFont(font);
    painter->setRenderHint(QPainter::Antialiasing, true);
    painter->setRenderHint(QPainter::TextAntialiasing, true);

    const QFontMetricsF fm(font);
    const qreal space = fm.horizontalAdvance(QLatin1Char(' '));
    const qreal sidePad = 16.0;
    const qreal available = qMin(width() - 2 * sidePad, qreal(m_fontSize * 32.0));
    const qreal lineHeight = fm.height() * 1.9;
    const qreal left = (width() - available) / 2.0;

    // Greedy word wrap into lines.
    QVector<QVector<Placement>> lines;
    QVector<int> lineOf(words.size(), 0);
    QVector<qreal> wordX(words.size(), 0);
    lines.append(QVector<Placement>());
    qreal x = 0.0;
    for (int i = 0; i < words.size(); ++i) {
        const qreal wordWidth = fm.horizontalAdvance(words.at(i));
        if (x > 0.0 && x + wordWidth > available) {
            lines.append(QVector<Placement>());
            x = 0.0;
        }
        lineOf[i] = lines.size() - 1;
        wordX[i] = x;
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

    const TypingEngine::State state = m_engine->state();
    const bool finished = state == TypingEngine::State::Finished;
    const bool paused = state == TypingEngine::State::Paused;

    qreal foundCaretX = -1, foundCaretY = -1, foundCaretH = fm.ascent() + fm.descent();

    painter->setPen(Qt::NoPen);
    for (int line = firstLine; line < firstLine + visible && line < lines.size(); ++line) {
        const qreal rowTop = blockTop + (line - firstLine) * lineHeight;
        const qreal baseline = rowTop + fm.ascent() + lineHeight * 0.26;
        const bool activeRow = line == currentLine && !finished;

        if (activeRow) {
            // A whisper of accent behind the live line, plus a short marker tab.
            painter->fillRect(QRectF(left - 14, rowTop + lineHeight * 0.08, available + 28,
                                     lineHeight * 0.84),
                              withAlpha(m_accent, 7));
            QPainterPath tab;
            tab.addRoundedRect(QRectF(left - 22, baseline - fm.ascent() * 0.72, 3.0,
                                      fm.ascent() * 0.92),
                               1.5, 1.5);
            painter->fillPath(tab, withAlpha(m_accent, 150));
        }

        for (const Placement &place : lines.at(line)) {
            const QString &target = words.at(place.word);
            const QString passed = typed.value(place.word);
            const bool active = place.word == currentWord && !finished;
            const bool done = place.word < currentWord;
            const int caretIndex = active ? qBound(0, m_engine->currentChar(),
                                                    qMax(target.size(), passed.size()))
                                          : -1;

            qreal cx = left + place.x;
            int drawn = 0;

            for (int j = 0; j < target.size(); ++j) {
                if (active && drawn == caretIndex) {
                    foundCaretX = cx;
                    foundCaretY = baseline - fm.ascent();
                }
                const bool typedYet = j < passed.size();
                const bool correct = typedYet && passed.at(j) == target.at(j);
                QColor color;
                if (typedYet)
                    color = correct ? m_textColor : m_errorColor;
                else if (active)
                    color = mix(m_faintColor, m_textColor, 0.55);
                else if (done)
                    color = m_dimColor;
                else
                    color = m_faintColor;

                painter->setPen(color);
                painter->drawText(QPointF(cx, baseline), QString(target.at(j)));
                cx += fm.horizontalAdvance(target.at(j));
                ++drawn;
            }

            // Overflow: characters typed past the word end stay visible, in red,
            // so the mistake is obvious without hiding the next word.
            if (passed.size() > target.size()) {
                const QString extra = passed.mid(target.size());
                painter->setPen(withAlpha(m_errorColor, 190));
                for (int j = 0; j < extra.size(); ++j) {
                    if (active && drawn == caretIndex) {
                        foundCaretX = cx;
                        foundCaretY = baseline - fm.ascent();
                    }
                    painter->drawText(QPointF(cx, baseline), QString(extra.at(j)));
                    cx += fm.horizontalAdvance(extra.at(j));
                    ++drawn;
                }
                painter->setPen(QPen(withAlpha(m_errorColor, 150), 1.4));
                painter->drawLine(QPointF(left + place.x + fm.horizontalAdvance(target), baseline + fm.descent() * 0.7),
                                  QPointF(cx, baseline + fm.descent() * 0.7));
                painter->setPen(Qt::NoPen);
            }

            if (active && drawn == caretIndex) {
                foundCaretX = cx;
                foundCaretY = baseline - fm.ascent();
            }
        }
    }

    // Ghost pace caret: a faint marker gliding at the chosen target WPM, so the
    // typist has a rhythm to chase. Drawn under the live caret.
    if (m_paceWpm > 0 && state == TypingEngine::State::Running) {
        const qreal paceCps = m_paceWpm * 5.0 / 60.0;
        qreal remaining = paceCps * (m_engine->elapsedMs() / 1000.0);
        int pw = 0, pc = 0;
        bool found = false;
        for (int i = 0; i < words.size(); ++i) {
            const int len = words.at(i).size();
            if (remaining <= len) {
                pw = i;
                pc = int(remaining);
                found = true;
                break;
            }
            remaining -= len + 1;
        }
        if (!found) {
            pw = words.size() - 1;
            pc = words.last().size();
        }
        const int pl = lineOf.at(pw);
        if (pl >= firstLine && pl < firstLine + visible) {
            const qreal rowTop = blockTop + (pl - firstLine) * lineHeight;
            const qreal baseline = rowTop + fm.ascent() + lineHeight * 0.26;
            const qreal gx = left + wordX.at(pw)
                + fm.horizontalAdvance(words.at(pw).left(qBound(0, pc, words.at(pw).size())));
            QPainterPath ghost;
            ghost.addRoundedRect(QRectF(gx - 1.0, baseline - fm.ascent() - 1, 2.0,
                                        fm.ascent() + fm.descent() + 2),
                                 1, 1);
            painter->fillPath(ghost, withAlpha(m_dimColor, 140));
            QPainterPath cap;
            cap.moveTo(gx - 3.2, baseline - fm.ascent() - 7);
            cap.lineTo(gx + 3.2, baseline - fm.ascent() - 7);
            cap.lineTo(gx, baseline - fm.ascent() - 2);
            cap.closeSubpath();
            painter->fillPath(cap, withAlpha(m_dimColor, 170));
        }
    }

    // Update the caret target; the frame timer eases the drawn caret toward it.
    if (foundCaretX >= 0 && !finished) {
        m_targetX = foundCaretX;
        m_targetY = foundCaretY;
        m_targetH = foundCaretH;
        if (!m_haveCaret) {
            m_caretX = m_targetX;
            m_caretY = m_targetY;
            m_caretH = m_targetH;
            m_haveCaret = true;
        }
        if (!m_frame.isActive())
            m_frame.start();

        const qreal cx = m_caretX;
        const qreal cy = m_caretY;
        const qreal ch = m_caretH > 0 ? m_caretH : foundCaretH;
        const qreal breathe = 0.45 + 0.55 * m_pulse;
        const QColor caretColor = paused ? m_dimColor : m_accent;

        if (m_caretBlock) {
            QPainterPath block;
            block.addRoundedRect(QRectF(cx, cy - 2, qMax(2.0, space), ch + 4), 3, 3);
            painter->fillPath(block, withAlpha(caretColor, int(55 * breathe) + 20));
        } else {
            // Soft outer glow, then a crisp rounded bar.
            if (!paused) {
                QPainterPath glow;
                glow.addRoundedRect(QRectF(cx - 2.6, cy - 3, 5.6, ch + 6), 3, 3);
                painter->fillPath(glow, withAlpha(m_accent, int(26 * breathe)));
            }
            QPainterPath bar;
            bar.addRoundedRect(QRectF(cx - 1.2, cy - 2, 2.6, ch + 4), 1.3, 1.3);
            painter->fillPath(bar, withAlpha(caretColor, int(205 * breathe) + 50));
        }
    } else {
        m_targetX = -1;
    }
}
