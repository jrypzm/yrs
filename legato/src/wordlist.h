#pragma once

#include <QHash>
#include <QPair>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QVector>

class QRandomGenerator;

// Loads a frequency-ordered English word list and generates practice text.
// Real words are always preferred; a small trigram model supplies pronounceable
// fallback words when the unlocked alphabet is too small or a weak key is rare.
class WordList {
public:
    WordList() = default;
    explicit WordList(const QString &path) { load(path); }

    bool load(const QString &path);
    bool isLoaded() const { return !m_words.isEmpty(); }
    int size() const { return m_words.size(); }
    QSet<QChar> letters() const;

    QStringList generate(int count, const QStringList &focus = {}, const QSet<QChar> &unlocked = {},
                         quint32 seed = 0) const;
    QStringList generateChunks(int count, const QStringList &focus = {}, const QSet<QChar> &unlocked = {},
                               quint32 seed = 0) const;

private:
    static bool allowed(const QString &word, const QSet<QChar> &unlocked);
    static QChar focusLetter(const QStringList &focus);
    QChar weightedNext(const QString &prefix, const QSet<QChar> &unlocked, QRandomGenerator &rng) const;
    QString pseudoWord(const QSet<QChar> &unlocked, QChar focus, QRandomGenerator &rng) const;

    QStringList m_words;
    QHash<QString, QVector<QPair<QChar, int>>> m_next;
    QStringList m_chunks;
};
