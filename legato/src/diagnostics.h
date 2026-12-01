#pragma once

#include <QHash>
#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

class StatsStore;
class Trainer;
class WordList;

// Watches what you actually do. It keeps aggregate mistake pairs and bigram
// timings, turns per-key history into per-finger strengths, and writes a short,
// evidence-first diagnosis: what is slow, why it is slow, and the next drill.
class Diagnoser : public QObject {
    Q_OBJECT

    Q_PROPERTY(QVariantMap profile READ profile NOTIFY changed)
    Q_PROPERTY(QVariantList diagnoses READ diagnoses NOTIFY changed)
    Q_PROPERTY(QVariantMap prescription READ prescription NOTIFY changed)
    Q_PROPERTY(QVariantMap diagnostic READ diagnostic NOTIFY changed)
    Q_PROPERTY(QVariantMap technique READ technique NOTIFY changed)

public:
    explicit Diagnoser(QObject *parent = nullptr);

    void load(StatsStore *store);
    void reset(StatsStore *store);
    void refresh(const QVariantList &keyTotals, const QVariantMap &summary);
    void ingest(const QVariantMap &result);

    QVariantMap profile() const;
    QVariantList diagnoses() const { return m_diagnoses; }
    QVariantMap prescription() const { return m_prescription; }
    QVariantMap diagnostic() const;
    QVariantMap technique() const { return m_technique; }

    bool diagnosticDone() const { return m_diagnosticDone; }
    bool diagnosticStarted() const { return m_diagnosticStarted; }
    int diagnosticStep() const { return m_diagnosticStep; }
    int diagnosticTotal() const { return 4; }
    QString diagnosticTitle(int step) const;
    int diagnosticSeconds(int step) const;

    void beginDiagnostic();
    void completeDiagnosticStep();
    QStringList diagnosticWords(int step, WordList *words, int count, quint32 seed) const;

signals:
    void changed();

private:
    void buildFingerStats();
    void buildDiagnoses();
    void buildTechnique();
    void loadState(StatsStore *store);
    void saveState();
    void saveAggregates();

    StatsStore *m_store = nullptr;
    QVariantList m_keyTotals;
    QVariantMap m_summary;
    QVariantList m_fingerStats;
    QVariantList m_diagnoses;
    QVariantMap m_prescription;
    QVariantMap m_technique;
    QHash<QString, int> m_mistakes;                 // "expected>typed" -> count
    QHash<QString, QPair<qint64, int>> m_bigrams;   // "from>to" -> totalMs, samples
    QVariantMap m_baseline;
    int m_tests = 0;
    bool m_diagnosticDone = false;
    bool m_diagnosticStarted = false;
    int m_diagnosticStep = 0;
    double m_medianFingerMs = 0;
};
