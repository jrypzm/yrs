#pragma once
#include <QColor>
#include <QQuickPaintedItem>
#include <qqmlintegration.h>
/** Every symbol, drawn as on the phone: sharp corners, one line thickness. "play" leans into the pause with lean 0..1. */
class Glyph : public QQuickPaintedItem {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString shape MEMBER m_shape NOTIFY changed)
    Q_PROPERTY(QColor color MEMBER m_color NOTIFY changed)
    Q_PROPERTY(bool filled MEMBER m_filled NOTIFY changed)
    Q_PROPERTY(qreal lean MEMBER m_lean NOTIFY changed)
public:
    explicit Glyph(QQuickItem *parent = nullptr);
    void paint(QPainter *p) override;
signals:
    void changed();
private:
    QString m_shape;
    QColor m_color = Qt::white;
    bool m_filled = false;
    qreal m_lean = 0;
};
