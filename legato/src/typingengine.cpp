#include "typingengine.h"

#include "metrics.h"

#include <QVariantList>

namespace {
QString keyName(QChar key)
{
    if (key.isSpace())
        return QStringLiteral("space");
    if (key.isLetter())
        return QString(key.toLower());
    return QString(key);
}
} // namespace

TypingEngine::TypingEngine(QObject *parent)
    : QObject(parent)
{
}

void TypingEngine::setWords(const QStringList &words, const QString &mode, int durationSeconds)
{
    m_words = words;
    m_typed = QStringList();
    m_typed.resize(words.size());
    m_mode = mode;
    m_durationSeconds = durationSeconds;
    m_state = State::Idle;
    m_clock.invalidate();
    m_pausedTotal = 0;
    m_pauseStarted = 0;
    m_elapsedAtFinish = 0;
    m_lastKeyAt = -1;
    m_wordIndex = 0;
    m_charIndex = 0;
    m_totalKeystrokes = 0;
    m_correctKeystrokes = 0;
    m_totalThisSecond = 0;
    m_correctThisSecond = 0;
    m_errorsThisSecond = 0;
    m_lastSampleSecond = 0;
    m_pausedInvalid = false;
    m_wpmSamples.clear();
    m_errorSamples.clear();
    m_keySamples.clear();
    m_bigramSamples.clear();
    m_mistakes.clear();
    m_lastKey.clear();
    m_backspaces = 0;

    emit wordsChanged();
    emit stateChanged();
    emit changed();
}

void TypingEngine::start()
{
    if (m_state != State::Idle || m_words.isEmpty())
        return;
    m_clock.start();
    m_state = State::Running;
    m_lastKeyAt = -1;
    m_lastSampleSecond = 0;
    emit stateChanged();
    emit changed();
}

void TypingEngine::pause()
{
    if (m_state != State::Running)
        return;
    m_pauseStarted = m_clock.elapsed();
    m_pausedInvalid = true;
    m_state = State::Paused;
    m_lastKeyAt = -1;
    emit stateChanged();
    emit changed();
}

void TypingEngine::resume()
{
    if (m_state != State::Paused)
        return;
    m_pausedTotal += m_clock.elapsed() - m_pauseStarted;
    m_state = State::Running;
    m_lastKeyAt = -1;
    emit stateChanged();
    emit changed();
}

qint64 TypingEngine::elapsedMs() const
{
    switch (m_state) {
    case State::Idle:
        return 0;
    case State::Finished:
        return m_elapsedAtFinish;
    case State::Paused:
        return m_pauseStarted - m_pausedTotal;
    case State::Running:
        break;
    }
    return m_clock.elapsed() - m_pausedTotal;
}

qint64 TypingEngine::remainingMs() const
{
    if (m_durationSeconds <= 0)
        return 0;
    return qMax<qint64>(0, qint64(m_durationSeconds) * 1000 - elapsedMs());
}

int TypingEngine::correctChars() const
{
    if (m_words.isEmpty())
        return 0;

    int correct = 0;
    const int last = qMin(m_wordIndex, m_words.size() - 1);
    for (int i = 0; i <= last; ++i) {
        const QString &target = m_words.at(i);
        const QString &typed = m_typed.value(i);
        const int shared = qMin(target.size(), typed.size());
        for (int j = 0; j < shared; ++j)
            if (target.at(j) == typed.at(j))
                ++correct;
        if (i < m_wordIndex && typed == target)
            ++correct; // the space that separated this word
    }
    return correct;
}

double TypingEngine::liveWpm() const
{
    return Metrics::wpm(correctChars(), elapsedMs());
}

double TypingEngine::liveRawWpm() const
{
    return Metrics::rawWpm(m_totalKeystrokes, elapsedMs());
}

double TypingEngine::liveAccuracy() const
{
    return Metrics::accuracy(m_correctKeystrokes, m_totalKeystrokes);
}

double TypingEngine::finalWpm() const
{
    return Metrics::wpm(correctChars(), finalElapsedMs() > 0 ? finalElapsedMs() : elapsedMs());
}

double TypingEngine::finalRawWpm() const
{
    return Metrics::rawWpm(m_totalKeystrokes, finalElapsedMs() > 0 ? finalElapsedMs() : elapsedMs());
}

double TypingEngine::finalAccuracy() const
{
    return Metrics::accuracy(m_correctKeystrokes, m_totalKeystrokes);
}

double TypingEngine::finalConsistency() const
{
    return Metrics::consistency(m_wpmSamples);
}

