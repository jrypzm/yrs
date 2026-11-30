#include "trainer.h"

#include "wordlist.h"

#include <QVariantMap>
#include <algorithm>

namespace {
const QString kFrequencyOrder = QStringLiteral("etaoinshrdlucmfwypvbgkjqxz");
}

Trainer::Trainer(WordList *words, QObject *parent)
    : QObject(parent), m_words(words)
{
    reset();
}

QString Trainer::normalize(const QString &key)
{
    if (key.size() == 1 && key.at(0).isLetter())
        return QString(key.at(0).toLower());
    return key;
}

int Trainer::unlockTargetMs()
{
    // 40 WPM = 200 characters per minute = 300 ms per character.
    return 300;
}

void Trainer::reset()
{
    m_keys.clear();
    m_unlocked = QSet<QChar>{QLatin1Char('a'), QLatin1Char('s'), QLatin1Char('d'), QLatin1Char('f'),
                             QLatin1Char('j'), QLatin1Char('k'), QLatin1Char('l')};
    m_targetWpm = 80;
}

void Trainer::load(const QVariantList &totals)
{
    m_keys.clear();
    for (const QVariant &value : totals) {
        const QVariantMap map = value.toMap();
        const QString key = normalize(map.value(QStringLiteral("key")).toString());
        if (key.isEmpty())
            continue;
        KeyTotal total;
        total.key = key;
        total.hits = map.value(QStringLiteral("hits")).toInt();
        total.misses = map.value(QStringLiteral("misses")).toInt();
        total.samples = map.value(QStringLiteral("samples")).toInt();
        total.emaMs = map.value(QStringLiteral("emaMs")).toDouble();
        total.bestMs = map.value(QStringLiteral("bestMs")).toDouble();
        m_keys.insert(key, total);
    }
    updateUnlocks();
}

QVariantList Trainer::keyTotals() const
{
    const double median = medianEma();
    QVariantList out;
    for (auto it = m_keys.constBegin(); it != m_keys.constEnd(); ++it) {
        const KeyTotal &total = it.value();
        const bool letter = total.key.size() == 1 && total.key.at(0).isLetter();
        const double missRate = (total.hits + total.misses) > 0
                                    ? double(total.misses) / (total.hits + total.misses)
                                    : 0.0;
        double weakness = 0.0;
        if (letter && total.samples >= 2 && median > 0)
            weakness = total.emaMs / median + 3.0 * missRate;

        QVariantMap map;
        map.insert(QStringLiteral("key"), total.key);
        map.insert(QStringLiteral("hits"), total.hits);
        map.insert(QStringLiteral("misses"), total.misses);
        map.insert(QStringLiteral("samples"), total.samples);
        map.insert(QStringLiteral("emaMs"), total.emaMs);
        map.insert(QStringLiteral("bestMs"), total.bestMs);
        map.insert(QStringLiteral("confidence"),
                   total.emaMs > 0 ? unlockTargetMs() / total.emaMs : 0.0);
        map.insert(QStringLiteral("weakness"), weakness);
        out.append(map);
    }
    return out;
}

void Trainer::updateFromResult(const QVariantList &keyStats, double wpm)
{
    Q_UNUSED(wpm)
    for (const QVariant &value : keyStats) {
        const QVariantMap map = value.toMap();
        const QString key = normalize(map.value(QStringLiteral("key")).toString());
        if (key.isEmpty())
            continue;

        KeyTotal &total = m_keys[key];
        total.key = key;
        total.hits += map.value(QStringLiteral("hits")).toInt();
        total.misses += map.value(QStringLiteral("misses")).toInt();

        const double mean = map.value(QStringLiteral("meanMs")).toDouble();
        if (mean > 0) {
            if (total.emaMs <= 0)
                total.emaMs = mean;
            else
                total.emaMs = 0.1 * mean + 0.9 * total.emaMs;
            total.bestMs = total.bestMs <= 0 ? mean : qMin(total.bestMs, mean);
            ++total.samples;
        }
    }
    updateUnlocks();
}

void Trainer::updateUnlocks()
{
    if (m_unlocked.isEmpty()) {
        m_unlocked = QSet<QChar>{QLatin1Char('a'), QLatin1Char('s'), QLatin1Char('d'), QLatin1Char('f'),
                                 QLatin1Char('j'), QLatin1Char('k'), QLatin1Char('l')};
    }

    for (QChar c : m_unlocked) {
        if (!c.isLetter())
            continue;
        const auto it = m_keys.constFind(QString(c).toLower());
        if (it == m_keys.constEnd() || it->bestMs <= 0 || it->bestMs > unlockTargetMs())
            return;
    }

    for (QChar c : kFrequencyOrder) {
        if (!m_unlocked.contains(c)) {
            m_unlocked.insert(c);
            return;
        }
    }
}

double Trainer::medianEma() const
{
    QVector<double> values;
    for (auto it = m_keys.constBegin(); it != m_keys.constEnd(); ++it) {
        const KeyTotal &total = it.value();
        if (total.key.size() == 1 && total.key.at(0).isLetter() && total.samples >= 2 && total.emaMs > 0)
            values.append(total.emaMs);
    }
    if (values.isEmpty())
        return 0;
    std::sort(values.begin(), values.end());
    const int middle = values.size() / 2;
    if (values.size() % 2 == 1)
        return values.at(middle);
    return (values.at(middle - 1) + values.at(middle)) / 2.0;
}

QStringList Trainer::weakKeys(int count) const
{
    const double median = medianEma();
    if (median <= 0)
        return {};

    struct Scored {
        QString key;
        double score;
    };
    QVector<Scored> scored;
    for (auto it = m_keys.constBegin(); it != m_keys.constEnd(); ++it) {
        const KeyTotal &total = it.value();
        if (total.key.size() != 1 || !total.key.at(0).isLetter() || total.samples < 2)
            continue;
        const double missRate = (total.hits + total.misses) > 0
                                    ? double(total.misses) / (total.hits + total.misses)
                                    : 0.0;
        scored.append({total.key, total.emaMs / median + 3.0 * missRate});
    }
    std::sort(scored.begin(), scored.end(), [](const Scored &a, const Scored &b) {
        return a.score > b.score;
    });

    QStringList out;
    for (int i = 0; i < qMin(count, scored.size()); ++i)
        out.append(scored.at(i).key);
    return out;
}

QStringList Trainer::unlockedLetters() const
{
    QStringList out;
    for (QChar c : m_unlocked)
        out.append(QString(c));
    out.sort();
    return out;
}

void Trainer::unlockAll()
{
    for (QChar c : kFrequencyOrder)
        m_unlocked.insert(c);
}

double Trainer::confidence(const QString &key) const
{
    const auto it = m_keys.constFind(normalize(key));
    if (it == m_keys.constEnd() || it->emaMs <= 0)
        return 0;
    return unlockTargetMs() / it->emaMs;
}

QStringList Trainer::generateDrill(int count, const QStringList &focus, quint32 seed) const
{
    if (!m_words)
        return {};
    QStringList keys = focus;
    if (keys.isEmpty())
        keys = weakKeys(3);
    return m_words->generate(count, keys, {}, seed);
}

QStringList Trainer::generateChunks(int count, const QStringList &focus, quint32 seed) const
{
    if (!m_words)
        return {};
    QStringList keys = focus;
    if (keys.isEmpty())
        keys = weakKeys(3);
    return m_words->generateChunks(count, keys, {}, seed);
}
