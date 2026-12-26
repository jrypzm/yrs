#include "names.h"
#include <QDir>
#include <QRegularExpression>

static QString quotes(const QString &s) {
    if (!s.contains('"') && !s.contains('\'')) return s;
    QString out;
    for (int i = 0; i < s.size(); ++i) {
        const bool opens = i == 0 || s[i - 1].isSpace() || QStringLiteral("([{–—-/").contains(s[i - 1]);
        out += s[i] == '"' ? QChar(opens ? 0x201C : 0x201D) : s[i] == '\'' ? QChar(0x2019) : s[i];
    }
    return out;
}

QString Names::artist(const QString &raw) {
    QString s = raw;
    if (s.endsWith(" - Topic")) s.chop(8);
    if (s.size() > 5 && s.endsWith("VEVO")) s.chop(4);
    s = s.trimmed();
    return s.isEmpty() ? raw : s;
}

/** Few rules, all careful: when one of them would leave nothing, the name stays as it was. */
QString Names::title(const QString &raw, const QString &by) {
    static const QRegularExpression official(R"(\s*[(\[]\s*official(\s+(music|lyrics?|audio|video|hd|4k|visuali[sz]er))*\s*[)\]])", QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression dash(R"(\s+[-–—]\s+)", QRegularExpression::UseUnicodePropertiesOption);
    static const QRegularExpression space(R"(\s{2,})");
    QString s = QString(raw).remove(official).trimmed();
    if (s.isEmpty()) return raw;
    const QString who = by.isEmpty() ? QString() : artist(by);
    auto same = [](const QString &a, const QString &b) { return !b.isEmpty() && a.compare(b, Qt::CaseInsensitive) == 0; };
    for (;;) {
        const auto cut = dash.match(s);
        if (!cut.hasMatch()) break;
        const QString first = s.left(cut.capturedStart()), rest = s.mid(cut.capturedEnd());
        const auto more = dash.match(rest);
        if (rest.trimmed().isEmpty() || !(same(first, who) || same(first, by) || (more.hasMatch() && same(first, rest.left(more.capturedStart()))))) break;
        s = rest;
    }
    return quotes(s.replace(dash, QStringLiteral(" – ")).replace(space, " "));
}

QString Names::plain(const QString &s) {
    QString out;
    const QString d = s.normalized(QString::NormalizationForm_KD).toLower();
    out.reserve(d.size());
    for (const QChar c : d) {
        if (c.isMark() || c == '\'' || c == QChar(0x2019) || c == QChar(0x2018) || c == '`') continue;
        if (c.isLetterOrNumber() || c.isSurrogate()) out += c;
        else if (!out.isEmpty() && !out.endsWith(' ')) out += ' ';
    }
    return out.trimmed();
}

QString Names::clock(qint64 ms) {
    const qint64 s = ms / 1000, h = s / 3600;
    return h ? QStringLiteral("%1:%2:%3").arg(h).arg(s / 60 % 60, 2, 10, QChar('0')).arg(s % 60, 2, 10, QChar('0'))
             : QStringLiteral("%1:%2").arg(s / 60).arg(s % 60, 2, 10, QChar('0'));
}
QString Names::file(const QString &path) { return path.section('/', -1); }
QString Names::place(const QString &folder) {
    const QString home = QDir::homePath();
    if (folder == home) return "Home";
    return folder.startsWith(home + '/') ? "Home / " + folder.mid(home.size() + 1).replace('/', " / ") : folder;
}
