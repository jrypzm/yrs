#pragma once

#include <QChar>
#include <QHash>
#include <QSet>
#include <QString>
#include <QStringList>

// One source of truth for the physical keyboard. Both the curriculum and the
// diagnostic engine ask this file which finger owns a key, so a lesson and a
// diagnosis can never disagree about your hands.
namespace KeyMap {

inline QChar shiftedBase(QChar key)
{
    static const QHash<QChar, QChar> map = {
        {QLatin1Char('~'), QLatin1Char('`')}, {QLatin1Char('!'), QLatin1Char('1')},
        {QLatin1Char('@'), QLatin1Char('2')}, {QLatin1Char('#'), QLatin1Char('3')},
        {QLatin1Char('$'), QLatin1Char('4')}, {QLatin1Char('%'), QLatin1Char('5')},
        {QLatin1Char('^'), QLatin1Char('6')}, {QLatin1Char('&'), QLatin1Char('7')},
        {QLatin1Char('*'), QLatin1Char('8')}, {QLatin1Char('('), QLatin1Char('9')},
        {QLatin1Char(')'), QLatin1Char('0')}, {QLatin1Char('_'), QLatin1Char('-')},
        {QLatin1Char('+'), QLatin1Char('=')}, {QLatin1Char('{'), QLatin1Char('[')},
        {QLatin1Char('}'), QLatin1Char(']')}, {QLatin1Char('|'), QLatin1Char('\\')},
        {QLatin1Char(':'), QLatin1Char(';')}, {QLatin1Char('"'), QLatin1Char('\'')},
        {QLatin1Char('<'), QLatin1Char(',')}, {QLatin1Char('>'), QLatin1Char('.')},
        {QLatin1Char('?'), QLatin1Char('/')},
    };
    return map.value(key);
}

inline QChar physicalKey(QChar key)
{
    if (key.isUpper())
        return key.toLower();
    const QChar mapped = shiftedBase(key);
    return mapped.isNull() ? key.toLower() : mapped;
}

inline bool needsShift(QChar key)
{
    return key.isUpper() || !shiftedBase(key).isNull();
}

inline QString fingerForKey(QChar key)
{
    static const QHash<QChar, QString> map = {
        {QLatin1Char('`'), QStringLiteral("lp")}, {QLatin1Char('1'), QStringLiteral("lp")},
        {QLatin1Char('q'), QStringLiteral("lp")}, {QLatin1Char('a'), QStringLiteral("lp")},
        {QLatin1Char('z'), QStringLiteral("lp")},
        {QLatin1Char('2'), QStringLiteral("lr")}, {QLatin1Char('w'), QStringLiteral("lr")},
        {QLatin1Char('s'), QStringLiteral("lr")}, {QLatin1Char('x'), QStringLiteral("lr")},
        {QLatin1Char('3'), QStringLiteral("lm")}, {QLatin1Char('e'), QStringLiteral("lm")},
        {QLatin1Char('d'), QStringLiteral("lm")}, {QLatin1Char('c'), QStringLiteral("lm")},
        {QLatin1Char('4'), QStringLiteral("li")}, {QLatin1Char('5'), QStringLiteral("li")},
        {QLatin1Char('r'), QStringLiteral("li")}, {QLatin1Char('t'), QStringLiteral("li")},
        {QLatin1Char('f'), QStringLiteral("li")}, {QLatin1Char('g'), QStringLiteral("li")},
        {QLatin1Char('v'), QStringLiteral("li")}, {QLatin1Char('b'), QStringLiteral("li")},
        {QLatin1Char('6'), QStringLiteral("ri")}, {QLatin1Char('7'), QStringLiteral("ri")},
        {QLatin1Char('y'), QStringLiteral("ri")}, {QLatin1Char('u'), QStringLiteral("ri")},
        {QLatin1Char('h'), QStringLiteral("ri")}, {QLatin1Char('j'), QStringLiteral("ri")},
        {QLatin1Char('n'), QStringLiteral("ri")}, {QLatin1Char('m'), QStringLiteral("ri")},
        {QLatin1Char('8'), QStringLiteral("rm")}, {QLatin1Char('i'), QStringLiteral("rm")},
        {QLatin1Char('k'), QStringLiteral("rm")}, {QLatin1Char(','), QStringLiteral("rm")},
        {QLatin1Char('9'), QStringLiteral("rr")}, {QLatin1Char('o'), QStringLiteral("rr")},
        {QLatin1Char('l'), QStringLiteral("rr")}, {QLatin1Char('.'), QStringLiteral("rr")},
        {QLatin1Char('0'), QStringLiteral("rp")}, {QLatin1Char('-'), QStringLiteral("rp")},
        {QLatin1Char('='), QStringLiteral("rp")}, {QLatin1Char('['), QStringLiteral("rp")},
        {QLatin1Char(']'), QStringLiteral("rp")}, {QLatin1Char('\\'), QStringLiteral("rp")},
        {QLatin1Char('p'), QStringLiteral("rp")}, {QLatin1Char(';'), QStringLiteral("rp")},
        {QLatin1Char('/'), QStringLiteral("rp")}, {QLatin1Char('\''), QStringLiteral("rp")},
        {QLatin1Char(' '), QStringLiteral("thumb")},
    };
    return map.value(physicalKey(key));
}

inline QString fingerName(const QString &id)
{
    static const QHash<QString, QString> names = {
        {QStringLiteral("lp"), QStringLiteral("Left pinky")},
        {QStringLiteral("lr"), QStringLiteral("Left ring")},
        {QStringLiteral("lm"), QStringLiteral("Left middle")},
        {QStringLiteral("li"), QStringLiteral("Left index")},
        {QStringLiteral("thumb"), QStringLiteral("Thumb")},
        {QStringLiteral("ri"), QStringLiteral("Right index")},
        {QStringLiteral("rm"), QStringLiteral("Right middle")},
        {QStringLiteral("rr"), QStringLiteral("Right ring")},
        {QStringLiteral("rp"), QStringLiteral("Right pinky")},
    };
    return names.value(id);
}

inline QString handForFinger(const QString &id)
{
    if (id == QStringLiteral("thumb"))
        return QStringLiteral("both");
    if (id.startsWith(QLatin1Char('l')))
        return QStringLiteral("left");
    return QStringLiteral("right");
}

inline QStringList keysForFinger(const QString &id)
{
    static const QHash<QString, QStringList> keys = {
        {QStringLiteral("lp"), {QStringLiteral("q"), QStringLiteral("a"), QStringLiteral("z"),
                                QStringLiteral("1")}},
        {QStringLiteral("lr"), {QStringLiteral("w"), QStringLiteral("s"), QStringLiteral("x"),
                                QStringLiteral("2")}},
        {QStringLiteral("lm"), {QStringLiteral("e"), QStringLiteral("d"), QStringLiteral("c"),
                                QStringLiteral("3")}},
        {QStringLiteral("li"), {QStringLiteral("r"), QStringLiteral("t"), QStringLiteral("f"),
                                QStringLiteral("g"), QStringLiteral("v"), QStringLiteral("b"),
                                QStringLiteral("4"), QStringLiteral("5")}},
        {QStringLiteral("ri"), {QStringLiteral("y"), QStringLiteral("u"), QStringLiteral("h"),
                                QStringLiteral("j"), QStringLiteral("n"), QStringLiteral("m"),
                                QStringLiteral("6"), QStringLiteral("7")}},
        {QStringLiteral("rm"), {QStringLiteral("i"), QStringLiteral("k"), QStringLiteral(","),
                                QStringLiteral("8")}},
        {QStringLiteral("rr"), {QStringLiteral("o"), QStringLiteral("l"), QStringLiteral("."),
                                QStringLiteral("9")}},
        {QStringLiteral("rp"), {QStringLiteral("p"), QStringLiteral(";"), QStringLiteral("/"),
                                QStringLiteral("0")}},
        {QStringLiteral("thumb"), {QStringLiteral("space")}},
    };
    return keys.value(id);
}

inline QString displayKey(const QString &key)
{
    if (key == QStringLiteral("space") || key == QStringLiteral(" "))
        return QStringLiteral("space");
    return key;
}

// The keys around the letters. Standard touch-typing assignments: thumbs on
// Space, the pinkies on everything at the edges (Tab/Caps on the left, Enter/
// Backspace on the right), and Shift on the opposite hand's pinky.
inline bool isNamedKey(const QString &name)
{
    static const QSet<QString> set = {
        QStringLiteral("space"), QStringLiteral("backspace"), QStringLiteral("enter"),
        QStringLiteral("return"), QStringLiteral("tab"), QStringLiteral("capslock"),
        QStringLiteral("caps"), QStringLiteral("shift"), QStringLiteral("lshift"),
        QStringLiteral("rshift"), QStringLiteral("esc"), QStringLiteral("escape")};
    return set.contains(name.toLower());
}

inline QString fingerForNamed(const QString &name)
{
    const QString n = name.toLower();
    if (n == QStringLiteral("space"))
        return QStringLiteral("thumb");
    if (n == QStringLiteral("backspace") || n == QStringLiteral("enter")
        || n == QStringLiteral("return") || n == QStringLiteral("rshift"))
        return QStringLiteral("rp");
    if (n == QStringLiteral("tab") || n == QStringLiteral("capslock")
        || n == QStringLiteral("caps") || n == QStringLiteral("lshift")
        || n == QStringLiteral("esc") || n == QStringLiteral("escape"))
        return QStringLiteral("lp");
    if (n == QStringLiteral("shift"))
        return QStringLiteral("rp"); // generic; a lesson shows both pinkies
    return QString();
}

inline QString namedLabel(const QString &name)
{
    const QString n = name.toLower();
    if (n == QStringLiteral("space")) return QStringLiteral("space");
    if (n == QStringLiteral("backspace")) return QStringLiteral("⌫");  // ⌫
    if (n == QStringLiteral("enter") || n == QStringLiteral("return")) return QStringLiteral("⏎"); // ⏎
    if (n == QStringLiteral("tab")) return QStringLiteral("⇥");        // ⇥
    if (n == QStringLiteral("capslock") || n == QStringLiteral("caps")) return QStringLiteral("caps");
    if (n == QStringLiteral("esc") || n == QStringLiteral("escape")) return QStringLiteral("esc");
    return QStringLiteral("⇧");                                        // ⇧
}

inline QString homeKeyForFinger(const QString &finger)
{
    static const QHash<QString, QString> h = {
        {QStringLiteral("lp"), QStringLiteral("a")}, {QStringLiteral("lr"), QStringLiteral("s")},
        {QStringLiteral("lm"), QStringLiteral("d")}, {QStringLiteral("li"), QStringLiteral("f")},
        {QStringLiteral("ri"), QStringLiteral("j")}, {QStringLiteral("rm"), QStringLiteral("k")},
        {QStringLiteral("rr"), QStringLiteral("l")}, {QStringLiteral("rp"), QStringLiteral(";")},
        {QStringLiteral("thumb"), QStringLiteral("space")}};
    return h.value(finger);
}

} // namespace KeyMap
