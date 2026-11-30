#include "wordlist.h"

#include <QFile>
#include <QRandomGenerator>
#include <algorithm>

bool WordList::load(const QString &path)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
        return false;

    QSet<QString> seen;
    QStringList words;
    while (!file.atEnd()) {
        const QString word = QString::fromUtf8(file.readLine()).trimmed().toLower();
        if (word.size() < 2 || word.size() > 12 || seen.contains(word))
            continue;
        bool plain = true;
        for (QChar c : word) {
            if (c < QLatin1Char('a') || c > QLatin1Char('z')) {
                plain = false;
                break;
            }
        }
        if (!plain)
            continue;
        seen.insert(word);
        words.append(word);
    }
    if (words.isEmpty())
        return false;

    m_words = words;
    m_next.clear();
    for (const QString &word : m_words) {
        const QString padded = QStringLiteral("^^") + word + QLatin1Char('$');
        for (int i = 2; i < padded.size(); ++i) {
            const QString prefix = padded.mid(i - 2, 2);
            const QChar next = padded.at(i);
            auto &options = m_next[prefix];
            bool found = false;
            for (auto &option : options) {
                if (option.first == next) {
                    ++option.second;
                    found = true;
                    break;
                }
            }
            if (!found)
                options.append({next, 1});
        }
    }

    QHash<QString, int> bigrams, trigrams;
    for (const QString &word : m_words) {
        const QString padded = QLatin1Char('^') + word + QLatin1Char('$');
        for (int i = 0; i + 2 <= padded.size(); ++i) {
            const QString chunk = padded.mid(i, 2);
            if (!chunk.contains(QLatin1Char('^')) && !chunk.contains(QLatin1Char('$')))
                ++bigrams[chunk];
        }
        for (int i = 0; i + 3 <= padded.size(); ++i) {
            const QString chunk = padded.mid(i, 3);
            if (!chunk.contains(QLatin1Char('^')) && !chunk.contains(QLatin1Char('$')))
                ++trigrams[chunk];
        }
    }

    auto topChunks = [](const QHash<QString, int> &counts, int limit) {
        QVector<QPair<int, QString>> sorted;
        for (auto it = counts.constBegin(); it != counts.constEnd(); ++it)
            sorted.append({it.value(), it.key()});
        std::sort(sorted.begin(), sorted.end(),
                  [](const QPair<int, QString> &a, const QPair<int, QString> &b) { return a.first > b.first; });
        QStringList out;
        for (int i = 0; i < qMin(limit, sorted.size()); ++i)
            out.append(sorted.at(i).second);
        return out;
    };

    m_chunks = topChunks(bigrams, 120);
    m_chunks.append(topChunks(trigrams, 80));
    return true;
}

QSet<QChar> WordList::letters() const
{
    QSet<QChar> out;
    for (const QString &word : m_words)
        for (QChar c : word)
            out.insert(c);
    return out;
}

bool WordList::allowed(const QString &word, const QSet<QChar> &unlocked)
{
    if (unlocked.isEmpty())
        return true;
    for (QChar c : word)
        if (!unlocked.contains(c))
            return false;
    return true;
}

QChar WordList::focusLetter(const QStringList &focus)
{
    for (const QString &value : focus) {
        if (value.isEmpty())
            continue;
        const QChar c = value.at(0).toLower();
        if (c >= QLatin1Char('a') && c <= QLatin1Char('z'))
            return c;
    }
    return {};
}

