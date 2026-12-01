#include "diagnostics.h"

#include "keymap.h"
#include "statsstore.h"
#include "wordlist.h"

#include <QDateTime>
#include <QRandomGenerator>
#include <QVariantList>
#include <algorithm>

namespace {
const QString kDone = QStringLiteral("diagnostics.done");
const QString kStarted = QStringLiteral("diagnostics.started");
const QString kStep = QStringLiteral("diagnostics.step");
const QString kTests = QStringLiteral("diagnostics.tests");
const QString kMistakes = QStringLiteral("diagnostics.mistakes");
const QString kBigrams = QStringLiteral("diagnostics.bigrams");
const QString kBaseline = QStringLiteral("diagnostics.baseline");

QString fingerIdFor(const QString &key)
{
    if (key.isEmpty())
        return QString();
    if (key == QStringLiteral("space"))
        return QStringLiteral("thumb");
    return KeyMap::fingerForKey(key.at(0));
}

QString lessonForFinger(const QString &finger)
{
    if (finger == QStringLiteral("lp") || finger == QStringLiteral("rp"))
        return QStringLiteral("qp");
    if (finger == QStringLiteral("lr") || finger == QStringLiteral("rr"))
        return QStringLiteral("wo");
    if (finger == QStringLiteral("lm") || finger == QStringLiteral("rm"))
        return QStringLiteral("ei");
    if (finger == QStringLiteral("li"))
        return QStringLiteral("ru");
    if (finger == QStringLiteral("ri"))
        return QStringLiteral("ty");
    return QStringLiteral("weak-keys");
}

QString fingerLabel(const QString &finger)
{
    const QString name = KeyMap::fingerName(finger);
    return name.isEmpty() ? QStringLiteral("That finger") : name;
}

QString keyLabel(const QString &key)
{
    if (key == QStringLiteral("space"))
        return QStringLiteral("Space");
    return key;
}

QVariantList pairsFromHash(const QHash<QString, int> &hash)
{
    QVariantList out;
    for (auto it = hash.constBegin(); it != hash.constEnd(); ++it) {
        QVariantMap map;
        map.insert(QStringLiteral("key"), it.key());
        map.insert(QStringLiteral("count"), it.value());
        out.append(map);
    }
    return out;
}

QVariantList pairsFromBigrams(const QHash<QString, QPair<qint64, int>> &hash)
{
    QVariantList out;
    for (auto it = hash.constBegin(); it != hash.constEnd(); ++it) {
        QVariantMap map;
        map.insert(QStringLiteral("key"), it.key());
        map.insert(QStringLiteral("totalMs"), double(it.value().first));
        map.insert(QStringLiteral("samples"), it.value().second);
        out.append(map);
    }
    return out;
}
} // namespace

Diagnoser::Diagnoser(QObject *parent)
    : QObject(parent)
{
}

void Diagnoser::load(StatsStore *store)
{
    m_store = store;
    if (!m_store)
        return;

    m_diagnosticDone = m_store->setting(kDone, false).toBool();
    m_diagnosticStarted = m_store->setting(kStarted, false).toBool();
    m_diagnosticStep = m_store->setting(kStep, 0).toInt();
    m_tests = m_store->setting(kTests, 0).toInt();
    m_baseline = m_store->setting(kBaseline).toMap();

    m_mistakes.clear();
    const QVariantList mistakes = m_store->setting(kMistakes).toList();
    for (const QVariant &value : mistakes) {
        const QVariantMap map = value.toMap();
        const QString key = map.value(QStringLiteral("key")).toString();
        if (!key.isEmpty())
            m_mistakes.insert(key, map.value(QStringLiteral("count")).toInt());
    }

    m_bigrams.clear();
    const QVariantList bigrams = m_store->setting(kBigrams).toList();
    for (const QVariant &value : bigrams) {
        const QVariantMap map = value.toMap();
        const QString key = map.value(QStringLiteral("key")).toString();
        if (!key.isEmpty())
            m_bigrams.insert(key, {qint64(map.value(QStringLiteral("totalMs")).toDouble()),
                                   map.value(QStringLiteral("samples")).toInt()});
    }
    emit changed();
}

void Diagnoser::reset(StatsStore *store)
{
    m_mistakes.clear();
    m_bigrams.clear();
    m_keyTotals.clear();
    m_summary.clear();
    m_fingerStats.clear();
    m_diagnoses.clear();
    m_prescription.clear();
    m_baseline.clear();
    m_tests = 0;
    m_diagnosticDone = false;
    m_diagnosticStarted = false;
    m_diagnosticStep = 0;
    m_medianFingerMs = 0;

    if (store) {
        store->setSetting(kDone, false);
        store->setSetting(kStarted, false);
        store->setSetting(kStep, 0);
        store->setSetting(kTests, 0);
        store->setSetting(kMistakes, QVariantList());
        store->setSetting(kBigrams, QVariantList());
        store->setSetting(kBaseline, QVariantMap());
    }
    emit changed();
}