QVector<TypingEngine::KeySample> TypingEngine::keySamples() const
{
    QVector<KeySample> out;
    for (auto it = m_keySamples.constBegin(); it != m_keySamples.constEnd(); ++it)
        out.append(it.value());
    return out;
}

void TypingEngine::recordKey(QChar key, qint64 now, bool hit)
{
    const QString name = keyName(key);
    KeySample &sample = m_keySamples[name];
    sample.key = name;

    qint64 delta = -1;
    if (m_lastKeyAt >= 0)
        delta = now - m_lastKeyAt;

    if (hit) {
        ++sample.hits;
        if (delta >= 40 && delta <= 3000) {
            sample.totalMs += delta;
            ++sample.timingSamples;
            if (sample.bestMs == 0 || delta < sample.bestMs)
                sample.bestMs = delta;

            if (!m_lastKey.isEmpty()) {
                const QString pair = m_lastKey + QLatin1Char('>') + name;
                KeySample &bigram = m_bigramSamples[pair];
                bigram.key = pair;
                ++bigram.hits;
                bigram.totalMs += delta;
                ++bigram.timingSamples;
                if (bigram.bestMs == 0 || delta < bigram.bestMs)
                    bigram.bestMs = delta;
            }
        }
    } else {
        ++sample.misses;
    }

    m_lastKeyAt = now;
    m_lastKey = name;
}

void TypingEngine::recordMistake(QChar expected, QChar typed)
{
    if (expected.isNull() || typed.isNull())
        return;
    const QString pair = keyName(expected) + QLatin1Char('>') + keyName(typed);
    ++m_mistakes[pair];
}

void TypingEngine::typeChar(const QString &text)
{
    if (m_state == State::Idle)
        start();
    if (m_state != State::Running || text.isEmpty())
        return;
    if (m_wordIndex >= m_words.size())
        return;

    const QString &target = m_words.at(m_wordIndex);
    if (target.isEmpty())
        return;

    const QChar expected = m_charIndex < target.size() ? target.at(m_charIndex) : QChar();
    const QChar typed = text.at(0);
    const bool correct = !expected.isNull() && typed == expected;
    const qint64 now = elapsedMs();

    if (!correct)
        recordMistake(expected, typed);

    // Stop-on-error: a wrong key is counted and logged, but the cursor will not
    // advance until the right key is pressed.
    if (!correct && m_stopOnError) {
        ++m_totalKeystrokes;
        ++m_totalThisSecond;
        ++m_errorsThisSecond;
        recordKey(expected.isNull() ? typed : expected, now, false);
        emit changed();
        return;
    }

    m_typed[m_wordIndex].append(typed);
    ++m_charIndex;
    ++m_totalKeystrokes;
    ++m_totalThisSecond;
    if (correct) {
        ++m_correctKeystrokes;
        ++m_correctThisSecond;
    } else {
        ++m_errorsThisSecond;
    }
    recordKey(expected.isNull() ? typed : expected, now, correct);

    if (m_mode == QStringLiteral("words") && m_wordIndex == m_words.size() - 1
        && m_charIndex >= target.size()) {
        finishInternal();
        return;
    }
    emit changed();
}

void TypingEngine::space()
{
    if (m_state == State::Idle) {
        start();
        return;
    }
    if (m_state != State::Running || m_wordIndex >= m_words.size())
        return;

    if (m_typed.at(m_wordIndex).isEmpty()) {
        m_lastKeyAt = -1;
        return;
    }

    const QString &target = m_words.at(m_wordIndex);
    const QString &typed = m_typed.at(m_wordIndex);
    const bool correct = typed == target;
    const qint64 now = elapsedMs();

    ++m_totalKeystrokes;
    ++m_totalThisSecond;
    if (correct) {
        ++m_correctKeystrokes;
        ++m_correctThisSecond;
    } else {
        ++m_errorsThisSecond;
    }
    recordKey(QLatin1Char(' '), now, correct);

    ++m_wordIndex;
    m_charIndex = 0;
    if (m_wordIndex >= m_words.size()) {
        finishInternal();
        return;
    }
    emit changed();
}

void TypingEngine::backspace()
{
    if (m_noBackspace)
        return;
    if (m_state != State::Running || m_wordIndex >= m_words.size())
        return;

    if (!m_typed.at(m_wordIndex).isEmpty()) {
        m_typed[m_wordIndex].chop(1);
        m_charIndex = m_typed.at(m_wordIndex).size();
        m_lastKeyAt = elapsedMs();
        ++m_backspaces;
        emit changed();
        return;
    }

    if (m_wordIndex > 0) {
        --m_wordIndex;
        m_charIndex = m_typed.at(m_wordIndex).size();
        m_lastKeyAt = elapsedMs();
        ++m_backspaces;
        emit changed();
    }
}

