#include "backend.h"

#include "coach.h"
#include "curriculum.h"
#include "diagnostics.h"
#include "statsstore.h"
#include "trainer.h"
#include "typingengine.h"
#include "wordlist.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTimer>
#include <QtMath>
#include <algorithm>

namespace {
QString labelFor(const QString &kind, const QString &mode, int durationSeconds, int words)
{
    if (kind == QStringLiteral("test"))
        return mode == QStringLiteral("time") ? QStringLiteral("time · %1s").arg(durationSeconds)
                                              : QStringLiteral("words · %1").arg(words);
    return QStringLiteral("%1 · %2s").arg(kind, QString::number(durationSeconds));
}
} // namespace

Backend::Backend(QObject *parent)
    : QObject(parent)
{
    m_words = new WordList();
    m_words->load(QStringLiteral(":/data/english.txt"));

    m_engine = new TypingEngine(this);
    m_trainer = new Trainer(m_words, this);
    m_store = new StatsStore({}, this);
    m_coachEngine = new Coach(this);
    m_curriculum = new Curriculum(m_words, this);
    m_diagnoser = new Diagnoser(this);

    m_mode = m_store->setting(QStringLiteral("mode"), QStringLiteral("time")).toString();
    m_duration = qBound(10, m_store->setting(QStringLiteral("duration"), 60).toInt(), 300);
    m_wordCount = qBound(10, m_store->setting(QStringLiteral("wordCount"), 25).toInt(), 200);
    m_dailyGoal = qBound(5, m_store->setting(QStringLiteral("dailyGoal"), 25).toInt(), 180);
    m_punctuation = m_store->setting(QStringLiteral("punctuation"), false).toBool();
    m_numbers = m_store->setting(QStringLiteral("numbers"), false).toBool();
    m_contentType = m_store->setting(QStringLiteral("contentType"), QString()).toString();
    if (m_contentType.isEmpty())
        m_contentType = m_numbers ? QStringLiteral("numbers")
                        : (m_punctuation ? QStringLiteral("punctuation") : QStringLiteral("text"));
    applyContentType();
    m_paceCaret = m_store->setting(QStringLiteral("paceCaret"), false).toBool();
    m_blindMode = m_store->setting(QStringLiteral("blindMode"), false).toBool();
    m_reduceMotion = m_store->setting(QStringLiteral("reduceMotion"), false).toBool();
    m_stopOnError = m_store->setting(QStringLiteral("stopOnError"), false).toBool();
    m_confidenceMode = m_store->setting(QStringLiteral("confidenceMode"), false).toBool();
    m_liveKeyboard = m_store->setting(QStringLiteral("liveKeyboard"), false).toBool();
    m_breakReminders = m_store->setting(QStringLiteral("breakReminders"), false).toBool();

    m_trainer->load(m_store->keyTotals());
    m_curriculum->load(m_store);
    m_diagnoser->load(m_store);
    applyEngineConstraints();

    connect(m_engine, &TypingEngine::changed, this, &Backend::refreshLive);
    connect(m_engine, &TypingEngine::finished, this, &Backend::handleFinished);

    m_tick = new QTimer(this);
    m_tick->setInterval(100);
    connect(m_tick, &QTimer::timeout, this, [this] {
        m_engine->tick();
        if (m_engine->state() == TypingEngine::State::Running) {
            refreshLive();
            // Opt-in break nudge after ~22 minutes of continuous typing.
            if (m_breakReminders) {
                m_activeTypingMs += 100;
                if (m_activeTypingMs >= 22 * 60 * 1000) {
                    m_activeTypingMs = 0;
                    notify(tr("You've been typing a while — rest your hands for a moment."));
                }
            }
        }
    });
    m_tick->start();

    refreshStats();
    prepareIdle();
}

Backend::~Backend()
{
    delete m_words;
    m_words = nullptr;
}

QObject *Backend::engineObject() const
{
    return m_engine;
}

QObject *Backend::curriculumObject() const
{
    return m_curriculum;
}

QObject *Backend::diagnoserObject() const
{
    return m_diagnoser;
}

QString Backend::status() const
{
    switch (m_engine->state()) {
    case TypingEngine::State::Idle:
        return QStringLiteral("idle");
    case TypingEngine::State::Running:
        return QStringLiteral("running");
    case TypingEngine::State::Paused:
        return QStringLiteral("paused");
    case TypingEngine::State::Finished:
        return QStringLiteral("finished");
    }
    return QStringLiteral("idle");
}

bool Backend::running() const
{
    return m_engine->state() == TypingEngine::State::Running;
}

double Backend::liveWpm() const
{
    return m_engine->liveWpm();
}

double Backend::liveRawWpm() const
{
    return m_engine->liveRawWpm();
}

double Backend::liveAccuracy() const
{
    return m_engine->liveAccuracy();
}

int Backend::remainingSeconds() const
{
    if (m_currentMode != QStringLiteral("time"))
        return 0;
    return int((m_engine->remainingMs() + 999) / 1000);
}

int Backend::elapsedSeconds() const
{
    return int(m_engine->elapsedMs() / 1000);
}

double Backend::progress() const
{
    if (m_currentMode == QStringLiteral("time")) {
        if (m_currentDuration <= 0)
            return 0.0;
        return qBound(0.0, m_engine->elapsedMs() / (m_currentDuration * 1000.0), 1.0);
    }
    if (m_currentWordCount <= 0)
        return 0.0;
    return qBound(0.0, double(m_engine->currentWord()) / m_currentWordCount, 1.0);
}

int Backend::wordIndex() const
{
    return m_engine->currentWord();
}