void Diagnoser::ingest(const QVariantMap &result)
{
    const QVariantList mistakes = result.value(QStringLiteral("mistakes")).toList();
    for (const QVariant &value : mistakes) {
        const QVariantMap map = value.toMap();
        const QString expected = map.value(QStringLiteral("expected")).toString();
        const QString typed = map.value(QStringLiteral("typed")).toString();
        if (expected.isEmpty() || typed.isEmpty())
            continue;
        const QString pair = expected + QLatin1Char('>') + typed;
        m_mistakes[pair] += qMax(1, map.value(QStringLiteral("count")).toInt());
    }

    const QVariantList bigrams = result.value(QStringLiteral("bigrams")).toList();
    for (const QVariant &value : bigrams) {
        const QVariantMap map = value.toMap();
        const QString from = map.value(QStringLiteral("from")).toString();
        const QString to = map.value(QStringLiteral("to")).toString();
        if (from.isEmpty() || to.isEmpty())
            continue;
        const QString pair = from + QLatin1Char('>') + to;
        const int samples = map.value(QStringLiteral("samples")).toInt();
        if (samples <= 0)
            continue;
        QPair<qint64, int> &entry = m_bigrams[pair];
        entry.first += qint64(map.value(QStringLiteral("meanMs")).toDouble() * samples);
        entry.second += samples;
    }

    ++m_tests;
    saveAggregates();
    saveState();
}

void Diagnoser::refresh(const QVariantList &keyTotals, const QVariantMap &summary)
{
    m_keyTotals = keyTotals;
    m_summary = summary;

    // Enough real typing is a better diagnostic than a synthetic placement
    // test. Once there is a usable sample, close the diagnostic honestly. This
    // runs before the diagnoses are built so the very first profile already
    // contains real findings instead of the "run the diagnostic" placeholder.
    if (!m_diagnosticDone && !m_diagnosticStarted) {
        int keystrokes = 0;
        for (const QVariant &value : m_keyTotals) {
            const QVariantMap map = value.toMap();
            keystrokes += map.value(QStringLiteral("hits")).toInt();
            keystrokes += map.value(QStringLiteral("misses")).toInt();
        }
        if (m_tests >= 3 || keystrokes >= 160) {
            m_diagnosticDone = true;
            m_diagnosticStarted = false;
            m_diagnosticStep = diagnosticTotal();
            saveState();
        }
    }

    buildFingerStats();
    buildDiagnoses();
    buildTechnique();
    emit changed();
}

