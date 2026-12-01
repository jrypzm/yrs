#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

class Coach;
class Curriculum;
class Diagnoser;
class QTimer;
class StatsStore;
class Trainer;
class TypingEngine;
class WordList;

// The app's spine: owns the engine, trainer, history and coach, and exposes a
// deliberately small API to QML. QML stays a view; every decision with a rule
// behind it lives here so it can be tested without a window.
class Backend : public QObject {
    Q_OBJECT

    Q_PROPERTY(QObject *engine READ engineObject CONSTANT)
    Q_PROPERTY(QObject *curriculum READ curriculumObject CONSTANT)
    Q_PROPERTY(QObject *diagnoser READ diagnoserObject CONSTANT)
    Q_PROPERTY(QString screen READ screen NOTIFY screenChanged)
    Q_PROPERTY(int coachTab READ coachTab WRITE setCoachTab NOTIFY coachTabChanged)
    Q_PROPERTY(QString mode READ mode WRITE setMode NOTIFY settingsChanged)
    Q_PROPERTY(int duration READ duration WRITE setDuration NOTIFY settingsChanged)
    Q_PROPERTY(int wordCount READ wordCount WRITE setWordCount NOTIFY settingsChanged)
    Q_PROPERTY(int dailyGoal READ dailyGoal WRITE setDailyGoal NOTIFY settingsChanged)
    Q_PROPERTY(bool punctuation READ punctuation WRITE setPunctuation NOTIFY settingsChanged)
    Q_PROPERTY(bool numbers READ numbers WRITE setNumbers NOTIFY settingsChanged)
    // What the test text is made of: text | punctuation | numbers | symbols | code.
    Q_PROPERTY(QString contentType READ contentType WRITE setContentType NOTIFY settingsChanged)
    Q_PROPERTY(bool paceCaret READ paceCaret WRITE setPaceCaret NOTIFY settingsChanged)
    Q_PROPERTY(bool blindMode READ blindMode WRITE setBlindMode NOTIFY settingsChanged)
    Q_PROPERTY(bool reduceMotion READ reduceMotion WRITE setReduceMotion NOTIFY settingsChanged)
    Q_PROPERTY(bool stopOnError READ stopOnError WRITE setStopOnError NOTIFY settingsChanged)
    Q_PROPERTY(bool confidenceMode READ confidenceMode WRITE setConfidenceMode NOTIFY settingsChanged)
    Q_PROPERTY(bool liveKeyboard READ liveKeyboard WRITE setLiveKeyboard NOTIFY settingsChanged)
    Q_PROPERTY(bool breakReminders READ breakReminders WRITE setBreakReminders NOTIFY settingsChanged)
    Q_PROPERTY(QString expectedKey READ expectedKey NOTIFY liveChanged)
    Q_PROPERTY(int paceWpm READ paceWpm NOTIFY coachChanged)
    Q_PROPERTY(QString modeLabel READ modeLabel NOTIFY modeLabelChanged)
    Q_PROPERTY(QString testKind READ testKind NOTIFY modeLabelChanged)
    Q_PROPERTY(QString status READ status NOTIFY liveChanged)
    Q_PROPERTY(bool running READ running NOTIFY liveChanged)
    Q_PROPERTY(double liveWpm READ liveWpm NOTIFY liveChanged)
    Q_PROPERTY(double liveRawWpm READ liveRawWpm NOTIFY liveChanged)
    Q_PROPERTY(double liveAccuracy READ liveAccuracy NOTIFY liveChanged)
    Q_PROPERTY(int remainingSeconds READ remainingSeconds NOTIFY liveChanged)
    Q_PROPERTY(int elapsedSeconds READ elapsedSeconds NOTIFY liveChanged)
    Q_PROPERTY(double progress READ progress NOTIFY liveChanged)
    Q_PROPERTY(int wordIndex READ wordIndex NOTIFY liveChanged)
    Q_PROPERTY(QVariantMap result READ result NOTIFY resultChanged)
    Q_PROPERTY(QVariantMap lessonLive READ lessonLive NOTIFY liveChanged)
    Q_PROPERTY(QVariantMap diagnosis READ diagnosis NOTIFY diagnosisChanged)
    Q_PROPERTY(QVariantList diagnoses READ diagnoses NOTIFY diagnosisChanged)
    Q_PROPERTY(QVariantMap prescription READ prescription NOTIFY diagnosisChanged)
    Q_PROPERTY(QVariantMap diagnostic READ diagnosticState NOTIFY diagnosisChanged)
    Q_PROPERTY(QVariantMap coach READ coach NOTIFY coachChanged)
    Q_PROPERTY(QVariantMap recommendation READ recommendation NOTIFY coachChanged)
    Q_PROPERTY(QVariantList plan READ plan NOTIFY coachChanged)
    Q_PROPERTY(QVariantList insights READ insights NOTIFY resultChanged)
    Q_PROPERTY(QVariantMap summary READ summary NOTIFY statsChanged)
    Q_PROPERTY(QVariantList trend READ trend NOTIFY statsChanged)
    Q_PROPERTY(QVariantList calendar READ calendar NOTIFY statsChanged)
    Q_PROPERTY(QVariantMap calendarMap READ calendarMap NOTIFY statsChanged)
    Q_PROPERTY(QVariantList recent READ recent NOTIFY statsChanged)
    Q_PROPERTY(QVariantList personalBests READ personalBests NOTIFY statsChanged)
    Q_PROPERTY(QVariantList keyStats READ keyStats NOTIFY statsChanged)
    Q_PROPERTY(QVariantMap keyStatsMap READ keyStatsMap NOTIFY statsChanged)
    Q_PROPERTY(QStringList weakKeys READ weakKeys NOTIFY coachChanged)
    Q_PROPERTY(QStringList unlockedLetters READ unlockedLetters NOTIFY coachChanged)
    Q_PROPERTY(QString storagePath READ storagePath CONSTANT)
    Q_PROPERTY(QString toast READ toast NOTIFY toastChanged)

public:
    explicit Backend(QObject *parent = nullptr);
    ~Backend() override;

