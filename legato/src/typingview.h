#pragma once

#include <QColor>
#include <QElapsedTimer>
#include <QQuickPaintedItem>
#include <QTimer>

class TypingEngine;

// Paints the three visible lines of the test. QQuickPaintedItem is the right
// tool here: text is laid out with QFontMetricsF, coloured per character, and
// repainted only when a key lands or the caret is gliding, so the surface stays
// cheap and exact. The caret eases toward its target (legato: one connected
// motion) and breathes instead of hard-blinking.
class TypingView : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(QObject *source READ source WRITE setSource NOTIFY sourceChanged)
    Q_PROPERTY(QString accent READ accent WRITE setAccent NOTIFY styleChanged)
    Q_PROPERTY(QString textColor READ textColor WRITE setTextColor NOTIFY styleChanged)
    Q_PROPERTY(QString dimColor READ dimColor WRITE setDimColor NOTIFY styleChanged)
    Q_PROPERTY(QString faintColor READ faintColor WRITE setFaintColor NOTIFY styleChanged)
    Q_PROPERTY(QString errorColor READ errorColor WRITE setErrorColor NOTIFY styleChanged)
    Q_PROPERTY(QString fontFamily READ fontFamily WRITE setFontFamily NOTIFY styleChanged)
    Q_PROPERTY(int fontSize READ fontSize WRITE setFontSize NOTIFY styleChanged)
    Q_PROPERTY(bool caretBlock READ caretBlock WRITE setCaretBlock NOTIFY styleChanged)
    // A ghost "pace" caret that glides at a fixed WPM, so the typist can chase a
    // target rhythm (MonkeyType's pace caret). 0 turns it off.
    Q_PROPERTY(int paceWpm READ paceWpm WRITE setPaceWpm NOTIFY styleChanged)

public:
    explicit TypingView(QQuickItem *parent = nullptr);

    QObject *source() const { return m_source; }
    void setSource(QObject *source);

    QString accent() const { return m_accent.name(); }
    void setAccent(const QString &color);
    QString textColor() const { return m_textColor.name(); }
    void setTextColor(const QString &color);
    QString dimColor() const { return m_dimColor.name(); }
    void setDimColor(const QString &color);
    QString faintColor() const { return m_faintColor.name(); }
    void setFaintColor(const QString &color);
    QString errorColor() const { return m_errorColor.name(); }
    void setErrorColor(const QString &color);
    QString fontFamily() const { return m_fontFamily; }
    void setFontFamily(const QString &family);
    int fontSize() const { return m_fontSize; }
    void setFontSize(int size);
    bool caretBlock() const { return m_caretBlock; }
    void setCaretBlock(bool block);
    int paceWpm() const { return m_paceWpm; }
    void setPaceWpm(int wpm);

    void paint(QPainter *painter) override;

signals:
    void sourceChanged();
    void styleChanged();

private:
    void onEngineChanged();
    void tickAnimation();

    QObject *m_source = nullptr;
    TypingEngine *m_engine = nullptr;
    QColor m_accent = QColor(QStringLiteral("#FFD60A"));
    QColor m_textColor = QColor(QStringLiteral("#eceae7"));
    QColor m_dimColor = QColor(QStringLiteral("#5a5a63"));
    QColor m_faintColor = QColor(QStringLiteral("#3a3a43"));
    QColor m_errorColor = QColor(QStringLiteral("#ff5f56"));
    QString m_fontFamily = QStringLiteral("JetBrains Mono");
    int m_fontSize = 30;
    bool m_caretBlock = false;
    int m_paceWpm = 0;

    // Animation state: the caret eases toward its freshly laid-out target.
    QTimer m_frame;
    QElapsedTimer m_clock;
    qreal m_caretX = -1.0;
    qreal m_caretY = -1.0;
    qreal m_caretH = 0.0;
    qreal m_targetX = -1.0;
    qreal m_targetY = -1.0;
    qreal m_targetH = 0.0;
    qreal m_pulse = 0.0;     // soft breathing 0..1
    bool m_haveCaret = false;
};