QVariantMap Backend::lessonLive() const
{
    if (m_testKind != QStringLiteral("lesson") || !m_curriculum->validIndex(m_currentLessonIndex))
        return {};

    const QVariantMap lesson = m_curriculum->lessonMap(m_currentLessonIndex);
    QVariantMap map;
    map.insert(QStringLiteral("active"), true);
    map.insert(QStringLiteral("index"), m_currentLessonIndex);
    map.insert(QStringLiteral("title"), lesson.value(QStringLiteral("title")));
    map.insert(QStringLiteral("subtitle"), lesson.value(QStringLiteral("subtitle")));
    map.insert(QStringLiteral("passText"), lesson.value(QStringLiteral("passText")));
    map.insert(QStringLiteral("passAccuracy"), lesson.value(QStringLiteral("passAccuracy")));
    map.insert(QStringLiteral("passWpm"), lesson.value(QStringLiteral("passWpm")));
    map.insert(QStringLiteral("aimWpm"), lesson.value(QStringLiteral("aimWpm")));
    map.insert(QStringLiteral("status"), lesson.value(QStringLiteral("status")));

    QString expected;
    const QStringList words = m_engine->words();
    const int word = m_engine->currentWord();
    if (m_engine->state() != TypingEngine::State::Finished && word >= 0 && word < words.size()) {
        const QString target = words.at(word);
        const int at = m_engine->currentChar();
        expected = at < target.size() ? QString(target.at(at)) : QStringLiteral(" ");
    }
    map.insert(QStringLiteral("expected"), expected.isEmpty() ? QString() : expected);

    const QVariantMap hint = m_curriculum->fingerHint(expected);
    for (auto it = hint.constBegin(); it != hint.constEnd(); ++it)
        map.insert(it.key(), it.value());
    map.insert(QStringLiteral("finger"), hint.value(QStringLiteral("finger")));
    map.insert(QStringLiteral("fingerName"), hint.value(QStringLiteral("fingerName")));
    map.insert(QStringLiteral("shift"), hint.value(QStringLiteral("shift")).toBool());
    return map;
}

QVariantMap Backend::diagnosis() const
{
    return m_diagnoser->profile();
}

QVariantList Backend::diagnoses() const
{
    return m_diagnoser->diagnoses();
}

QVariantMap Backend::prescription() const
{
    return m_diagnoser->prescription();
}

QVariantMap Backend::diagnosticState() const
{
    return m_diagnoser->diagnostic();
}

QVariantMap Backend::recommendation() const
{
    return m_coach.value(QStringLiteral("recommendation")).toMap();
}

QVariantList Backend::plan() const
{
    return m_coach.value(QStringLiteral("plan")).toList();
}

QString Backend::storagePath() const
{
    return m_store->path();
}

void Backend::setMode(const QString &mode)
{
    if (mode != QStringLiteral("time") && mode != QStringLiteral("words"))
        return;
    if (m_mode == mode)
        return;
    m_mode = mode;
    saveSettings();
    if (m_screen == QStringLiteral("test") && !running())
        prepareIdle();
    emit settingsChanged();
    emit modeLabelChanged();
}

void Backend::setDuration(int seconds)
{
    seconds = qBound(10, seconds, 300);
    if (m_duration == seconds)
        return;
    m_duration = seconds;
    saveSettings();
    if (m_screen == QStringLiteral("test") && !running() && m_testKind == QStringLiteral("test"))
        prepareIdle();
    emit settingsChanged();
    emit modeLabelChanged();
}

void Backend::setWordCount(int count)
{
    count = qBound(10, count, 200);
    if (m_wordCount == count)
        return;
    m_wordCount = count;
    saveSettings();
    if (m_screen == QStringLiteral("test") && !running() && m_testKind == QStringLiteral("test"))
        prepareIdle();
    emit settingsChanged();
    emit modeLabelChanged();
}

void Backend::setDailyGoal(int minutes)
{
    minutes = qBound(5, minutes, 180);
    if (m_dailyGoal == minutes)
        return;
    m_dailyGoal = minutes;
    saveSettings();
    refreshStats();
    emit settingsChanged();
}

void Backend::applyContentType()
{
    m_punctuation = m_contentType == QStringLiteral("punctuation");
    m_numbers = m_contentType == QStringLiteral("numbers");
    m_symbols = m_contentType == QStringLiteral("symbols");
}

void Backend::setContentType(const QString &type)
{
    static const QStringList allowed = {QStringLiteral("text"), QStringLiteral("punctuation"),
        QStringLiteral("numbers"), QStringLiteral("symbols"), QStringLiteral("code")};
    const QString t = allowed.contains(type) ? type : QStringLiteral("text");
    if (m_contentType == t)
        return;
    m_contentType = t;
    applyContentType();
    saveSettings();
    if (m_screen == QStringLiteral("test") && !running() && m_testKind == QStringLiteral("test"))
        prepareIdle();
    emit settingsChanged();
    emit modeLabelChanged();
}

// Kept for compatibility: both just pick the matching content type.
void Backend::setPunctuation(bool enabled)
{
    setContentType(enabled ? QStringLiteral("punctuation") : QStringLiteral("text"));
}

void Backend::setNumbers(bool enabled)
{
    setContentType(enabled ? QStringLiteral("numbers") : QStringLiteral("text"));
}

void Backend::setPaceCaret(bool enabled)
{
    if (m_paceCaret == enabled)
        return;
    m_paceCaret = enabled;
    saveSettings();
    emit settingsChanged();
    emit coachChanged();
}

void Backend::setBlindMode(bool enabled)
{
    if (m_blindMode == enabled)
        return;
    m_blindMode = enabled;
    saveSettings();
    emit settingsChanged();
}

void Backend::setReduceMotion(bool enabled)
{
    if (m_reduceMotion == enabled)
        return;
    m_reduceMotion = enabled;
    saveSettings();
    emit settingsChanged();
}

void Backend::setStopOnError(bool enabled)
{
    if (m_stopOnError == enabled)
        return;
    m_stopOnError = enabled;
    applyEngineConstraints();
    saveSettings();
    emit settingsChanged();
}

void Backend::setConfidenceMode(bool enabled)
{
    if (m_confidenceMode == enabled)
        return;
    m_confidenceMode = enabled;
    applyEngineConstraints();
    saveSettings();
    emit settingsChanged();
}

void Backend::setLiveKeyboard(bool enabled)
{
    if (m_liveKeyboard == enabled)
        return;
    m_liveKeyboard = enabled;
    saveSettings();
    emit settingsChanged();
}

void Backend::setBreakReminders(bool enabled)
{
    if (m_breakReminders == enabled)
        return;
    m_breakReminders = enabled;
    m_activeTypingMs = 0;
    saveSettings();
    emit settingsChanged();
}