QStringList WordList::generate(int count, const QStringList &focus, const QSet<QChar> &unlocked, quint32 seed) const
{
    if (count <= 0 || m_words.isEmpty())
        return {};

    const QSet<QChar> alphabet = unlocked.isEmpty() ? letters() : unlocked;
    QSet<QChar> focusSet;
    for (const QString &value : focus) {
        if (!value.isEmpty() && value.at(0).isLetter())
            focusSet.insert(value.at(0).toLower());
    }

    QVector<QString> candidates;
    QVector<QString> focused;
    candidates.reserve(m_words.size() / 2);
    for (const QString &word : m_words) {
        if (!allowed(word, alphabet))
            continue;
        candidates.append(word);
        if (!focusSet.isEmpty()) {
            for (QChar c : word) {
                if (focusSet.contains(c)) {
                    focused.append(word);
                    break;
                }
            }
        }
    }

    QRandomGenerator rng(seed ? seed : QRandomGenerator::global()->generate());
    QStringList out;
    out.reserve(count);
    for (int i = 0; i < count; ++i) {
        QString word;
        if (!focused.isEmpty() && (candidates.isEmpty() || rng.bounded(100) < 70)) {
            word = focused.at(int(rng.bounded(focused.size())));
        } else if (!candidates.isEmpty()) {
            word = candidates.at(int(rng.bounded(candidates.size())));
        } else {
            word = pseudoWord(alphabet, focusLetter(focus), rng);
        }

        if (!out.isEmpty() && out.last() == word && !candidates.isEmpty())
            word = candidates.at(int(rng.bounded(candidates.size())));
        out.append(word);
    }
    return out;
}

QStringList WordList::generateChunks(int count, const QStringList &focus, const QSet<QChar> &unlocked,
                                     quint32 seed) const
{
    if (count <= 0)
        return {};

    const QSet<QChar> alphabet = unlocked.isEmpty() ? letters() : unlocked;
    QSet<QChar> focusSet;
    for (const QString &value : focus) {
        if (!value.isEmpty() && value.at(0).isLetter())
            focusSet.insert(value.at(0).toLower());
    }

    QStringList pool;
    for (const QString &chunk : m_chunks) {
        if (!allowed(chunk, alphabet))
            continue;
        if (!focusSet.isEmpty()) {
            bool found = false;
            for (QChar c : chunk) {
                if (focusSet.contains(c)) {
                    found = true;
                    break;
                }
            }
            if (!found)
                continue;
        }
        pool.append(chunk);
    }
    if (pool.isEmpty())
        return generate(count, focus, unlocked, seed);

    QRandomGenerator rng(seed ? seed : QRandomGenerator::global()->generate());
    QStringList out;
    out.reserve(count);
    for (int i = 0; i < count; ++i)
        out.append(pool.at(int(rng.bounded(pool.size()))));
    return out;
}

QChar WordList::weightedNext(const QString &prefix, const QSet<QChar> &unlocked, QRandomGenerator &rng) const
{
    const auto it = m_next.constFind(prefix);
    if (it == m_next.constEnd())
        return {};

    int total = 0;
    for (const auto &option : it.value()) {
        if (option.first != QLatin1Char('$') && !unlocked.isEmpty() && !unlocked.contains(option.first))
            continue;
        total += option.second;
    }
    if (total <= 0)
        return {};

    int pick = int(rng.bounded(total));
    for (const auto &option : it.value()) {
        if (option.first != QLatin1Char('$') && !unlocked.isEmpty() && !unlocked.contains(option.first))
            continue;
        if (pick < option.second)
            return option.first == QLatin1Char('$') ? QChar() : option.first;
        pick -= option.second;
    }
    return {};
}

QString WordList::pseudoWord(const QSet<QChar> &unlocked, QChar focus, QRandomGenerator &rng) const
{
    QChar first = focus;
    if (first.isNull())
        first = weightedNext(QStringLiteral("^^"), unlocked, rng);

    if (first.isNull()) {
        QStringList available;
        for (QChar c : unlocked)
            if (c.isLetter())
                available.append(QString(c));
        if (available.isEmpty())
            return QStringLiteral("the");
        first = available.at(int(rng.bounded(available.size()))).at(0);
    }

    QString word(first);
    while (word.size() < 9) {
        const QString prefix = word.size() >= 2 ? word.right(2) : QStringLiteral("^") + word;
        const QChar next = weightedNext(prefix, unlocked, rng);
        if (next.isNull())
            break;
        word.append(next);
        if (word.size() >= 4 && rng.bounded(100) < 18)
            break;
    }

    QStringList available;
    for (QChar c : unlocked)
        if (c.isLetter())
            available.append(QString(c));
    while (word.size() < 3 && !available.isEmpty())
        word.append(available.at(int(rng.bounded(available.size()))));
    return word;
}