    QObject *engineObject() const;
    QObject *curriculumObject() const;
    QObject *diagnoserObject() const;

    QString screen() const { return m_screen; }
    int coachTab() const { return m_coachTab; }
    void setCoachTab(int tab);
    QString mode() const { return m_mode; }
    int duration() const { return m_duration; }
    int wordCount() const { return m_wordCount; }
    int dailyGoal() const { return m_dailyGoal; }
    bool punctuation() const { return m_punctuation; }
    bool numbers() const { return m_numbers; }
    QString contentType() const { return m_contentType; }
    bool paceCaret() const { return m_paceCaret; }
    bool blindMode() const { return m_blindMode; }
    bool reduceMotion() const { return m_reduceMotion; }
    bool stopOnError() const { return m_stopOnError; }
    bool confidenceMode() const { return m_confidenceMode; }
    bool liveKeyboard() const { return m_liveKeyboard; }
    bool breakReminders() const { return m_breakReminders; }
    QString expectedKey() const;
    int paceWpm() const;
    QString modeLabel() const { return m_modeLabel; }
    QString testKind() const { return m_testKind; }
    QString status() const;
    bool running() const;
    double liveWpm() const;
    double liveRawWpm() const;
    double liveAccuracy() const;
    int remainingSeconds() const;
    int elapsedSeconds() const;
    double progress() const;
    int wordIndex() const;

    QVariantMap result() const { return m_result; }
    QVariantMap lessonLive() const;
    QVariantMap diagnosis() const;
    QVariantList diagnoses() const;
    QVariantMap prescription() const;
    QVariantMap diagnosticState() const;
    QVariantMap coach() const { return m_coach; }
    QVariantMap recommendation() const;
    QVariantList plan() const;
    QVariantList insights() const { return m_insights; }
    QVariantMap summary() const { return m_summary; }
    QVariantList trend() const { return m_trend; }
    QVariantList calendar() const { return m_calendar; }
    QVariantMap calendarMap() const { return m_calendarMap; }
    QVariantList recent() const { return m_recent; }
    QVariantList personalBests() const { return m_personalBests; }
    QVariantList keyStats() const { return m_keyStats; }
    QVariantMap keyStatsMap() const { return m_keyStatsMap; }
    QStringList weakKeys() const { return m_weakKeys; }
    QStringList unlockedLetters() const { return m_unlockedLetters; }
    QString storagePath() const;
    QString toast() const { return m_toast; }

    void setMode(const QString &mode);
    void setDuration(int seconds);
    void setWordCount(int count);
    void setDailyGoal(int minutes);
    void setPunctuation(bool enabled);
    void setNumbers(bool enabled);
    void setContentType(const QString &type);
    void setPaceCaret(bool enabled);
    void setBlindMode(bool enabled);
    void setReduceMotion(bool enabled);
    void setStopOnError(bool enabled);
    void setConfidenceMode(bool enabled);
    void setLiveKeyboard(bool enabled);
    void setBreakReminders(bool enabled);