void Backend::applyEngineConstraints()
{
    if (!m_engine)
        return;
    m_engine->setStopOnError(m_stopOnError);
    m_engine->setNoBackspace(m_confidenceMode);
}

QString Backend::expectedKey() const
{
    if (!running())
        return QString();
    const QStringList w = m_engine->words();
    const int wi = m_engine->currentWord();
    if (wi < 0 || wi >= w.size())
        return QString();
    const QString target = w.at(wi);
    const int ci = m_engine->currentChar();
    if (ci < target.size())
        return QString(target.at(ci));
    return QStringLiteral(" "); // the next key is the word's separating space
}

int Backend::paceWpm() const
{
    if (!m_paceCaret)
        return 0;
    // Chase a target a touch above the recent average, bounded to a sane band.
    const double avg = m_summary.value(QStringLiteral("avgWpm")).toDouble();
    const double best = m_summary.value(QStringLiteral("bestWpm")).toDouble();
    const double base = qMax(avg * 1.05, best * 0.95);
    return qBound(30, int(qRound(base > 0 ? base : 50.0)), 170);
}

// ---- Extra practice modes (opt-in; they never change the normal flow) ------

void Backend::beginCustom(const QString &kind, const QString &label, const QStringList &words,
                          const QString &mode, int durationSeconds)
{
    if (words.isEmpty())
        return;
    m_customWords = words;
    m_currentMode = mode;
    m_currentDuration = durationSeconds;
    m_currentWordCount = mode == QStringLiteral("words") ? words.size() : 0;
    m_currentLessonIndex = -1;
    m_currentDiagnosticStep = -1;
    m_drillKeys.clear();
    m_testKind = kind;
    m_modeKey = kind + QLatin1Char(':') + QString::number(durationSeconds);
    m_modeLabel = label;
    m_wasRunningBeforeMenu = false;
    applyEngineConstraints();
    m_engine->setWords(words, mode, mode == QStringLiteral("time") ? durationSeconds : 0);
    emit modeLabelChanged();
    refreshLive();
    setScreen(QStringLiteral("test"));
}

void Backend::startCustomText(const QString &text)
{
    QStringList tokens = text.split(QRegularExpression(QStringLiteral("\\s+")), Qt::SkipEmptyParts);
    if (tokens.isEmpty())
        return;
    if (tokens.size() > 400)
        tokens = tokens.mid(0, 400);
    beginCustom(QStringLiteral("custom"), QStringLiteral("custom · %1 words").arg(tokens.size()),
                tokens, QStringLiteral("words"), 0);
}

void Backend::startQuote()
{
    static const QStringList quotes = {
        QStringLiteral("The only way to do great work is to love what you do."),
        QStringLiteral("Simplicity is the ultimate sophistication."),
        QStringLiteral("What we think, we become; the mind is everything."),
        QStringLiteral("It always seems impossible until it is done."),
        QStringLiteral("The best way to predict the future is to invent it."),
        QStringLiteral("Quality is not an act, it is a habit; we are what we repeatedly do."),
        QStringLiteral("Speed is a by-product of flow, not of force; let the hands move quietly."),
        QStringLiteral("First learn the rules so you know how to break them properly."),
        QStringLiteral("The journey of a thousand miles begins with a single step."),
        QStringLiteral("Make it work, make it right, then make it fast, in that order."),
    };
    const QString quote = quotes.at(int(QRandomGenerator::global()->bounded(quotes.size())));
    const QStringList tokens = quote.split(QLatin1Char(' '), Qt::SkipEmptyParts);
    beginCustom(QStringLiteral("quote"), QStringLiteral("quote"), tokens, QStringLiteral("words"), 0);
}

void Backend::startZen()
{
    // No clock, no fail: a long buffer of real words typed at your own pace.
    const QStringList words = m_words->generate(400, {}, {}, QRandomGenerator::global()->generate());
    beginCustom(QStringLiteral("zen"), QStringLiteral("zen · no timer"), words, QStringLiteral("time"), 0);
}

QStringList Backend::codeWords(int count, quint32 seed) const
{
    static const QStringList tokens = {
        QStringLiteral("const"), QStringLiteral("let"), QStringLiteral("func(x)"), QStringLiteral("=>"),
        QStringLiteral("{}"), QStringLiteral("[];"), QStringLiteral("return"), QStringLiteral("if(a)"),
        QStringLiteral("else"), QStringLiteral("for(i=0;"), QStringLiteral("i<n;"), QStringLiteral("i++)"),
        QStringLiteral("obj.key"), QStringLiteral("==="), QStringLiteral("!="), QStringLiteral("&&"),
        QStringLiteral("||"), QStringLiteral("a[b]"), QStringLiteral("\"str\""), QStringLiteral("x*2+1"),
        QStringLiteral("map()"), QStringLiteral("void"), QStringLiteral("int"), QStringLiteral("bool"),
        QStringLiteral("self."), QStringLiteral("#include"), QStringLiteral("<T>"), QStringLiteral("->next"),
    };
    QRandomGenerator rng(seed ? seed : QRandomGenerator::global()->generate());
    QStringList out;
    out.reserve(count);
    for (int i = 0; i < count; ++i)
        out.append(tokens.at(int(rng.bounded(tokens.size()))));
    return out;
}

void Backend::startCodeDrill()
{
    // Code is now a content type, so it respects the current time / words mode.
    setContentType(QStringLiteral("code"));
    newTest();
}

void Backend::endRun()
{
    if (running())
        m_engine->finish();
    refreshLive();
}