void TypingEngine::tick()
{
    if (m_state != State::Running)
        return;

    const qint64 second = elapsedMs() / 1000;
    while (m_lastSampleSecond < second) {
        m_wpmSamples.append(m_correctThisSecond * 12.0);
        m_errorSamples.append(m_errorsThisSecond);
        m_correctThisSecond = 0;
        m_totalThisSecond = 0;
        m_errorsThisSecond = 0;
        ++m_lastSampleSecond;
    }

    if (m_durationSeconds > 0 && elapsedMs() >= qint64(m_durationSeconds) * 1000)
        finishInternal();
}

void TypingEngine::finish()
{
    if (m_state == State::Running)
        finishInternal();
}

void TypingEngine::finishInternal()
{
    if (m_state == State::Finished)
        return;
    m_elapsedAtFinish = elapsedMs();
    m_state = State::Finished;
    emit stateChanged();
    emit finished();
    emit changed();
}

QVariantMap TypingEngine::resultMap() const
{
    QVariantList samples;
    for (double sample : m_wpmSamples)
        samples.append(sample);
    QVariantList errors;
    for (int sample : m_errorSamples)
        errors.append(sample);

    QVariantList keys;
    for (auto it = m_keySamples.constBegin(); it != m_keySamples.constEnd(); ++it) {
        const KeySample &sample = it.value();
        QVariantMap key;
        key.insert(QStringLiteral("key"), sample.key);
        key.insert(QStringLiteral("hits"), sample.hits);
        key.insert(QStringLiteral("misses"), sample.misses);
        key.insert(QStringLiteral("meanMs"), sample.meanMs());
        key.insert(QStringLiteral("bestMs"), double(sample.bestMs));
        key.insert(QStringLiteral("timingSamples"), sample.timingSamples);
        keys.append(key);
    }

    QVariantList mistakes;
    for (auto it = m_mistakes.constBegin(); it != m_mistakes.constEnd(); ++it) {
        const QStringList parts = it.key().split(QLatin1Char('>'));
        if (parts.size() != 2)
            continue;
        QVariantMap mistake;
        mistake.insert(QStringLiteral("expected"), parts.at(0));
        mistake.insert(QStringLiteral("typed"), parts.at(1));
        mistake.insert(QStringLiteral("count"), it.value());
        mistakes.append(mistake);
    }

    QVariantList bigrams;
    for (auto it = m_bigramSamples.constBegin(); it != m_bigramSamples.constEnd(); ++it) {
        const KeySample &sample = it.value();
        if (sample.timingSamples < 2)
            continue;
        const QStringList parts = sample.key.split(QLatin1Char('>'));
        if (parts.size() != 2)
            continue;
        QVariantMap bigram;
        bigram.insert(QStringLiteral("from"), parts.at(0));
        bigram.insert(QStringLiteral("to"), parts.at(1));
        bigram.insert(QStringLiteral("meanMs"), sample.meanMs());
        bigram.insert(QStringLiteral("samples"), sample.timingSamples);
        bigrams.append(bigram);
    }

    const qint64 elapsed = finalElapsedMs() > 0 ? finalElapsedMs() : elapsedMs();
    QVariantMap out;
    out.insert(QStringLiteral("wpm"), finalWpm());
    out.insert(QStringLiteral("rawWpm"), finalRawWpm());
    out.insert(QStringLiteral("accuracy"), finalAccuracy());
    out.insert(QStringLiteral("consistency"), finalConsistency());
    out.insert(QStringLiteral("durationMs"), double(elapsed));
    out.insert(QStringLiteral("duration"), elapsed / 1000.0);
    out.insert(QStringLiteral("mode"), m_mode);
    out.insert(QStringLiteral("durationSetting"), m_durationSeconds);
    out.insert(QStringLiteral("wordCount"), m_words.size());
    out.insert(QStringLiteral("correctChars"), correctChars());
    out.insert(QStringLiteral("totalChars"), m_totalKeystrokes);
    out.insert(QStringLiteral("errors"), m_totalKeystrokes - m_correctKeystrokes);
    out.insert(QStringLiteral("samples"), samples);
    out.insert(QStringLiteral("errorSamples"), errors);
    out.insert(QStringLiteral("keyStats"), keys);
    out.insert(QStringLiteral("mistakes"), mistakes);
    out.insert(QStringLiteral("bigrams"), bigrams);
    out.insert(QStringLiteral("backspaces"), m_backspaces);
    out.insert(QStringLiteral("valid"), !m_pausedInvalid);
    return out;
}
