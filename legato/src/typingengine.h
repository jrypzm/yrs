#pragma once

#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QStringList>
#include <QVariantMap>
#include <QVector>

// The test itself: target words, the user's typed text, timing, errors and
// per-second samples. It knows nothing about the database, the coach or QML.
class TypingEngine : public QObject {
    Q_OBJECT

public:
    enum class State { Idle, Running, Paused, Finished };
    Q_ENUM(State)

    struct KeySample {
        QString key;
        int hits = 0;
        int misses = 0;
        qint64 totalMs = 0;
        int timingSamples = 0;
        qint64 bestMs = 0;
        double meanMs() const { return timingSamples > 0 ? double(totalMs) / timingSamples : 0.0; }
    };

    explicit TypingEngine(QObject *parent = nullptr);

    void setWords(const QStringList &words, const QString &mode, int durationSeconds);
    // Optional, opt-in practice constraints. Persist across setWords so they
    // stay in force for a whole session once chosen; default off, so normal
    // tests behave exactly as before.
    void setStopOnError(bool on) { m_stopOnError = on; }
    void setNoBackspace(bool on) { m_noBackspace = on; }
    bool stopOnError() const { return m_stopOnError; }
    bool noBackspace() const { return m_noBackspace; }
    void start();
    void pause();
    void resume();
    void tick();
    void typeChar(const QString &text);
    void space();
    void backspace();
    void finish();

    State state() const { return m_state; }
    QString mode() const { return m_mode; }
    QStringList words() const { return m_words; }
    QStringList typedWords() const { return m_typed; }
    int currentWord() const { return m_wordIndex; }
    int currentChar() const { return m_charIndex; }
    int wordCount() const { return m_words.size(); }
    int durationSeconds() const { return m_durationSeconds; }
    qint64 elapsedMs() const;
    qint64 remainingMs() const;
    double liveWpm() const;
    double liveRawWpm() const;
    double liveAccuracy() const;
    int totalKeystrokes() const { return m_totalKeystrokes; }
    int correctKeystrokes() const { return m_correctKeystrokes; }
    int backspaces() const { return m_backspaces; }
    int correctChars() const;
    QVector<double> wpmSamples() const { return m_wpmSamples; }
    QVector<double> errorSamples() const { return m_errorSamples; }
    QVector<KeySample> keySamples() const;
    bool isValid() const { return !m_pausedInvalid; }
    double finalWpm() const;
    double finalRawWpm() const;
    double finalAccuracy() const;
    double finalConsistency() const;
    qint64 finalElapsedMs() const { return m_elapsedAtFinish; }
    QVariantMap resultMap() const;

signals:
    void changed();
    void wordsChanged();
    void stateChanged();
    void finished();

private:
    void recordKey(QChar key, qint64 now, bool hit);
    void recordMistake(QChar expected, QChar typed);
    void finishInternal();

    QStringList m_words;
    QStringList m_typed;
    QString m_mode;
    State m_state = State::Idle;
    QElapsedTimer m_clock;
    qint64 m_pausedTotal = 0;
    qint64 m_pauseStarted = 0;
    qint64 m_elapsedAtFinish = 0;
    qint64 m_lastKeyAt = -1;
    int m_wordIndex = 0;
    int m_charIndex = 0;
    int m_durationSeconds = 0;
    int m_totalKeystrokes = 0;
    int m_correctKeystrokes = 0;
    int m_totalThisSecond = 0;
    int m_correctThisSecond = 0;
    int m_errorsThisSecond = 0;
    int m_lastSampleSecond = 0;
    bool m_pausedInvalid = false;
    QVector<double> m_wpmSamples;
    QVector<double> m_errorSamples;
    QHash<QString, KeySample> m_keySamples;
    QHash<QString, KeySample> m_bigramSamples;
    QHash<QString, int> m_mistakes;
    QString m_lastKey;
    int m_backspaces = 0;
    bool m_stopOnError = false;
    bool m_noBackspace = false;
};