void Backend::retryMistakes()
{
    // Build a focused drill out of the keys you just missed.
    QStringList missed;
    const QVariantList keyStats = m_result.value(QStringLiteral("keyStats")).toList();
    QVector<QPair<int, QString>> ranked;
    for (const QVariant &value : keyStats) {
        const QVariantMap map = value.toMap();
        const int misses = map.value(QStringLiteral("misses")).toInt();
        const QString key = map.value(QStringLiteral("key")).toString();
        if (misses > 0 && key.size() == 1 && key.at(0).isLetter())
            ranked.append({misses, key});
    }
    std::sort(ranked.begin(), ranked.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    for (int i = 0; i < ranked.size() && i < 4; ++i)
        missed.append(ranked.at(i).second);
    if (missed.isEmpty())
        missed = m_trainer->weakKeys(3);
    if (missed.isEmpty())
        missed = QStringList{QStringLiteral("f"), QStringLiteral("j")};
    const QStringList words = m_trainer->generateDrill(60, missed, QRandomGenerator::global()->generate());
    m_drillKeys = missed;
    beginCustom(QStringLiteral("drill"), QStringLiteral("retry · your misses"),
                decorate(words), QStringLiteral("time"), 30);
}

void Backend::newTest()
{
    m_drillKeys.clear();
    prepareIdle();
    setScreen(QStringLiteral("test"));
}

void Backend::restart()
{
    if (m_testKind == QStringLiteral("lesson") && m_curriculum->validIndex(m_currentLessonIndex)) {
        startLesson(m_currentLessonIndex);
        return;
    }
    if (m_testKind == QStringLiteral("diagnostic") && m_currentDiagnosticStep >= 0) {
        startDiagnosticStep(m_currentDiagnosticStep);
        return;
    }
    // Custom / quote / zen / code runs replay their exact text, not fresh words.
    if (!m_customWords.isEmpty()
        && (m_testKind == QStringLiteral("custom") || m_testKind == QStringLiteral("quote")
            || m_testKind == QStringLiteral("zen") || m_testKind == QStringLiteral("code")
            || m_modeKey.startsWith(QStringLiteral("drill:")))) {
        applyEngineConstraints();
        m_engine->setWords(m_customWords, m_currentMode,
                           m_currentMode == QStringLiteral("time") ? m_currentDuration : 0);
        refreshLive();
        setScreen(QStringLiteral("test"));
        return;
    }
    beginTest(m_testKind, m_currentMode, m_currentDuration, m_currentWordCount, m_drillKeys,
              m_testKind == QStringLiteral("chunks"));
    setScreen(QStringLiteral("test"));
}

void Backend::typeChar(const QString &text)
{
    m_engine->typeChar(text);
    refreshLive();
}

void Backend::space()
{
    m_engine->space();
    refreshLive();
}

void Backend::backspace()
{
    m_engine->backspace();
    refreshLive();
}

void Backend::finish()
{
    m_engine->finish();
    refreshLive();
}

void Backend::showTest()
{
    prepareIdle();
    setScreen(QStringLiteral("test"));
}

void Backend::showResults()
{
    if (m_result.isEmpty()) {
        setScreen(QStringLiteral("test"));
        return;
    }
    setScreen(QStringLiteral("results"));
}

void Backend::showProgress()
{
    refreshStats();
    setScreen(QStringLiteral("progress"));
}

void Backend::showCoach()
{
    refreshStats();
    if (m_curriculum->selectedIndex() < 0) {
        m_curriculum->selectRecommended();
        if (m_curriculum->selectedIndex() < 0 && m_curriculum->totalLessons() > 0)
            m_curriculum->selectLesson(m_curriculum->totalLessons() - 1);
    }
    setCoachTab(0);
    setScreen(QStringLiteral("coach"));
}

void Backend::showDiagnosis()
{
    refreshStats();
    setCoachTab(1);
    setScreen(QStringLiteral("coach"));
}

void Backend::setCoachTab(int tab)
{
    tab = qBound(0, tab, 1);
    if (m_coachTab == tab)
        return;
    m_coachTab = tab;
    emit coachTabChanged();
}


void Backend::startLesson(int index)
{
    if (!m_curriculum->validIndex(index))
        return;
    if (!m_curriculum->isUnlocked(index)) {
        notify(tr("Pass the previous lesson to unlock this one."));
        showCoach();
        return;
    }

    const Curriculum::Lesson &lesson = m_curriculum->lessonAt(index);
    QStringList focus = lesson.adaptive ? m_trainer->weakKeys(3) : lesson.keys;
    if (focus.isEmpty())
        focus = m_trainer->weakKeys(3);
    focus.removeAll(QStringLiteral("shift"));

    const int count = qMax(40, lesson.drillSeconds * 4 + 30);
    const QStringList words = m_curriculum->buildDrill(
        index, count, focus, QRandomGenerator::global()->generate());

    beginTest(QStringLiteral("lesson"), QStringLiteral("time"), lesson.drillSeconds, 0, focus,
              lesson.chunks);
    m_currentLessonIndex = index;
    m_testKind = QStringLiteral("lesson");
    m_modeKey = QStringLiteral("lesson:") + lesson.id;
    m_modeLabel = lesson.title + QStringLiteral(" · ") + QString::number(lesson.drillSeconds)
        + QStringLiteral("s");

    // Curriculum drills own their text: literal lessons contain capitals and
    // punctuation that the generic decorator would otherwise rewrite.
    m_engine->setWords(words, QStringLiteral("time"), lesson.drillSeconds);
    m_curriculum->selectLesson(index);
    emit modeLabelChanged();
    refreshLive();
    setScreen(QStringLiteral("test"));
}

void Backend::nextLesson()
{
    if (!m_curriculum->validIndex(m_currentLessonIndex)) {
        m_curriculum->selectRecommended();
        const int index = m_curriculum->selectedIndex();
        if (m_curriculum->validIndex(index) && m_curriculum->isUnlocked(index))
            startLesson(index);
        else
            showCoach();
        return;
    }

    const int next = m_curriculum->nextLessonIndex(m_currentLessonIndex);
    if (next >= 0) {
        startLesson(next);
        return;
    }
    showCoach();
}

void Backend::continueFromResults()
{
    const QString kind = m_result.value(QStringLiteral("testKind")).toString();
    if (kind == QStringLiteral("diagnostic")) {
        const QVariantMap state = m_diagnoser->diagnostic();
        if (!state.value(QStringLiteral("done")).toBool()) {
            startDiagnosticStep(state.value(QStringLiteral("step")).toInt());
            return;
        }
        showCoach();
        return;
    }
    if (kind == QStringLiteral("lesson")) {
        const bool passed = m_result.value(QStringLiteral("lessonPassed")).toBool();
        if (passed) {
            const int next = m_curriculum->nextLessonIndex(m_currentLessonIndex);
            if (next >= 0) {
                startLesson(next);
                return;
            }
        }
        showCoach();
        return;
    }
    applyRecommendation();
}

void Backend::startDiagnostic()
{
    const QVariantMap state = m_diagnoser->diagnostic();
    if (!state.value(QStringLiteral("started")).toBool()
            || state.value(QStringLiteral("done")).toBool())
        m_diagnoser->beginDiagnostic();
    startDiagnosticStep(state.value(QStringLiteral("done")).toBool()
                            ? 0
                            : state.value(QStringLiteral("step")).toInt());
}

void Backend::startDiagnosticStep(int step)
{
    const QVariantMap state = m_diagnoser->diagnostic();
    const int total = qMax(1, state.value(QStringLiteral("total")).toInt());
    if (step < 0 || step >= total) {
        showCoach();
        return;
    }

    const int seconds = m_diagnoser->diagnosticSeconds(step);
    const int count = qMax(60, seconds * 4 + 40);
    const QStringList words = m_diagnoser->diagnosticWords(
        step, m_words, count, QRandomGenerator::global()->generate());

    beginTest(QStringLiteral("diagnostic"), QStringLiteral("time"), seconds, 0, {}, false);
    m_currentDiagnosticStep = step;
    m_testKind = QStringLiteral("diagnostic");
    m_modeKey = QStringLiteral("diagnostic:");
    m_modeKey += QString::number(step);
    m_modeLabel = QStringLiteral("Diagnostic ") + QString::number(step + 1) + QStringLiteral("/")
        + QString::number(total) + QStringLiteral(" · ") + m_diagnoser->diagnosticTitle(step);
    m_engine->setWords(words, QStringLiteral("time"), seconds);

    emit modeLabelChanged();
    refreshLive();
    setScreen(QStringLiteral("test"));
}

void Backend::startPrescription()
{
    const QVariantMap plan = m_diagnoser->prescription();
    if (plan.value(QStringLiteral("kind")).toString() == QStringLiteral("diagnostic")) {
        startDiagnostic();
        return;
    }

    const int index = m_curriculum->indexOfId(plan.value(QStringLiteral("lessonId")).toString());
    if (index >= 0 && m_curriculum->isUnlocked(index)) {
        startLesson(index);
        return;
    }

    startDrill(plan.value(QStringLiteral("keys")).toStringList(),
               qMax(15, plan.value(QStringLiteral("seconds")).toInt()), false);
}

void Backend::startDiagnosis(int index)
{
    const QVariantList list = m_diagnoser->diagnoses();
    if (index < 0 || index >= list.size())
        return;
    const QVariantMap item = list.at(index).toMap();
    if (item.value(QStringLiteral("kind")).toString() == QStringLiteral("diagnostic")) {
        startDiagnostic();
        return;
    }

    const int lesson = m_curriculum->indexOfId(item.value(QStringLiteral("lessonId")).toString());
    if (lesson >= 0 && m_curriculum->isUnlocked(lesson)) {
        startLesson(lesson);
        return;
    }
    startDrill(item.value(QStringLiteral("keys")).toStringList(), 40, false);
}

void Backend::applyRecommendation()
{
    const QVariantMap rec = recommendation();
    startAction(rec.value(QStringLiteral("action")).toString(),
                rec.value(QStringLiteral("keys")).toStringList());
}

void Backend::startAction(const QString &action, const QStringList &keys)
{
    if (action == QStringLiteral("review")) {
        showProgress();
        return;
    }
    if (action == QStringLiteral("progress")) {
        showProgress();
        return;
    }

    QStringList focus = keys;
    if (focus.isEmpty() && (action == QStringLiteral("drill") || action == QStringLiteral("warmup")))
        focus = m_trainer->weakKeys(3);
    if (focus.isEmpty() && (action == QStringLiteral("drill") || action == QStringLiteral("warmup")))
        focus = QStringList{"a", "s", "d", "f", "j", "k", "l"};

    m_drillKeys = focus;

    if (action == QStringLiteral("drill") || action == QStringLiteral("warmup")) {
        beginTest(QStringLiteral("drill"), QStringLiteral("time"), 30, 0, focus, false);
    } else if (action == QStringLiteral("chunks")) {
        beginTest(QStringLiteral("chunks"), QStringLiteral("time"), 30, 0, focus, true);
    } else if (action == QStringLiteral("accuracy")) {
        beginTest(QStringLiteral("accuracy"), QStringLiteral("time"), 30, 0, {}, false);
    } else if (action == QStringLiteral("burst")) {
        beginTest(QStringLiteral("burst"), QStringLiteral("time"), 15, 0, {}, false);
    } else if (action == QStringLiteral("endurance")) {
        beginTest(QStringLiteral("endurance"), QStringLiteral("time"), 120, 0, {}, false);
    } else {
        // baseline, test60 and anything unknown all mean a clean 60-second test.
        beginTest(QStringLiteral("test"), QStringLiteral("time"), 60, 0, {}, false);
    }
    setScreen(QStringLiteral("test"));
}

void Backend::startDrill(const QStringList &keys, int seconds, bool chunks)
{
    QStringList focus = keys;
    if (focus.isEmpty())
        focus = m_trainer->weakKeys(3);
    m_drillKeys = focus;
    beginTest(chunks ? QStringLiteral("chunks") : QStringLiteral("drill"), QStringLiteral("time"),
              qBound(10, seconds, 300), 0, focus, chunks);
    setScreen(QStringLiteral("test"));
}

void Backend::startPlanBlock(int index)
{
    const QVariantList items = plan();
    if (index < 0 || index >= items.size())
        return;
    const QVariantMap item = items.at(index).toMap();
    startAction(item.value(QStringLiteral("action")).toString());
}

void Backend::pauseForMenu()
{
    if (m_engine->state() == TypingEngine::State::Running) {
        m_wasRunningBeforeMenu = true;
        m_engine->pause();
        refreshLive();
    }
}

void Backend::resumeFromMenu()
{
    if (m_wasRunningBeforeMenu && m_engine->state() == TypingEngine::State::Paused) {
        m_engine->resume();
        refreshLive();
    }
    m_wasRunningBeforeMenu = false;
}

bool Backend::exportData()
{
    QJsonObject root;
    root.insert(QStringLiteral("app"), QStringLiteral("legato"));
    root.insert(QStringLiteral("exportedAt"), QDateTime::currentDateTime().toString(Qt::ISODate));
    root.insert(QStringLiteral("summary"), QJsonObject::fromVariantMap(m_summary));
    root.insert(QStringLiteral("tests"), QJsonArray::fromVariantList(m_store->allTests()));
    root.insert(QStringLiteral("keyTotals"), QJsonArray::fromVariantList(m_store->keyTotals()));

    QJsonObject settings;
    settings.insert(QStringLiteral("mode"), m_mode);
    settings.insert(QStringLiteral("duration"), m_duration);
    settings.insert(QStringLiteral("wordCount"), m_wordCount);
    settings.insert(QStringLiteral("dailyGoal"), m_dailyGoal);
    settings.insert(QStringLiteral("punctuation"), m_punctuation);
    settings.insert(QStringLiteral("contentType"), m_contentType);
    settings.insert(QStringLiteral("numbers"), m_numbers);
    settings.insert(QStringLiteral("paceCaret"), m_paceCaret);
    settings.insert(QStringLiteral("blindMode"), m_blindMode);
    settings.insert(QStringLiteral("reduceMotion"), m_reduceMotion);
    settings.insert(QStringLiteral("stopOnError"), m_stopOnError);
    settings.insert(QStringLiteral("confidenceMode"), m_confidenceMode);
    settings.insert(QStringLiteral("liveKeyboard"), m_liveKeyboard);
    settings.insert(QStringLiteral("breakReminders"), m_breakReminders);
    root.insert(QStringLiteral("settings"), settings);

    const QString directory = QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation);
    QDir().mkpath(directory);
    const QString path = directory + QStringLiteral("/legato-")
        + QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd-HHmmss")) + QStringLiteral(".json");

    QFile file(path);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        notify(tr("Could not write the export."));
        return false;
    }
    file.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
    file.close();
    notify(tr("Exported to %1").arg(path));
    return true;
}

