#pragma once

#include <QHash>
#include <QObject>
#include <QSet>
#include <QStringList>
#include <QVariantList>

class WordList;

// Tracks per-key speed and error rate, decides which letters are learned, and
// picks the keys a drill should focus on. The model is intentionally small:
// an exponential moving average per key is enough to find real bottlenecks.
class Trainer : public QObject {
    Q_OBJECT

public:
    explicit Trainer(WordList *words, QObject *parent = nullptr);

    void load(const QVariantList &totals);
    QVariantList keyTotals() const;
    void updateFromResult(const QVariantList &keyStats, double wpm);
    void reset();
    void unlockAll();

    QStringList unlockedLetters() const;
    int unlockedCount() const { return m_unlocked.size(); }
    QStringList weakKeys(int count = 3) const;
    // Letters that were once fast but have slipped (ema well above their own
    // best) — the spaced-review queue. And how many letters are genuinely owned.
    QStringList rustyKeys(int count = 3) const;
    int masteredCount() const;
    QStringList generateDrill(int count, const QStringList &focus = {}, quint32 seed = 0) const;
    QStringList generateChunks(int count, const QStringList &focus = {}, quint32 seed = 0) const;

    double confidence(const QString &key) const;
    int targetWpm() const { return m_targetWpm; }
    void setTargetWpm(int wpm) { m_targetWpm = qBound(20, wpm, 200); }

private:
    struct KeyTotal {
        QString key;
        int hits = 0;
        int misses = 0;
        int samples = 0;
        double emaMs = 0;
        double bestMs = 0;
    };

    static QString normalize(const QString &key);
    static int unlockTargetMs();
    static int masteryFor(double emaMs, double missRate, int samples);
    void updateUnlocks();
    double medianEma() const;

    WordList *m_words = nullptr;
    QHash<QString, KeyTotal> m_keys;
    QSet<QChar> m_unlocked;
    int m_targetWpm = 80;
};