// Reads how you actually type — not just how fast — from the data every test
// leaves behind: per-finger balance, the same-finger pairs that stall you, the
// keys you still hunt for, and the shape of your mistakes. Turns it into one
// honest technique score and a short, human sentence.
void Diagnoser::buildTechnique()
{
    QVariantMap tech;
    const double median = m_medianFingerMs > 0 ? m_medianFingerMs : 220.0;

    QVector<double> keyMs;
    QHash<QString, double> emaByKey;
    int totalHits = 0, totalMiss = 0;
    double leftMs = 0; int leftN = 0;
    double rightMs = 0; int rightN = 0;
    for (const QVariant &v : m_keyTotals) {
        const QVariantMap m = v.toMap();
        const QString key = m.value(QStringLiteral("key")).toString();
        const int hits = m.value(QStringLiteral("hits")).toInt();
        const int miss = m.value(QStringLiteral("misses")).toInt();
        const int samples = m.value(QStringLiteral("samples")).toInt();
        const double ema = m.value(QStringLiteral("emaMs")).toDouble();
        totalHits += hits;
        totalMiss += miss;
        if (ema > 0 && samples >= 2 && key.size() == 1 && key.at(0).isLetter()) {
            keyMs.append(ema);
            emaByKey.insert(key, ema);
            const QString hand = KeyMap::handForFinger(fingerIdFor(key));
            if (hand == QStringLiteral("left")) { leftMs += ema; ++leftN; }
            else if (hand == QStringLiteral("right")) { rightMs += ema; ++rightN; }
        }
    }
    std::sort(keyMs.begin(), keyMs.end());
    const double keyMedian = keyMs.isEmpty() ? median : keyMs.at(keyMs.size() / 2);

    // Keys you still hunt for: much slower than your own middle-of-the-pack key.
    QVector<QPair<double, QString>> hes;
    for (auto it = emaByKey.constBegin(); it != emaByKey.constEnd(); ++it)
        if (it.value() > keyMedian * 1.4)
            hes.append({it.value(), it.key()});
    std::sort(hes.begin(), hes.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    QStringList hesKeys;
    for (int i = 0; i < hes.size() && i < 4; ++i)
        hesKeys.append(hes.at(i).second);

    // Same-finger bigrams vs. alternating-hand bigrams: the clearest tell of
    // real touch-typing rhythm.
    double sfbSum = 0; int sfbN = 0;
    double altSum = 0; int altN = 0;
    for (auto it = m_bigrams.constBegin(); it != m_bigrams.constEnd(); ++it) {
        if (it.value().second < 2)
            continue;
        const QStringList parts = it.key().split(QLatin1Char('>'));
        if (parts.size() != 2)
            continue;
        const double mean = double(it.value().first) / it.value().second;
        const QString f1 = fingerIdFor(parts.at(0));
        const QString f2 = fingerIdFor(parts.at(1));
        if (f1.isEmpty() || f2.isEmpty())
            continue;
        if (f1 == f2 && parts.at(0) != parts.at(1)) { sfbSum += mean; ++sfbN; }
        else if (KeyMap::handForFinger(f1) != KeyMap::handForFinger(f2)) { altSum += mean; ++altN; }
    }
    const double sfbMean = sfbN > 0 ? sfbSum / sfbN : 0;
    const double altMean = altN > 0 ? altSum / altN : 0;
    const double sfbRatio = (sfbMean > 0 && altMean > 0) ? sfbMean / altMean : 1.0;

    // Mistake shape: same finger, same hand (neighbour), or a hand mix-up.
    int sameFinger = 0, neighbour = 0, handMix = 0, totalMistakes = 0;
    for (auto it = m_mistakes.constBegin(); it != m_mistakes.constEnd(); ++it) {
        const QStringList parts = it.key().split(QLatin1Char('>'));
        if (parts.size() != 2)
            continue;
        const int c = it.value();
        totalMistakes += c;
        const QString ef = fingerIdFor(parts.at(0));
        const QString tf = fingerIdFor(parts.at(1));
        if (ef.isEmpty() || tf.isEmpty())
            continue;
        if (ef == tf) sameFinger += c;
        else if (KeyMap::handForFinger(ef) == KeyMap::handForFinger(tf)) neighbour += c;
        else handMix += c;
    }
    QString errorStyle;
    if (totalMistakes >= 3) {
        if (sameFinger >= neighbour && sameFinger >= handMix)
            errorStyle = QStringLiteral("same-finger slips — the right finger, the wrong key");
        else if (neighbour >= handMix)
            errorStyle = QStringLiteral("neighbour slips — a next-door finger jumps in");
        else
            errorStyle = QStringLiteral("hand mix-ups — the wrong hand moves first");
    }

    const int keystrokes = totalHits + totalMiss;
    const double accuracy = keystrokes > 0 ? 100.0 * totalHits / keystrokes : 0.0;
    const double consistency = m_summary.value(QStringLiteral("avgConsistency")).toDouble();
    const double leftMean = leftN > 0 ? leftMs / leftN : 0;
    const double rightMean = rightN > 0 ? rightMs / rightN : 0;
    QString weakHand;
    if (leftN >= 3 && rightN >= 3) {
        if (leftMean > rightMean * 1.12) weakHand = QStringLiteral("left");
        else if (rightMean > leftMean * 1.12) weakHand = QStringLiteral("right");
    }

    const bool enough = keystrokes >= 80;

    // One composite score, weighted toward what actually gates a beginner:
    // clean first-attempts, a steady rhythm, honest same-finger pairs, and few
    // keys they still have to hunt for.
    const double accScore = qBound(0.0, (accuracy - 85.0) / 15.0, 1.0);
    const double consScore = qBound(0.0, consistency / 100.0, 1.0);
    const double sfbScore = qBound(0.0, (1.6 - sfbRatio) / 0.6, 1.0);
    const double hesScore = qBound(0.0, 1.0 - hesKeys.size() / 6.0, 1.0);
    const int score = enough
        ? int(100.0 * (0.40 * accScore + 0.25 * consScore + 0.20 * sfbScore + 0.15 * hesScore))
        : 0;

    QString label;
    if (!enough) label = QStringLiteral("Warming up");
    else if (score >= 85) label = QStringLiteral("Advanced");
    else if (score >= 70) label = QStringLiteral("Fluent");
    else if (score >= 50) label = QStringLiteral("Solid");
    else label = QStringLiteral("Developing");

    // Signal rows for the UI: each is a measured fact with a verdict.
    QVariantList signalRows;
    auto addSignal = [&signalRows](const QString &label, const QString &value, const QString &detail, int tone) {
        QVariantMap s;
        s.insert(QStringLiteral("label"), label);
        s.insert(QStringLiteral("value"), value);
        s.insert(QStringLiteral("detail"), detail);
        s.insert(QStringLiteral("tone"), tone); // 2 good, 1 neutral, 0 work-on
        signalRows.append(s);
    };
    if (enough) {
        addSignal(QStringLiteral("Accuracy"),
                  QStringLiteral("%1%").arg(accuracy, 0, 'f', 1),
                  accuracy >= 97 ? QStringLiteral("Clean first attempts — the foundation of speed.")
                                 : QStringLiteral("Every miss is a backspace and a stall. Slow down until it clears."),
                  accuracy >= 97 ? 2 : (accuracy >= 93 ? 1 : 0));
        addSignal(QStringLiteral("Rhythm"),
                  QStringLiteral("%1").arg(qRound(consistency)),
                  consistency >= 80 ? QStringLiteral("Your speed barely wavers between seconds.")
                                    : QStringLiteral("Your pace swings; even it out with chunk drills."),
                  consistency >= 80 ? 2 : (consistency >= 65 ? 1 : 0));
        addSignal(QStringLiteral("Same-finger pairs"),
                  sfbN > 0 ? QStringLiteral("%1× slower").arg(sfbRatio, 0, 'f', 2) : QStringLiteral("—"),
                  sfbRatio <= 1.2 ? QStringLiteral("You lift and re-press cleanly on tight pairs.")
                                  : QStringLiteral("Pairs on one finger stall you — isolate and drill them."),
                  sfbRatio <= 1.2 ? 2 : (sfbRatio <= 1.4 ? 1 : 0));
        addSignal(QStringLiteral("Hands"),
                  weakHand.isEmpty() ? QStringLiteral("balanced")
                                     : QStringLiteral("%1 lags").arg(weakHand),
                  weakHand.isEmpty() ? QStringLiteral("Both hands pull their weight.")
                                     : QStringLiteral("Your %1 hand is slower — give it the next few drills.").arg(weakHand),
                  weakHand.isEmpty() ? 2 : 1);
        addSignal(QStringLiteral("Keys you hunt for"),
                  hesKeys.isEmpty() ? QStringLiteral("none")
                                    : hesKeys.join(QStringLiteral(" ")).toUpper(),
                  hesKeys.isEmpty() ? QStringLiteral("No key makes you pause and search.")
                                    : QStringLiteral("You hesitate before these — learn their place without looking."),
                  hesKeys.isEmpty() ? 2 : (hesKeys.size() <= 2 ? 1 : 0));
    }

    // A single plain-English read of their style.
    QString summary;
    if (!enough) {
        summary = QStringLiteral("Type a little more and I'll tell you exactly how your hands move.");
    } else {
        QStringList bits;
        if (accuracy >= 97) bits << QStringLiteral("Your hands are accurate");
        else bits << QStringLiteral("Accuracy is your limiter right now");
        if (!weakHand.isEmpty()) bits << QStringLiteral("your %1 hand trails the other").arg(weakHand);
        if (sfbRatio > 1.25) bits << QStringLiteral("same-finger pairs cost you time");
        if (!hesKeys.isEmpty()) bits << QStringLiteral("and you still hunt for %1")
                                        .arg(hesKeys.join(QStringLiteral(", ")).toUpper());
        summary = bits.join(QStringLiteral(", ")) + QLatin1Char('.');
        if (!errorStyle.isEmpty())
            summary += QStringLiteral(" Most misses are ") + errorStyle + QLatin1Char('.');
    }

    tech.insert(QStringLiteral("ready"), enough);
    tech.insert(QStringLiteral("score"), score);
    tech.insert(QStringLiteral("label"), label);
    tech.insert(QStringLiteral("summary"), summary);
    tech.insert(QStringLiteral("signals"), signalRows);
    tech.insert(QStringLiteral("hesitationKeys"), hesKeys);
    tech.insert(QStringLiteral("weakHand"), weakHand);
    tech.insert(QStringLiteral("sameFingerRatio"), sfbRatio);
    tech.insert(QStringLiteral("errorStyle"), errorStyle);
    tech.insert(QStringLiteral("accuracy"), accuracy);
    tech.insert(QStringLiteral("consistency"), consistency);
    m_technique = tech;
}

QVariantMap Diagnoser::profile() const
{
    QVariantMap map;
    map.insert(QStringLiteral("tests"), m_tests);
    map.insert(QStringLiteral("diagnosticDone"), m_diagnosticDone);
    map.insert(QStringLiteral("medianMs"), m_medianFingerMs);
    map.insert(QStringLiteral("fingers"), m_fingerStats);
    map.insert(QStringLiteral("fingerCount"), m_fingerStats.size());

    if (!m_fingerStats.isEmpty()) {
        QVariantMap weakest = m_fingerStats.first().toMap();
        for (const QVariant &value : m_fingerStats) {
            const QVariantMap entry = value.toMap();
            if (entry.value(QStringLiteral("score")).toDouble() >
                weakest.value(QStringLiteral("score")).toDouble())
                weakest = entry;
        }
        map.insert(QStringLiteral("weakestFinger"), weakest);
        map.insert(QStringLiteral("weakestFingerName"),
                   weakest.value(QStringLiteral("name")));
    }

    int hits = 0;
    int misses = 0;
    for (const QVariant &value : m_keyTotals) {
        const QVariantMap entry = value.toMap();
        hits += entry.value(QStringLiteral("hits")).toInt();
        misses += entry.value(QStringLiteral("misses")).toInt();
    }
    const int total = hits + misses;
    map.insert(QStringLiteral("keystrokes"), total);
    map.insert(QStringLiteral("accuracy"), total > 0 ? 100.0 * hits / total : 0.0);
    map.insert(QStringLiteral("mistakePairs"), pairsFromHash(m_mistakes));
    return map;
}

QVariantMap Diagnoser::diagnostic() const
{
    QVariantMap map;
    map.insert(QStringLiteral("done"), m_diagnosticDone);
    map.insert(QStringLiteral("started"), m_diagnosticStarted);
    map.insert(QStringLiteral("step"), m_diagnosticStep);
    map.insert(QStringLiteral("total"), diagnosticTotal());
    map.insert(QStringLiteral("title"), diagnosticTitle(m_diagnosticStep));
    map.insert(QStringLiteral("seconds"), diagnosticSeconds(m_diagnosticStep));
    map.insert(QStringLiteral("needed"), !m_diagnosticDone && !m_diagnosticStarted);
    map.insert(QStringLiteral("progress"),
               diagnosticTotal() > 0 ? double(m_diagnosticStep) / diagnosticTotal() : 0.0);
    return map;
}

QString Diagnoser::diagnosticTitle(int step) const
{
    switch (step) {
    case 0:
        return QStringLiteral("Home row baseline");
    case 1:
        return QStringLiteral("Reach and return");
    case 2:
        return QStringLiteral("Real text");
    case 3:
        return QStringLiteral("Speed burst");
    default:
        return QStringLiteral("Diagnostic complete");
    }
}

int Diagnoser::diagnosticSeconds(int step) const
{
    switch (step) {
    case 0:
        return 30;
    case 1:
        return 30;
    case 2:
        return 45;
    case 3:
        return 15;
    default:
        return 30;
    }
}

void Diagnoser::beginDiagnostic()
{
    m_diagnosticStarted = true;
    m_diagnosticStep = 0;
    m_diagnosticDone = false;
    saveState();
    emit changed();
}

void Diagnoser::completeDiagnosticStep()
{
    if (!m_diagnosticStarted)
        return;
    ++m_diagnosticStep;
    if (m_diagnosticStep >= diagnosticTotal()) {
        m_diagnosticStep = diagnosticTotal();
        m_diagnosticDone = true;
        m_diagnosticStarted = false;

        QVariantMap baseline;
        baseline.insert(QStringLiteral("at"), QDateTime::currentDateTimeUtc().toString(Qt::ISODate));
        baseline.insert(QStringLiteral("tests"), m_tests);
        baseline.insert(QStringLiteral("fingers"), m_fingerStats);
        baseline.insert(QStringLiteral("weakestFinger"),
                        profile().value(QStringLiteral("weakestFingerName")));
        m_baseline = baseline;
        if (m_store)
            m_store->setSetting(kBaseline, m_baseline);
    }
    saveState();
    emit changed();
}

QStringList Diagnoser::diagnosticWords(int step, WordList *words, int count, quint32 seed) const
{
    QStringList out;
    if (!words)
        return out;
    QRandomGenerator rng(seed);

    switch (step) {
    case 0: {
        static const QSet<QChar> home = {QLatin1Char('a'), QLatin1Char('s'), QLatin1Char('d'),
                                         QLatin1Char('f'), QLatin1Char('g'), QLatin1Char('h'),
                                         QLatin1Char('j'), QLatin1Char('k'), QLatin1Char('l')};
        out = words->generate(count, {QStringLiteral("a"), QStringLiteral("s"),
                                      QStringLiteral("d"), QStringLiteral("f")},
                              home, seed);
        break;
    }
    case 1: {
        // Force the reaches that most self-taught typists fake: T/Y and B/M.
        out = words->generate(count, {QStringLiteral("t"), QStringLiteral("y"),
                                      QStringLiteral("b"), QStringLiteral("m")},
                              words->letters(), seed);
        break;
    }
    case 2: {
        static const QStringList lines = {
            QStringLiteral("The quick brown fox jumps over the lazy dog."),
            QStringLiteral("Pack my box with five dozen liquor jugs."),
            QStringLiteral("How vexingly quick daft zebras jump!"),
            QStringLiteral("Sphinx of black quartz, judge my vow."),
            QStringLiteral("Two driven jocks help fax my big quiz."),
            QStringLiteral("The five boxing wizards jump quickly."),
            QStringLiteral("Bright vixens jump; dozy fowl quack."),
            QStringLiteral("Jackdaws love my big sphinx of quartz."),
        };
        while (out.size() < count) {
            const QString line = lines.at(int(rng.bounded(lines.size())));
            out.append(line.split(QLatin1Char(' '), Qt::SkipEmptyParts));
        }
        break;
    }
    case 3: {
        static const QStringList fast = {
            QStringLiteral("the"), QStringLiteral("and"), QStringLiteral("you"),
            QStringLiteral("that"), QStringLiteral("with"), QStringLiteral("for"),
            QStringLiteral("not"), QStringLiteral("have"), QStringLiteral("this"),
            QStringLiteral("but"), QStringLiteral("his"), QStringLiteral("from"),
            QStringLiteral("they"), QStringLiteral("say"), QStringLiteral("her"),
            QStringLiteral("she"), QStringLiteral("will"), QStringLiteral("one"),
            QStringLiteral("all"), QStringLiteral("would"), QStringLiteral("there"),
            QStringLiteral("their"), QStringLiteral("what"), QStringLiteral("out"),
        };
        while (out.size() < count)
            out.append(fast.at(int(rng.bounded(fast.size()))));
        break;
    }
    default:
        out = words->generate(count, {}, words->letters(), seed);
        break;
    }

    if (out.size() > count)
        out = out.mid(0, count);
    return out;
}

void Diagnoser::buildFingerStats()
{
    struct Accum {
        int hits = 0;
        int misses = 0;
        qint64 weightedMs = 0;
        int samples = 0;
        QHash<QString, double> keyMs;
        QHash<QString, int> keyMisses;
    };
    QHash<QString, Accum> accum;
    QVector<double> fingerMeans;

    for (const QVariant &value : m_keyTotals) {
        const QVariantMap map = value.toMap();
        const QString key = map.value(QStringLiteral("key")).toString();
        const QString finger = fingerIdFor(key);
        if (finger.isEmpty())
            continue;

        Accum &entry = accum[finger];
        const int hits = map.value(QStringLiteral("hits")).toInt();
        const int misses = map.value(QStringLiteral("misses")).toInt();
        const int samples = map.value(QStringLiteral("samples")).toInt();
        const double mean = map.value(QStringLiteral("emaMs")).toDouble();
        entry.hits += hits;
        entry.misses += misses;
        if (mean > 0 && samples > 0) {
            entry.weightedMs += qint64(mean * samples);
            entry.samples += samples;
            entry.keyMs.insert(key, mean);
        }
        if (misses > 0)
            entry.keyMisses.insert(key, misses);
    }

    for (auto it = accum.constBegin(); it != accum.constEnd(); ++it) {
        if (it.value().samples > 0)
            fingerMeans.append(double(it.value().weightedMs) / it.value().samples);
    }
    std::sort(fingerMeans.begin(), fingerMeans.end());
    if (!fingerMeans.isEmpty())
        m_medianFingerMs = fingerMeans.at(fingerMeans.size() / 2);
    if (m_medianFingerMs <= 0)
        m_medianFingerMs = 220.0;

    QVariantList out;
    static const QStringList order = {
        QStringLiteral("lp"), QStringLiteral("lr"), QStringLiteral("lm"), QStringLiteral("li"),
        QStringLiteral("thumb"), QStringLiteral("ri"), QStringLiteral("rm"), QStringLiteral("rr"),
        QStringLiteral("rp"),
    };

    for (const QString &finger : order) {
        if (!accum.contains(finger))
            continue;
        const Accum &entry = accum.value(finger);
        const int total = entry.hits + entry.misses;
        const double missRate = total > 0 ? double(entry.misses) / total : 0.0;
        const double meanMs = entry.samples > 0 ? double(entry.weightedMs) / entry.samples : 0.0;

        QStringList slowKeys;
        QVector<QPair<double, QString>> sorted;
        for (auto it = entry.keyMs.constBegin(); it != entry.keyMs.constEnd(); ++it)
            sorted.append({it.value(), it.key()});
        std::sort(sorted.begin(), sorted.end(), [](const auto &a, const auto &b) {
            return a.first > b.first;
        });
        for (int i = 0; i < sorted.size() && i < 3; ++i)
            slowKeys.append(sorted.at(i).second);

        const double score = meanMs > 0 ? meanMs / m_medianFingerMs + 3.0 * missRate : 0.0;

        QVariantMap map;
        map.insert(QStringLiteral("finger"), finger);
        map.insert(QStringLiteral("name"), fingerLabel(finger));
        map.insert(QStringLiteral("hand"), KeyMap::handForFinger(finger));
        map.insert(QStringLiteral("hits"), entry.hits);
        map.insert(QStringLiteral("misses"), entry.misses);
        map.insert(QStringLiteral("samples"), entry.samples);
        map.insert(QStringLiteral("meanMs"), meanMs);
        map.insert(QStringLiteral("missRate"), missRate * 100.0);
        map.insert(QStringLiteral("accuracy"), total > 0 ? 100.0 * entry.hits / total : 0.0);
        map.insert(QStringLiteral("score"), score);
        map.insert(QStringLiteral("keys"), slowKeys.join(QLatin1Char(' ')));
        map.insert(QStringLiteral("lessonId"), lessonForFinger(finger));
        out.append(map);
    }
    m_fingerStats = out;
}

void Diagnoser::buildDiagnoses()
{
    QVariantList found;
    QVariantMap prescription;
    int mistakes = 0;
    int pairs = 0;
    for (auto it = m_mistakes.constBegin(); it != m_mistakes.constEnd(); ++it) {
        mistakes += it.value();
        ++pairs;
    }

    if (!m_diagnosticDone) {
        const bool paused = m_diagnosticStarted && m_diagnosticStep > 0;
        QVariantMap map;
        map.insert(QStringLiteral("id"), QStringLiteral("diagnostic"));
        map.insert(QStringLiteral("severity"), 3);
        map.insert(QStringLiteral("title"), paused
                   ? QStringLiteral("Diagnostic paused at step %1").arg(m_diagnosticStep + 1)
                   : QStringLiteral("I have not met your hands yet"));
        map.insert(QStringLiteral("detail"),
                   paused
                   ? QStringLiteral("Finish the four short tests. Half a profile is enough "
                                    "to guess, and guessing is exactly what this coach avoids.")
                   : QStringLiteral("Run four short tests so I can hear how each finger moves, "
                                    "which reaches fail and where your speed actually leaks. "
                                    "Your lessons are chosen from that profile, not from a template."));
        map.insert(QStringLiteral("evidence"),
                   QStringLiteral("%1 of %2 steps done · about 2 minutes")
                       .arg(m_diagnosticStep).arg(diagnosticTotal()));
        map.insert(QStringLiteral("action"), paused ? QStringLiteral("Continue diagnostic")
                                                    : QStringLiteral("Start diagnostic"));
        map.insert(QStringLiteral("kind"), QStringLiteral("diagnostic"));
        found.append(map);

        prescription.insert(QStringLiteral("kind"), QStringLiteral("diagnostic"));
        prescription.insert(QStringLiteral("title"), paused
                           ? QStringLiteral("Finish your diagnostic")
                           : QStringLiteral("Start with a diagnostic"));
        prescription.insert(QStringLiteral("detail"),
                           QStringLiteral("Four short tests: home row, reaches, real text, "
                                          "speed burst. I will then prescribe your first drills."));
        prescription.insert(QStringLiteral("seconds"), 120);
        prescription.insert(QStringLiteral("keys"), QStringList());
        prescription.insert(QStringLiteral("lessonId"), QString());
        m_diagnoses = found;
        m_prescription = prescription;
        return;
    }

    // 1. Accuracy as the limiter. Speed is mostly a symptom here.
    int keystrokes = 0;
    int hits = 0;
    for (const QVariant &value : m_keyTotals) {
        const QVariantMap entry = value.toMap();
        hits += entry.value(QStringLiteral("hits")).toInt();
        keystrokes += entry.value(QStringLiteral("hits")).toInt();
        keystrokes += entry.value(QStringLiteral("misses")).toInt();
    }
    const int misses = qMax(0, keystrokes - hits);
    const double errorRate = keystrokes > 0 ? double(misses) / keystrokes : 0.0;

    if (errorRate > 0.03 && keystrokes >= 120) {
        QVariantMap map;
        map.insert(QStringLiteral("id"), QStringLiteral("accuracy"));
        map.insert(QStringLiteral("severity"), 3);
        map.insert(QStringLiteral("title"), QStringLiteral("Errors are capping your speed"));
        map.insert(QStringLiteral("detail"),
                   QStringLiteral("You are wrong on roughly 1 key in %1. Every miss costs "
                                  "a backspace and a hesitation, so the clock runs while "
                                  "your hands are not moving forward. Slow 10% until the "
                                  "error rate is under 1 in 30.")
                       .arg(qMax(2, int(1.0 / qMax(0.001, errorRate)))));
        map.insert(QStringLiteral("evidence"),
                   QStringLiteral("%1% accuracy across %2 keystrokes")
                       .arg(100.0 - errorRate * 100.0, 0, 'f', 1)
                       .arg(keystrokes));
        map.insert(QStringLiteral("action"), QStringLiteral("Accuracy repair drill"));
        map.insert(QStringLiteral("kind"), QStringLiteral("drill"));
        map.insert(QStringLiteral("lessonId"), QStringLiteral("weak-keys"));
        found.append(map);
    }

    // 2. The slowest finger, with real numbers and the keys it owns.
    if (!m_fingerStats.isEmpty()) {
        QVariantMap weakest = m_fingerStats.first().toMap();
        for (const QVariant &value : m_fingerStats) {
            const QVariantMap entry = value.toMap();
            if (entry.value(QStringLiteral("score")).toDouble() >
                weakest.value(QStringLiteral("score")).toDouble())
                weakest = entry;
        }
        const double meanMs = weakest.value(QStringLiteral("meanMs")).toDouble();
        const double missRate = weakest.value(QStringLiteral("missRate")).toDouble();
        if (meanMs > m_medianFingerMs * 1.12 || missRate > 4.0) {
            QVariantMap map;
            map.insert(QStringLiteral("id"), QStringLiteral("finger:") +
                       weakest.value(QStringLiteral("finger")).toString());
            map.insert(QStringLiteral("severity"), missRate > 6.0 ? 3 : 2);
            map.insert(QStringLiteral("title"),
                       QStringLiteral("%1 is your weak link")
                           .arg(weakest.value(QStringLiteral("name")).toString()));
            QString detail = QStringLiteral("It takes %1 ms per key against a %2 ms median")
                                 .arg(int(meanMs))
                                 .arg(int(m_medianFingerMs));
            if (missRate > 0.5)
                detail += QStringLiteral(" and misses %1% of its presses")
                              .arg(missRate, 0, 'f', 1);
            detail += QStringLiteral(". Train it in isolation once, then inside words so "
                                     "the correction survives real typing.");
            map.insert(QStringLiteral("detail"), detail);
            map.insert(QStringLiteral("evidence"),
                       QStringLiteral("Keys: %1").arg(weakest.value(QStringLiteral("keys")).toString()));
            map.insert(QStringLiteral("action"), QStringLiteral("Finger isolation drill"));
            map.insert(QStringLiteral("kind"), QStringLiteral("drill"));
            map.insert(QStringLiteral("keys"),
                       KeyMap::keysForFinger(weakest.value(QStringLiteral("finger")).toString()));
            map.insert(QStringLiteral("lessonId"), weakest.value(QStringLiteral("lessonId")));
            found.append(map);
            if (!prescription.contains(QStringLiteral("kind"))) {
                prescription.insert(QStringLiteral("kind"), QStringLiteral("drill"));
                prescription.insert(QStringLiteral("title"), map.value(QStringLiteral("title")));
                prescription.insert(QStringLiteral("detail"), detail);
                prescription.insert(QStringLiteral("keys"), map.value(QStringLiteral("keys")));
                prescription.insert(QStringLiteral("lessonId"), map.value(QStringLiteral("lessonId")));
                prescription.insert(QStringLiteral("seconds"), 45);
            }
        }
    }

    // 3. Specific finger substitutions: "you meant h, you pressed j".
    if (!m_mistakes.isEmpty()) {
        QString bestPair;
        int bestCount = 0;
        for (auto it = m_mistakes.constBegin(); it != m_mistakes.constEnd(); ++it) {
            if (it.value() > bestCount) {
                bestCount = it.value();
                bestPair = it.key();
            }
        }
        const QStringList parts = bestPair.split(QLatin1Char('>'));
        if (parts.size() == 2 && bestCount >= 2) {
            const QString expected = parts.at(0);
            const QString typed = parts.at(1);
            QVariantMap map;
            map.insert(QStringLiteral("id"), QStringLiteral("pair:") + bestPair);
            map.insert(QStringLiteral("severity"), bestCount >= 5 ? 3 : 2);
            map.insert(QStringLiteral("title"),
                       QStringLiteral("You type %1 for %2")
                           .arg(keyLabel(typed), keyLabel(expected)));
            map.insert(QStringLiteral("detail"),
                       QStringLiteral("This is a finger-address error, not a knowledge "
                                      "error. %1 owns %2; %3 owns %4. Practise the pair "
                                      "slowly until the right finger arrives first.")
                           .arg(fingerLabel(fingerIdFor(expected)), keyLabel(expected),
                                fingerLabel(fingerIdFor(typed)), keyLabel(typed)));
            map.insert(QStringLiteral("evidence"),
                       QStringLiteral("%1 times in your history").arg(bestCount));
            map.insert(QStringLiteral("action"),
                       QStringLiteral("Isolate %1 and %2").arg(keyLabel(expected), keyLabel(typed)));
            map.insert(QStringLiteral("kind"), QStringLiteral("drill"));
            map.insert(QStringLiteral("keys"), QStringList{expected, typed});
            map.insert(QStringLiteral("lessonId"),
                       lessonForFinger(fingerIdFor(expected)));
            found.append(map);
            if (!prescription.contains(QStringLiteral("kind"))) {
                prescription.insert(QStringLiteral("kind"), QStringLiteral("drill"));
                prescription.insert(QStringLiteral("title"), map.value(QStringLiteral("title")));
                prescription.insert(QStringLiteral("detail"), map.value(QStringLiteral("detail")));
                prescription.insert(QStringLiteral("keys"), map.value(QStringLiteral("keys")));
                prescription.insert(QStringLiteral("lessonId"), map.value(QStringLiteral("lessonId")));
                prescription.insert(QStringLiteral("seconds"), 40);
            }
        }
    }

    // 4. Slow transitions between keys.
    if (m_bigrams.size() >= 3) {
        QString bestPair;
        double bestMean = 0;
        int bestSamples = 0;
        for (auto it = m_bigrams.constBegin(); it != m_bigrams.constEnd(); ++it) {
            if (it.value().second < 2)
                continue;
            const double mean = double(it.value().first) / it.value().second;
            if (mean > bestMean) {
                bestMean = mean;
                bestPair = it.key();
                bestSamples = it.value().second;
            }
        }
        const QStringList parts = bestPair.split(QLatin1Char('>'));
        if (parts.size() == 2 && bestMean > 0) {
            const QString from = parts.at(0);
            const QString to = parts.at(1);
            QVariantMap map;
            map.insert(QStringLiteral("id"), QStringLiteral("bigram:") + bestPair);
            map.insert(QStringLiteral("severity"), bestMean > 420 ? 3 : 2);
            map.insert(QStringLiteral("title"),
                       QStringLiteral("%1 to %2 is a slow transition")
                           .arg(keyLabel(from), keyLabel(to)));
            map.insert(QStringLiteral("detail"),
                       QStringLiteral("The gap between these two keys is %1 ms. That is "
                                      "your hands hesitating, not your brain. Drill the "
                                      "pair inside words so it becomes one motion.")
                           .arg(int(bestMean)));
            map.insert(QStringLiteral("evidence"),
                       QStringLiteral("%1 timed transitions").arg(bestSamples));
            map.insert(QStringLiteral("action"), QStringLiteral("Transition drill"));
            map.insert(QStringLiteral("kind"), QStringLiteral("drill"));
            map.insert(QStringLiteral("keys"), QStringList{from, to});
            map.insert(QStringLiteral("lessonId"), QStringLiteral("chunks"));
            found.append(map);
            if (!prescription.contains(QStringLiteral("kind"))) {
                prescription.insert(QStringLiteral("kind"), QStringLiteral("drill"));
                prescription.insert(QStringLiteral("title"), map.value(QStringLiteral("title")));
                prescription.insert(QStringLiteral("detail"), map.value(QStringLiteral("detail")));
                prescription.insert(QStringLiteral("keys"), map.value(QStringLiteral("keys")));
                prescription.insert(QStringLiteral("lessonId"), QStringLiteral("chunks"));
                prescription.insert(QStringLiteral("seconds"), 40);
            }
        }
    }

    // 5. Healthy state still needs a direction.
    if (found.isEmpty()) {
        QVariantMap map;
        map.insert(QStringLiteral("id"), QStringLiteral("healthy"));
        map.insert(QStringLiteral("severity"), 1);
        map.insert(QStringLiteral("title"), QStringLiteral("No single bottleneck stands out"));
        map.insert(QStringLiteral("detail"),
                   QStringLiteral("Your fingers are moving at a similar pace. The next "
                                  "gains come from bigger chunks and longer clean runs, "
                                  "not from hunting one weak key."));
        map.insert(QStringLiteral("evidence"),
                   QStringLiteral("%1 tests analysed").arg(m_tests));
        map.insert(QStringLiteral("action"), QStringLiteral("Common word drill"));
        map.insert(QStringLiteral("kind"), QStringLiteral("drill"));
        map.insert(QStringLiteral("keys"), QStringList());
        map.insert(QStringLiteral("lessonId"), QStringLiteral("common-words"));
        found.append(map);
    }

    std::sort(found.begin(), found.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(QStringLiteral("severity")).toInt() >
               b.toMap().value(QStringLiteral("severity")).toInt();
    });

    m_diagnoses = found;
    if (!prescription.contains(QStringLiteral("kind"))) {
        const QVariantMap top = found.first().toMap();
        prescription.insert(QStringLiteral("kind"), QStringLiteral("drill"));
        prescription.insert(QStringLiteral("title"), top.value(QStringLiteral("title")));
        prescription.insert(QStringLiteral("detail"), top.value(QStringLiteral("detail")));
        prescription.insert(QStringLiteral("keys"), top.value(QStringLiteral("keys")));
        prescription.insert(QStringLiteral("lessonId"), top.value(QStringLiteral("lessonId")));
        prescription.insert(QStringLiteral("seconds"), 40);
    }
    prescription.insert(QStringLiteral("diagnosticDone"), m_diagnosticDone);
    prescription.insert(QStringLiteral("weakestFinger"), profile().value(QStringLiteral("weakestFingerName")));
    prescription.insert(QStringLiteral("mistakePairs"), pairs);
    prescription.insert(QStringLiteral("mistakes"), mistakes);
    m_prescription = prescription;
}

void Diagnoser::saveState()
{
    if (!m_store)
        return;
    m_store->setSetting(kDone, m_diagnosticDone);
    m_store->setSetting(kStarted, m_diagnosticStarted);
    m_store->setSetting(kStep, m_diagnosticStep);
    m_store->setSetting(kTests, m_tests);
}

void Diagnoser::saveAggregates()
{
    if (!m_store)
        return;
    m_store->setSetting(kMistakes, pairsFromHash(m_mistakes));
    m_store->setSetting(kBigrams, pairsFromBigrams(m_bigrams));
    m_store->setSetting(kTests, m_tests);
}