void Backend::resetProgress()
{
    m_store->clearHistory();
    m_trainer->reset();
    m_curriculum->reset(m_store);
    m_diagnoser->reset(m_store);
    m_result.clear();
    m_insights.clear();
    m_drillKeys.clear();
    refreshStats();
    prepareIdle();
    setScreen(QStringLiteral("test"));
    notify(tr("History cleared. A clean slate."));
}

void Backend::notify(const QString &message)
{
    m_toast = message;
    emit toastChanged();
}

void Backend::prepareIdle()
{
    beginTest(QStringLiteral("test"), m_mode, m_duration, m_wordCount, {}, false);
}

void Backend::beginTest(const QString &kind, const QString &mode, int durationSeconds, int words,
                        const QStringList &focusKeys, bool chunks)
{
    m_currentWordCount = mode == QStringLiteral("words") ? qMax(1, words) : 0;
    m_currentDuration = durationSeconds;
    m_currentMode = mode;
    m_drillKeys = focusKeys;
    m_currentLessonIndex = -1;
    m_currentDiagnosticStep = -1;
    m_customWords.clear(); // a generated run is not a replayable custom one

    const int count = mode == QStringLiteral("words") ? m_currentWordCount
                                                      : qMax(60, durationSeconds * 4 + 40);
    const QStringList generated = buildWords(kind, mode, durationSeconds, count, focusKeys, chunks, 0);

    m_testKind = kind;
    m_modeKey = modeKeyFor(kind, mode, durationSeconds, m_currentWordCount);
    m_modeLabel = labelFor(kind, mode, durationSeconds, m_currentWordCount);
    m_wasRunningBeforeMenu = false;

    applyEngineConstraints();
    m_engine->setWords(generated, mode, mode == QStringLiteral("time") ? durationSeconds : 0);
    emit modeLabelChanged();
    refreshLive();
}