    Q_INVOKABLE void newTest();
    Q_INVOKABLE void restart();
    Q_INVOKABLE void typeChar(const QString &text);
    Q_INVOKABLE void space();
    Q_INVOKABLE void backspace();
    Q_INVOKABLE void finish();
    Q_INVOKABLE void showTest();
    Q_INVOKABLE void showResults();
    Q_INVOKABLE void showProgress();
    Q_INVOKABLE void showCoach();
    Q_INVOKABLE void showDiagnosis();
    Q_INVOKABLE void applyRecommendation();
    Q_INVOKABLE void startAction(const QString &action, const QStringList &keys = {});
    Q_INVOKABLE void startLesson(int index);
    Q_INVOKABLE void nextLesson();
    Q_INVOKABLE void continueFromResults();
    Q_INVOKABLE void startDiagnostic();
    Q_INVOKABLE void startPrescription();
    Q_INVOKABLE void startDiagnosis(int index);
    Q_INVOKABLE void startDrill(const QStringList &keys, int seconds = 30, bool chunks = false);
    Q_INVOKABLE void startCustomText(const QString &text);
    Q_INVOKABLE void startQuote();
    Q_INVOKABLE void startZen();
    Q_INVOKABLE void startCodeDrill();
    Q_INVOKABLE void retryMistakes();
    Q_INVOKABLE void endRun();   // finish the current run now (zen / open-ended)
    Q_INVOKABLE void startPlanBlock(int index);
    Q_INVOKABLE void pauseForMenu();
    Q_INVOKABLE void resumeFromMenu();
    Q_INVOKABLE bool exportData();
    Q_INVOKABLE void resetProgress();
    Q_INVOKABLE void notify(const QString &message);

signals:
    void screenChanged();
    void coachTabChanged();
    void settingsChanged();
    void modeLabelChanged();
    void liveChanged();
    void resultChanged();
    void coachChanged();
    void diagnosisChanged();
    void statsChanged();
    void toastChanged();

private:
    void prepareIdle();
    void beginTest(const QString &kind, const QString &mode, int durationSeconds, int words,
                   const QStringList &focusKeys = {}, bool chunks = false);
    void beginCustom(const QString &kind, const QString &label, const QStringList &words,
                     const QString &mode, int durationSeconds);
    void applyEngineConstraints();
    void applyContentType();
    QStringList codeWords(int count, quint32 seed) const;
    QStringList buildWords(const QString &kind, const QString &mode, int durationSeconds, int count,
                           const QStringList &focusKeys, bool chunks, quint32 seed) const;
    QStringList decorate(const QStringList &words) const;
    QString modeKeyFor(const QString &kind, const QString &mode, int durationSeconds, int words) const;
    void handleFinished();
    void refreshStats();
    void refreshLive();
    double currentWeakScore() const;
    void buildInsights(const QVariantMap &previousSummary);
    void startDiagnosticStep(int step);
    void saveSettings();
    void setScreen(const QString &screen);

    TypingEngine *m_engine = nullptr;
    WordList *m_words = nullptr;
    Trainer *m_trainer = nullptr;
    StatsStore *m_store = nullptr;
    Coach *m_coachEngine = nullptr;
    Curriculum *m_curriculum = nullptr;
    Diagnoser *m_diagnoser = nullptr;
    class QTimer *m_tick = nullptr;

    QString m_screen = QStringLiteral("test");
    int m_coachTab = 0;
    QString m_mode = QStringLiteral("time");
    int m_duration = 60;
    int m_wordCount = 25;
    int m_dailyGoal = 25;
    bool m_punctuation = false;
    bool m_numbers = false;
    bool m_symbols = false;
    QString m_contentType = QStringLiteral("text");
    bool m_paceCaret = false;
    bool m_blindMode = false;
    bool m_reduceMotion = false;
    bool m_stopOnError = false;
    bool m_confidenceMode = false;
    bool m_liveKeyboard = false;
    bool m_breakReminders = false;
    QStringList m_customWords;      // for restarting custom / quote / zen / code runs
    qint64 m_activeTypingMs = 0;    // continuous-typing accumulator for break nudges
    QString m_testKind = QStringLiteral("test");
    QString m_modeLabel = QStringLiteral("time · 60s");
    QString m_modeKey = QStringLiteral("time:60");
    QString m_currentMode = QStringLiteral("time");
    int m_currentDuration = 60;
    int m_currentWordCount = 0;
    int m_currentLessonIndex = -1;
    int m_currentDiagnosticStep = -1;
    QStringList m_drillKeys;
    bool m_wasRunningBeforeMenu = false;

    QVariantMap m_result;
    QVariantMap m_coach;
    QVariantList m_insights;
    QVariantMap m_summary;
    QVariantList m_trend;
    QVariantList m_calendar;
    QVariantMap m_calendarMap;
    QVariantList m_recent;
    QVariantList m_personalBests;
    QVariantList m_keyStats;
    QVariantMap m_keyStatsMap;
    QStringList m_weakKeys;
    QStringList m_unlockedLetters;
    QString m_toast;
};
