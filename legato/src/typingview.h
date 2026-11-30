#pragma once

#include <QQuickPaintedItem>
#include <QTimer>

class TypingEngine;

// Paints the three visible lines of the test. QQuickPaintedItem is the right
// tool here: text is laid out with QFontMetricsF, coloured per character, and
// repainted only when a key lands, so the surface stays cheap and exact.
class TypingView : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(QObject *source READ source WRITE setSource NOTIFY sourceChanged)
    Q_PROPERTY(QString accent READ accent WRITE setAccent NOTIFY styleChanged)
    Q_PROPERTY(QString textColor READ textColor WRITE setTextColor NOTIFY styleChanged)
    Q_PROPERTY(QString dimColor READ dimColor WRITE setDimColor NOTIFY styleChanged)
    Q_PROPERTY(QString errorColor READ errorColor WRITE setErrorColor NOTIFY styleChanged)
    Q_PROPERTY(QString fontFamily READ fontFamily WRITE setFontFamily NOTIFY styleChanged)
    Q_PROPERTY(int fontSize READ fontSize WRITE setFontSize NOTIFY styleChanged)

public:
    explicit TypingView(QQuickItem *parent = nullptr);

    QObject *source() const { return m_source; }
    void setSource(QObject *source);

    QString accent() const { return m_accent; }
    void setAccent(const QString &color);
    QString textColor() const { return m_textColor; }
    void setTextColor(const QString &color);
    QString dimColor() const { return m_dimColor; }
    void setDimColor(const QString &color);
    QString errorColor() const { return m_errorColor; }
    void setErrorColor(const QString &color);
    QString fontFamily() const { return m_fontFamily; }
    void setFontFamily(const QString &family);
    int fontSize() const { return m_fontSize; }
    void setFontSize(int size);

    void paint(QPainter *painter) override;

signals:
    void sourceChanged();
    void styleChanged();

private:
    QObject *m_source = nullptr;
    TypingEngine *m_engine = nullptr;
    QString m_accent = QStringLiteral("#FFD60A");
    QString m_textColor = QStringLiteral("#e8e6e3");
    QString m_dimColor = QStringLiteral("#5b5b63");
    QString m_errorColor = QStringLiteral("#ff5c5c");
    QString m_fontFamily = QStringLiteral("JetBrains Mono");
    int m_fontSize = 28;
    QTimer m_blink;
    bool m_caretOn = true;
};