QStringList Backend::buildWords(const QString &kind, const QString &mode, int durationSeconds, int count,
                                const QStringList &focusKeys, bool chunks, quint32 seed) const
{
    Q_UNUSED(durationSeconds)
    Q_UNUSED(mode)
    if (m_contentType == QStringLiteral("code") && kind == QStringLiteral("test"))
        return codeWords(count, seed);
    QStringList words;
    if (chunks)
        words = m_trainer->generateChunks(count, focusKeys, seed);
    else if (kind == QStringLiteral("drill"))
        words = m_trainer->generateDrill(count, focusKeys, seed);
    else
        words = m_words->generate(count, {}, {}, seed);
    return decorate(words);
}

QStringList Backend::decorate(const QStringList &words) const
{
    if (!m_punctuation && !m_numbers && !m_symbols)
        return words;

    static const QString syms = QStringLiteral("!@#$%^&*()_+-=[]{};:/<>");
    QRandomGenerator rng(QRandomGenerator::global()->generate());
    QStringList out;
    out.reserve(words.size());
    bool capitalizeNext = true;

    for (int i = 0; i < words.size(); ++i) {
        QString word = words.at(i);

        if (m_numbers && i > 0 && i % 13 == 0) {
            out.append(QString::number(rng.bounded(1, 10000)));
            capitalizeNext = true;
            continue;
        }

        if (m_symbols && i > 0 && i % 6 == 0) {
            QString tok;
            const int len = 1 + int(rng.bounded(3));
            for (int k = 0; k < len; ++k)
                tok += syms.at(int(rng.bounded(syms.size())));
            out.append(tok);
            continue;
        }

        if (m_symbols) {
            const int roll = int(rng.bounded(100));
            if (roll < 24)
                word += syms.at(int(rng.bounded(syms.size())));
            else if (roll < 32)
                word = syms.at(int(rng.bounded(syms.size()))) + word;
        }

        if (m_punctuation) {
            if (capitalizeNext && !word.isEmpty()) {
                word[0] = word.at(0).toUpper();
                capitalizeNext = false;
            }
            const int roll = int(rng.bounded(100));
            if (roll < 8) {
                word += QLatin1Char('.');
                capitalizeNext = true;
            } else if (roll < 14) {
                word += QLatin1Char(',');
            } else if (roll < 17) {
                word += QLatin1Char('?');
                capitalizeNext = true;
            } else if (roll < 19) {
                word += QLatin1Char('!');
                capitalizeNext = true;
            } else if (roll < 21) {
                word += QLatin1Char(';');
            } else if (roll < 22) {
                word = QLatin1Char('"') + word + QLatin1Char('"');
            }
        }
        out.append(word);
    }
    return out;
}

