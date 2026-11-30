#pragma once

#include <QHash>
#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <QVector>

class StatsStore;
class WordList;

// A real course, not a random drill generator. Each lesson explains one motor
// skill, shows the finger that owns the key, then asks for a short drill with a
// measurable accuracy gate. Progression is stored locally so the coach always
// knows the next lesson.
class Curriculum : public QObject {
    Q_OBJECT

    Q_PROPERTY(QVariantList levels READ levels NOTIFY changed)
    Q_PROPERTY(QVariantList lessons READ lessons NOTIFY changed)
    Q_PROPERTY(int completedCount READ completedCount NOTIFY changed)
    Q_PROPERTY(int totalLessons READ totalLessons NOTIFY changed)
    Q_PROPERTY(int recommendedIndex READ recommendedIndex NOTIFY changed)
    Q_PROPERTY(int placementLevel READ placementLevel NOTIFY changed)
    Q_PROPERTY(int selectedLevel READ selectedLevel NOTIFY selectionChanged)
    Q_PROPERTY(int selectedIndex READ selectedIndex NOTIFY selectionChanged)
    Q_PROPERTY(QVariantMap selectedLesson READ selectedLesson NOTIFY selectionChanged)

public:
    struct Lesson {
        QString id;
        int level = 1;
        QString title;
        QString subtitle;
        QString why;
        QString how;
        QString watch;
        QStringList keys;       // keys this lesson targets, used by the drill
        QString alphabet;       // letters allowed in generated words (empty = all)
        QStringList patterns;   // literal tokens typed before the generated words
        QStringList demoKeys;   // what the hand animation demonstrates
        int drillSeconds = 30;
        int passAccuracy = 97;
        int passWpm = 0;        // 0 means accuracy alone opens the next lesson
        int aimWpm = 0;         // a star target, never a gate for stages 1-5
        bool chunks = false;
        bool adaptive = false;
        bool literalOnly = false;
    };

    struct Stage {
        int number = 1;
        QString name;
        QString tagline;
        QString description;
    };

    explicit Curriculum(WordList *words, QObject *parent = nullptr);

    void load(StatsStore *store);
    void reset(StatsStore *store);

    QVariantList levels() const;
    QVariantList lessons() const;
    QVariantMap selectedLesson() const;
    QVariantMap lessonMap(int index) const;

    int completedCount() const;
    int totalLessons() const { return m_lessons.size(); }
    int recommendedIndex() const;
    int placementLevel() const { return m_placementLevel; }
    int selectedLevel() const { return m_selectedLevel; }
    int selectedIndex() const { return m_selectedIndex; }

    const Lesson &lessonAt(int index) const { return m_lessons.at(index); }
    bool validIndex(int index) const { return index >= 0 && index < m_lessons.size(); }
    bool isUnlocked(int index) const;

    Q_INVOKABLE void selectLevel(int level);
    Q_INVOKABLE void selectLesson(int index);
    Q_INVOKABLE void selectRecommended();
    Q_INVOKABLE void clearSelection();
    Q_INVOKABLE void stepLesson(int delta);
    Q_INVOKABLE void stepLevel(int delta);

    bool recordResult(int index, double wpm, double accuracy, double consistency);
    int unlockFromPlacement(double wpm, double accuracy);
    int nextLessonIndex(int index) const;
    int indexOfId(const QString &id) const;
    QStringList buildDrill(int index, int count, const QStringList &adaptiveFocus = {},
                           quint32 seed = 0) const;

    // The hand lesson behind the keyboard: which finger owns this key, whether
    // it needs the opposite Shift, and a readable name for the coach UI.
    Q_INVOKABLE QVariantMap fingerHint(const QString &key) const;

signals:
    void changed();
    void selectionChanged();

private:
    struct Progress {
        bool passed = false;
        bool aimMet = false;
        int attempts = 0;
        double bestWpm = 0;
        double bestAccuracy = 0;
        double lastWpm = 0;
        double lastAccuracy = 0;
        QString passedAt;
    };

    void buildCourse();
    void loadProgress(StatsStore *store);
    void saveProgress(StatsStore *store);
    QVariantMap progressMap(int index) const;
    bool levelComplete(int level) const;
    int levelForPlacement(double wpm) const;

    WordList *m_words = nullptr;
    StatsStore *m_store = nullptr;
    QVector<Lesson> m_lessons;
    QVector<Stage> m_stages;
    QHash<QString, Progress> m_progress;
    int m_placementLevel = 0;
    int m_selectedLevel = 1;
    int m_selectedIndex = -1;
};