QString Backend::modeKeyFor(const QString &kind, const QString &mode, int durationSeconds, int words) const
{
    if (kind == QStringLiteral("test")) {
        return mode == QStringLiteral("time") ? QStringLiteral("time:%1").arg(durationSeconds)
                                              : QStringLiteral("words:%1").arg(words);
    }
    return kind + QLatin1Char(':') + QString::number(durationSeconds);
}

void Backend::handleFinished()
{
    if (m_engine->state() != TypingEngine::State::Finished)
        return;

    const QVariantMap previousSummary = m_store->summary(30);
    QVariantMap result = m_engine->resultMap();
    result.insert(QStringLiteral("createdAt"), QDateTime::currentDateTime().toString(Qt::ISODate));
    result.insert(QStringLiteral("modeKey"), m_modeKey);
    result.insert(QStringLiteral("testKind"), m_testKind);
    result.insert(QStringLiteral("label"), m_modeLabel);

    const double priorBest = m_store->bestWpm(m_modeKey);
    const double wpm = result.value(QStringLiteral("wpm")).toDouble();
    const bool pb = result.value(QStringLiteral("valid"), true).toBool() && wpm > 0.0 && wpm > priorBest;
    result.insert(QStringLiteral("pb"), pb);
    result.insert(QStringLiteral("previousBest"), priorBest);

    m_trainer->updateFromResult(result.value(QStringLiteral("keyStats")).toList(), wpm);
    m_store->saveTest(result, pb);
    m_store->saveKeyTotals(m_trainer->keyTotals());

    // Every test teaches the diagnoser, not just the formal diagnostic: mistake
    // pairs and slow transitions accumulate from all real typing, so the coach
    // keeps learning the user's hands continuously instead of only at placement.
    m_diagnoser->ingest(result);

    if (m_testKind == QStringLiteral("diagnostic")) {
        const int step = qMax(0, m_currentDiagnosticStep);
        m_diagnoser->completeDiagnosticStep();
        const QVariantMap state = m_diagnoser->diagnostic();
        result.insert(QStringLiteral("diagnosticStep"), step + 1);
        result.insert(QStringLiteral("diagnosticTotal"), state.value(QStringLiteral("total")));
        result.insert(QStringLiteral("diagnosticDone"), state.value(QStringLiteral("done")));
        result.insert(QStringLiteral("diagnosticNextTitle"),
                      state.value(QStringLiteral("done")).toBool()
                          ? QStringLiteral("Build my plan")
                          : m_diagnoser->diagnosticTitle(step + 1));
        result.insert(QStringLiteral("diagnosticTitle"), m_diagnoser->diagnosticTitle(step));

        if (state.value(QStringLiteral("done")).toBool()) {
            const double accuracy = result.value(QStringLiteral("accuracy")).toDouble();
            const int level = m_curriculum->unlockFromPlacement(wpm, accuracy);
            result.insert(QStringLiteral("diagnosticLevel"), level);
        }
    }

    if (m_testKind == QStringLiteral("lesson") && m_curriculum->validIndex(m_currentLessonIndex)) {
        const double accuracy = result.value(QStringLiteral("accuracy")).toDouble();
        const double consistency = result.value(QStringLiteral("consistency")).toDouble();
        const bool passed = m_curriculum->recordResult(m_currentLessonIndex, wpm, accuracy,
                                                       consistency);
        const QVariantMap lesson = m_curriculum->lessonMap(m_currentLessonIndex);
        result.insert(QStringLiteral("lessonIndex"), m_currentLessonIndex);
        result.insert(QStringLiteral("lessonTitle"), lesson.value(QStringLiteral("title")));
        result.insert(QStringLiteral("lessonPassed"), passed);
        result.insert(QStringLiteral("lessonAimMet"), lesson.value(QStringLiteral("aimMet")));
        result.insert(QStringLiteral("lessonPassText"), lesson.value(QStringLiteral("passText")));
        result.insert(QStringLiteral("lessonStatus"), lesson.value(QStringLiteral("status")));
        m_curriculum->selectLesson(m_currentLessonIndex);
    }

    m_result = result;
    refreshStats();
    buildInsights(previousSummary);
    setScreen(QStringLiteral("results"));
    emit resultChanged();
}

void Backend::refreshStats()
{
    m_summary = m_store->summary(30);
    m_summary.insert(QStringLiteral("weakScore"), currentWeakScore());
    m_trend = m_store->trend(60);
    m_calendar = m_store->calendar(84);
    m_recent = m_store->recentTests(10);
    m_personalBests = m_store->personalBests();
    m_keyStats = m_trainer->keyTotals();
    m_weakKeys = m_trainer->weakKeys(3);
    m_unlockedLetters = m_trainer->unlockedLetters();

    m_calendarMap.clear();
    for (const QVariant &point : m_calendar) {
        const QVariantMap map = point.toMap();
        m_calendarMap.insert(map.value(QStringLiteral("date")).toString(),
                             map.value(QStringLiteral("minutes")).toDouble());
    }

    m_keyStatsMap.clear();
    for (const QVariant &value : m_keyStats) {
        const QVariantMap map = value.toMap();
        m_keyStatsMap.insert(map.value(QStringLiteral("key")).toString(), map);
    }

    // Spaced review + mastery, and an honest learning-rate projection from the
    // recent trend (least squares over the last fortnight of daily WPM).
    m_summary.insert(QStringLiteral("masteredCount"), m_trainer->masteredCount());
    m_summary.insert(QStringLiteral("rustyKeys"), m_trainer->rustyKeys(3));
    double slope = 0.0;
    const int n = m_trend.size();
    if (n >= 3) {
        const int start = qMax(0, n - 14);
        const int m = n - start;
        double sx = 0, sy = 0, sxx = 0, sxy = 0;
        for (int i = start; i < n; ++i) {
            const double x = i - start;
            const double y = m_trend.at(i).toMap().value(QStringLiteral("wpm")).toDouble();
            sx += x; sy += y; sxx += x * x; sxy += x * y;
        }
        const double denom = m * sxx - sx * sx;
        if (denom != 0.0)
            slope = (m * sxy - sx * sy) / denom;
    }
    m_summary.insert(QStringLiteral("trendSlope"), slope);

    m_coach = m_coachEngine->evaluate(m_summary, m_weakKeys, m_dailyGoal);
    m_diagnoser->refresh(m_keyStats, m_summary);
    emit statsChanged();
    emit coachChanged();
    emit diagnosisChanged();
}

void Backend::refreshLive()
{
    emit liveChanged();
}

double Backend::currentWeakScore() const
{
    QVector<double> scores;
    for (const QVariant &value : m_trainer->keyTotals()) {
        const double score = value.toMap().value(QStringLiteral("weakness")).toDouble();
        if (score > 0)
            scores.append(score);
    }
    if (scores.isEmpty())
        return 0.0;
    std::sort(scores.begin(), scores.end(), std::greater<double>());
    double sum = 0.0;
    for (int i = 0; i < qMin(3, scores.size()); ++i)
        sum += scores.at(i);
    return sum / qMin(3, scores.size());
}

void Backend::buildInsights(const QVariantMap &previousSummary)
{
    m_insights.clear();
    auto add = [this](const QString &kind, const QString &title, const QString &detail,
                      const QString &action) {
        QVariantMap item;
        item.insert(QStringLiteral("kind"), kind);
        item.insert(QStringLiteral("title"), title);
        item.insert(QStringLiteral("detail"), detail);
        item.insert(QStringLiteral("action"), action);
        m_insights.append(item);
    };

    const double wpm = m_result.value(QStringLiteral("wpm")).toDouble();
    const double accuracy = m_result.value(QStringLiteral("accuracy")).toDouble();
    const double consistency = m_result.value(QStringLiteral("consistency")).toDouble();
    const bool pb = m_result.value(QStringLiteral("pb")).toBool();
    const double previousBest = m_result.value(QStringLiteral("previousBest")).toDouble();
    const double previousAverage = previousSummary.value(QStringLiteral("avgWpm")).toDouble();

    if (pb) {
        const QString detail = previousBest > 0
            ? tr("You beat %1 WPM by %2. That is the new mark.").arg(qRound(previousBest))
                  .arg(QString::number(wpm - previousBest, 'f', 1))
            : tr("First recorded run in this mode. Everything from here is progress.");
        add(QStringLiteral("win"), tr("Personal best"), detail, QStringLiteral("test60"));
    } else if (previousBest > 0) {
        add(QStringLiteral("plus"), tr("Against your best"),
            tr("%1% of your %2 WPM record. Close the gap with one focused drill.")
                .arg(qRound(100.0 * wpm / previousBest))
                .arg(qRound(previousBest)),
            QStringLiteral("drill"));
    }

    if (accuracy < 97.0) {
        add(QStringLiteral("warn"), tr("Accuracy first"),
            tr("You finished at %1%. Slow down about 10% until 97% feels automatic; speed follows clean input.")
                .arg(QString::number(accuracy, 'f', 1)),
            QStringLiteral("accuracy"));
    } else if (consistency > 0.0 && consistency < 75.0) {
        add(QStringLiteral("focus"), tr("Smooth the rhythm"),
            tr("Consistency was %1. Your speed swings between seconds; chunk drills even it out.")
                .arg(qRound(consistency)),
            QStringLiteral("chunks"));
    }

    if (!m_weakKeys.isEmpty()) {
        add(QStringLiteral("focus"), tr("Weak keys"),
            tr("%1 are your slowest keys right now. The next drill is built around them.")
                .arg(m_weakKeys.join(QStringLiteral(", "))),
            QStringLiteral("drill"));
    }

    if (m_insights.isEmpty()) {
        add(QStringLiteral("win"), tr("Clean run"),
            tr("No obvious leak: %1 WPM at %2%. Next, hold it for longer.")
                .arg(qRound(wpm)).arg(QString::number(accuracy, 'f', 1)),
            QStringLiteral("endurance"));
    }

    // Three cards is enough to act on; more becomes noise.
    while (m_insights.size() > 3)
        m_insights.removeLast();

    if (previousAverage > 0 && !pb) {
        const double delta = wpm - previousAverage;
        m_result.insert(QStringLiteral("vsAverage"), delta);
    } else {
        m_result.insert(QStringLiteral("vsAverage"), 0.0);
    }
    m_result.insert(QStringLiteral("insights"), m_insights);
}

void Backend::saveSettings()
{
    m_store->setSetting(QStringLiteral("mode"), m_mode);
    m_store->setSetting(QStringLiteral("duration"), m_duration);
    m_store->setSetting(QStringLiteral("wordCount"), m_wordCount);
    m_store->setSetting(QStringLiteral("dailyGoal"), m_dailyGoal);
    m_store->setSetting(QStringLiteral("punctuation"), m_punctuation);
    m_store->setSetting(QStringLiteral("contentType"), m_contentType);
    m_store->setSetting(QStringLiteral("numbers"), m_numbers);
    m_store->setSetting(QStringLiteral("paceCaret"), m_paceCaret);
    m_store->setSetting(QStringLiteral("blindMode"), m_blindMode);
    m_store->setSetting(QStringLiteral("reduceMotion"), m_reduceMotion);
    m_store->setSetting(QStringLiteral("stopOnError"), m_stopOnError);
    m_store->setSetting(QStringLiteral("confidenceMode"), m_confidenceMode);
    m_store->setSetting(QStringLiteral("liveKeyboard"), m_liveKeyboard);
    m_store->setSetting(QStringLiteral("breakReminders"), m_breakReminders);
}

void Backend::setScreen(const QString &screen)
{
    if (m_screen == screen)
        return;
    m_screen = screen;
    emit screenChanged();
}
