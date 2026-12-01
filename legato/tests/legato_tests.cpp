#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <QtTest>

#include "coach.h"
#include "curriculum.h"
#include "diagnostics.h"
#include "keymap.h"
#include "metrics.h"
#include "statsstore.h"
#include "theme.h"
#include "trainer.h"
#include "translator.h"
#include "typingengine.h"
#include "wordlist.h"

namespace {
QVariantMap sampleTest(double wpm = 60.0, double accuracy = 98.0)
{
    QVariantMap key;
    key.insert(QStringLiteral("key"), QStringLiteral("a"));
    key.insert(QStringLiteral("hits"), 20);
    key.insert(QStringLiteral("misses"), 0);
    key.insert(QStringLiteral("meanMs"), 230.0);
    key.insert(QStringLiteral("bestMs"), 190.0);
    key.insert(QStringLiteral("timingSamples"), 20);

    QVariantList keys;
    keys.append(key);

    QVariantMap result;
    result.insert(QStringLiteral("mode"), QStringLiteral("time"));
    result.insert(QStringLiteral("modeKey"), QStringLiteral("time:60"));
    result.insert(QStringLiteral("durationMs"), 60000.0);
    result.insert(QStringLiteral("durationSetting"), 60);
    result.insert(QStringLiteral("wordCount"), 60);
    result.insert(QStringLiteral("wpm"), wpm);
    result.insert(QStringLiteral("rawWpm"), wpm + 4);
    result.insert(QStringLiteral("accuracy"), accuracy);
    result.insert(QStringLiteral("consistency"), 82.0);
    result.insert(QStringLiteral("correctChars"), int(wpm * 5));
    result.insert(QStringLiteral("totalChars"), int(wpm * 5 + 8));
    result.insert(QStringLiteral("errors"), 8);
    result.insert(QStringLiteral("valid"), true);
    result.insert(QStringLiteral("keyStats"), keys);
    return result;
}

void writeFile(const QString &path, const QByteArray &contents)
{
    QFile file(path);
    QVERIFY(file.open(QIODevice::WriteOnly));
    file.write(contents);
}
} // namespace

class LegatoTests : public QObject {
    Q_OBJECT

private slots:
    void metricsUseCorrectCharacterMath()
    {
        QVERIFY(qAbs(Metrics::wpm(300, 60000) - 60.0) < 0.0001);
        QVERIFY(qAbs(Metrics::rawWpm(308, 60000) - 61.6) < 0.0001);
        QCOMPARE(Metrics::accuracy(98, 100), 98.0);
        QCOMPARE(Metrics::accuracy(0, 0), 0.0);
        QCOMPARE(Metrics::wpm(100, 0), 0.0);
    }

    void consistencyRewardsSteadySeconds()
    {
        const double steady = Metrics::consistency({60, 60, 60, 60, 60});
        const double spiky = Metrics::consistency({30, 90, 40, 80, 20});
        QVERIFY(steady > 99.0);
        QVERIFY(spiky < steady);
        QVERIFY(spiky >= 0.0);
    }

    void wordListLoadsAndGenerates()
    {
        const QString path = QFINDTESTDATA("../src/data/english.txt");
        QVERIFY2(!path.isEmpty(), "word list not found");

        WordList words;
        QVERIFY(words.load(path));
        QVERIFY(words.size() > 8000);

        const QStringList generated = words.generate(200, {}, {}, 42);
        QCOMPARE(generated.size(), 200);
        for (const QString &word : generated)
            QVERIFY(!word.isEmpty());

        // The same seed is reproducible, which keeps a drill restartable.
        QCOMPARE(words.generate(10, {}, {}, 7), words.generate(10, {}, {}, 7));

        const QStringList chunks = words.generateChunks(30, {"t"}, {}, 5);
        QCOMPARE(chunks.size(), 30);
        for (const QString &chunk : chunks)
            QVERIFY(chunk.size() == 2 || chunk.size() == 3);
    }

    void engineCountsWordsSpacesAndMistakes()
    {
        TypingEngine engine;
        engine.setWords({"the", "quick"}, "words", 0);
        engine.start();

        engine.typeChar("t");
        engine.typeChar("h");
        engine.typeChar("e");
        QCOMPARE(engine.currentChar(), 3);
        QCOMPARE(engine.correctChars(), 3);
        QCOMPARE(engine.currentWord(), 0);

        engine.space();
        QCOMPARE(engine.currentWord(), 1);
        QCOMPARE(engine.correctChars(), 4); // the correct separating space
        QCOMPARE(engine.liveAccuracy(), 100.0);

        engine.typeChar("q");
        engine.typeChar("u");
        engine.typeChar("i");
        engine.typeChar("k");
        QCOMPARE(engine.correctChars(), 7); // q, u, i correct; k is not c
        QCOMPARE(engine.totalKeystrokes(), 8);
        QCOMPARE(engine.correctKeystrokes(), 7);
        QVERIFY(qAbs(engine.liveAccuracy() - 87.5) < 0.001);

        engine.backspace();
        QCOMPARE(engine.typedWords().at(1), QStringLiteral("qui"));
        QCOMPARE(engine.currentChar(), 3);

        const QVector<TypingEngine::KeySample> samples = engine.keySamples();
        QVERIFY(!samples.isEmpty());
        bool sawSpace = false;
        for (const auto &sample : samples)
            if (sample.key == QStringLiteral("space"))
                sawSpace = true;
        QVERIFY(sawSpace);
    }

    void engineFinishesLastWordAutomatically()
    {
        TypingEngine engine;
        engine.setWords({"hi"}, "words", 0);
        engine.start();
        engine.typeChar("h");
        QCOMPARE(engine.state(), TypingEngine::State::Running);
        engine.typeChar("i");
        QCOMPARE(engine.state(), TypingEngine::State::Finished);
        const QVariantMap result = engine.resultMap();
        QCOMPARE(result.value(QStringLiteral("wordCount")).toInt(), 1);
        QVERIFY(result.value(QStringLiteral("durationMs")).toDouble() >= 0);
    }

    void pausingMarksARunInvalid()
    {
        TypingEngine engine;
        engine.setWords({"one"}, "words", 0);
        engine.start();
        engine.pause();
        QCOMPARE(engine.state(), TypingEngine::State::Paused);
        QVERIFY(!engine.isValid());
        engine.resume();
        engine.typeChar("o");
        QCOMPARE(engine.state(), TypingEngine::State::Running);
        QVERIFY(!engine.isValid());
    }

    void trainerFindsWeakKeysAndUnlocksLetters()
    {
        const QString path = QFINDTESTDATA("../src/data/english.txt");
        QVERIFY(!path.isEmpty());
        WordList words;
        QVERIFY(words.load(path));

        Trainer trainer(&words);
        QCOMPARE(trainer.unlockedLetters().size(), 7);

        QVariantList totals;
        auto add = [&totals](const QString &key, int ema, int misses) {
            QVariantMap map;
            map.insert(QStringLiteral("key"), key);
            map.insert(QStringLiteral("hits"), 100);
            map.insert(QStringLiteral("misses"), misses);
            map.insert(QStringLiteral("samples"), 10);
            map.insert(QStringLiteral("emaMs"), ema);
            map.insert(QStringLiteral("bestMs"), 200);
            totals.append(map);
        };
        for (const QString &key : {QStringLiteral("a"), QStringLiteral("s"), QStringLiteral("d"),
                                   QStringLiteral("f"), QStringLiteral("j"), QStringLiteral("k"),
                                   QStringLiteral("l")})
            add(key, key == QStringLiteral("a") ? 500 : 210, key == QStringLiteral("a") ? 10 : 0);

        trainer.load(totals);
        QCOMPARE(trainer.weakKeys(1).value(0), QStringLiteral("a"));
        QVERIFY(trainer.unlockedLetters().contains(QStringLiteral("e")));

        const QStringList drill = trainer.generateDrill(50, {"a"}, 3);
        QCOMPARE(drill.size(), 50);
    }

    void coachPicksOneNextAction()
    {
        Coach coach;

        QVariantMap empty;
        empty.insert(QStringLiteral("count"), 0);
        QVariantMap baseline = coach.evaluate(empty, {}, 25);
        QCOMPARE(baseline.value(QStringLiteral("recommendation")).toMap()
                     .value(QStringLiteral("action")).toString(),
                 QStringLiteral("baseline"));

        QVariantMap lowAccuracy;
        lowAccuracy.insert(QStringLiteral("count"), 4);
        lowAccuracy.insert(QStringLiteral("avgWpm"), 62.0);
        lowAccuracy.insert(QStringLiteral("avgAccuracy"), 94.0);
        lowAccuracy.insert(QStringLiteral("avgConsistency"), 80.0);
        lowAccuracy.insert(QStringLiteral("bestWpm"), 70.0);
        lowAccuracy.insert(QStringLiteral("daysSincePb"), 3);
        lowAccuracy.insert(QStringLiteral("weakScore"), 0.0);
        QVariantMap accuracy = coach.evaluate(lowAccuracy, {}, 25);
        QCOMPARE(accuracy.value(QStringLiteral("recommendation")).toMap()
                     .value(QStringLiteral("action")).toString(),
                 QStringLiteral("accuracy"));

        QVariantMap weak = lowAccuracy;
        weak.insert(QStringLiteral("avgAccuracy"), 99.0);
        weak.insert(QStringLiteral("weakScore"), 1.5);
        QVariantMap drill = coach.evaluate(weak, {"x", "q"}, 25);
        QCOMPARE(drill.value(QStringLiteral("recommendation")).toMap()
                     .value(QStringLiteral("action")).toString(),
                 QStringLiteral("drill"));

        QCOMPARE(Coach::levelForWpm(39), 0);
        QCOMPARE(Coach::levelForWpm(60), 2);
        QCOMPARE(Coach::levelForWpm(150), 5);
        QCOMPARE(Coach::levelTarget(5), 150);
        QCOMPARE(drill.value(QStringLiteral("plan")).toList().isEmpty(), false);
    }

    void storeSavesQueriesAndClears()
    {
        QTemporaryDir dir;
        StatsStore store(dir.path() + "/legato.db");
        QVERIFY(store.open());
        QCOMPARE(store.bestWpm(QStringLiteral("time:60")), 0.0);

        QVariantMap first = sampleTest(61.0, 98.0);
        QVERIFY(store.saveTest(first, true));

        QVariantMap second = sampleTest(58.0, 96.0);
        second.insert(QStringLiteral("modeKey"), QStringLiteral("time:60"));
        QVERIFY(store.saveTest(second, false));

        QCOMPARE(store.bestWpm(QStringLiteral("time:60")), 61.0);
        const QVariantMap summary = store.summary(30);
        QCOMPARE(summary.value(QStringLiteral("count")).toInt(), 2);
        QVERIFY(summary.value(QStringLiteral("avgWpm")).toDouble() > 59.0);
        QCOMPARE(store.recentTests(5).size(), 2);
        QCOMPARE(store.personalBests().size(), 1);

        QVariantList totals;
        QVariantMap total;
        total.insert(QStringLiteral("key"), QStringLiteral("a"));
        total.insert(QStringLiteral("hits"), 12);
        total.insert(QStringLiteral("misses"), 1);
        total.insert(QStringLiteral("samples"), 8);
        total.insert(QStringLiteral("emaMs"), 240.0);
        total.insert(QStringLiteral("bestMs"), 200.0);
        totals.append(total);
        QVERIFY(store.saveKeyTotals(totals));
        QCOMPARE(store.keyTotals().size(), 1);

        QVERIFY(store.setSetting(QStringLiteral("duration"), 60));
        QCOMPARE(store.setting(QStringLiteral("duration")).toInt(), 60);
        QVERIFY(store.setSetting(QStringLiteral("punctuation"), true));
        QCOMPARE(store.setting(QStringLiteral("punctuation")).toBool(), true);
        QVERIFY(store.setSetting(QStringLiteral("mode"), QStringLiteral("words")));
        QCOMPARE(store.setting(QStringLiteral("mode")).toString(), QStringLiteral("words"));

        QVERIFY(store.clearHistory());
        QCOMPARE(store.summary(30).value(QStringLiteral("count")).toInt(), 0);
        QCOMPARE(store.keyTotals().size(), 0);
        QCOMPARE(store.setting(QStringLiteral("duration")).toInt(), 60);
    }

    void themeFollowsAccentAndRoundingFallback()
    {
        QTemporaryDir dir;
        Theme fallback(dir.path());
        QCOMPARE(fallback.accent(), QStringLiteral("#FFD60A"));
        QCOMPARE(fallback.accentForeground(), QStringLiteral("black"));

        QDir(dir.path()).mkpath("theme");
        writeFile(dir.path() + "/theme/colors.toml", "accent = \"#112233\"\n");
        Theme dark(dir.path());
        QCOMPARE(dark.accent(), QStringLiteral("#112233"));
        QCOMPARE(dark.accentForeground(), QStringLiteral("white"));
    }

    void translatorFallsBackAndFollowsOmarchyLanguage()
    {
        QTemporaryDir dir;
        Translator fallback(dir.path() + "/language", dir.path());
        QCOMPARE(fallback.language(), QStringLiteral("en"));
        QVERIFY(fallback.translate("Main", "Save").isNull());

        writeFile(dir.path() + "/language", "pt-BR\n");
        writeFile(dir.path() + "/pt.json", R"({"Save": "Guardar", "Open": "Abrir"})");
        writeFile(dir.path() + "/pt-BR.json", R"({"Save": "Salvar"})");
        Translator translator(dir.path() + "/language", dir.path());
        QCOMPARE(translator.language(), QStringLiteral("pt-BR"));
        QCOMPARE(translator.translate("Main", "Save"), QStringLiteral("Salvar"));
        QCOMPARE(translator.translate("Main", "Open"), QStringLiteral("Abrir"));
        QVERIFY(translator.translate("Main", "Quit").isNull());

        writeFile(dir.path() + "/en.json", R"({"%n clips": {"one": "%n clip", "other": "%n clips"}})");
        writeFile(dir.path() + "/ru.json", R"({"%n clips": {"one": "%n клип", "few": "%n клипа", "many": "%n клипов", "other": "%n клипа"}})");
        writeFile(dir.path() + "/language", "ru\n");
        Translator russian(dir.path() + "/language", dir.path());
        QCOMPARE(russian.translate("Main", "%n clips", nullptr, 21), QStringLiteral("%n клип"));
        QCOMPARE(russian.translate("Main", "%n clips", nullptr, 22), QStringLiteral("%n клипа"));
        QCOMPARE(russian.translate("Main", "%n clips", nullptr, 25), QStringLiteral("%n клипов"));
        QCOMPARE(Translator::pluralCategory("ar", 11), QStringLiteral("many"));
        QCOMPARE(Translator::pluralCategory("ja", 1), QStringLiteral("other"));
    }

    void keyMapAndCurriculumHintsAgree()
    {
        // The lesson and the diagnosis share one physical map.
        QCOMPARE(KeyMap::fingerForKey(QLatin1Char('f')), QStringLiteral("li"));
        QCOMPARE(KeyMap::fingerForKey(QLatin1Char('j')), QStringLiteral("ri"));
        QCOMPARE(KeyMap::fingerForKey(QLatin1Char('a')), QStringLiteral("lp"));
        QCOMPARE(KeyMap::fingerForKey(QLatin1Char('m')), QStringLiteral("ri"));
        QCOMPARE(KeyMap::fingerForKey(QLatin1Char(' ')), QStringLiteral("thumb"));
        QCOMPARE(KeyMap::physicalKey(QLatin1Char('?')), QLatin1Char('/'));
        QVERIFY(KeyMap::needsShift(QLatin1Char('A')));
        QVERIFY(KeyMap::needsShift(QLatin1Char('?')));
        QVERIFY(!KeyMap::needsShift(QLatin1Char('a')));
        QVERIFY(KeyMap::keysForFinger(QStringLiteral("lr")).contains(QStringLiteral("w")));

        const QString path = QFINDTESTDATA("../src/data/english.txt");
        QVERIFY(!path.isEmpty());
        WordList words;
        QVERIFY(words.load(path));

        QTemporaryDir dir;
        StatsStore store(dir.path() + "/legato.db");
        QVERIFY(store.open());

        Curriculum curriculum(&words);
        curriculum.load(&store);
        QCOMPARE(curriculum.totalLessons(), 29);
        QCOMPARE(curriculum.levels().size(), 6);

        // The keys around the letters have fingers too.
        QCOMPARE(KeyMap::fingerForNamed(QStringLiteral("space")), QStringLiteral("thumb"));
        QCOMPARE(KeyMap::fingerForNamed(QStringLiteral("backspace")), QStringLiteral("rp"));
        QCOMPARE(KeyMap::fingerForNamed(QStringLiteral("tab")), QStringLiteral("lp"));
        QVERIFY(KeyMap::isNamedKey(QStringLiteral("enter")));
        const QVariantMap bs = curriculum.fingerHint(QStringLiteral("backspace"));
        QCOMPARE(bs.value(QStringLiteral("finger")).toString(), QStringLiteral("rp"));
        QVERIFY(bs.value(QStringLiteral("control")).toBool());
        QCOMPARE(curriculum.indexOfId(QStringLiteral("edit-keys")), 2);

        const QVariantMap shiftHint = curriculum.fingerHint(QStringLiteral("F"));
        QCOMPARE(shiftHint.value(QStringLiteral("finger")).toString(), QStringLiteral("li"));
        QCOMPARE(shiftHint.value(QStringLiteral("fingerName")).toString(), QStringLiteral("Left index"));
        QVERIFY(shiftHint.value(QStringLiteral("shift")).toBool());
        QCOMPARE(shiftHint.value(QStringLiteral("shiftFingerName")).toString(), QStringLiteral("Right pinky"));

        const QVariantMap plainHint = curriculum.fingerHint(QStringLiteral("m"));
        QVERIFY(!plainHint.value(QStringLiteral("shift")).toBool());

        const QVariantMap spaceHint = curriculum.fingerHint(QStringLiteral("space"));
        QCOMPARE(spaceHint.value(QStringLiteral("finger")).toString(), QStringLiteral("thumb"));
    }

    void curriculumGatesLessonsAndPersistsProgress()
    {
        const QString path = QFINDTESTDATA("../src/data/english.txt");
        QVERIFY(!path.isEmpty());
        WordList words;
        QVERIFY(words.load(path));

        QTemporaryDir dir;
        StatsStore store(dir.path() + "/legato.db");
        QVERIFY(store.open());

        Curriculum curriculum(&words);
        curriculum.load(&store);
        QCOMPARE(curriculum.completedCount(), 0);
        QVERIFY(curriculum.isUnlocked(0));
        QVERIFY(!curriculum.isUnlocked(1));
        QVERIFY(curriculum.recommendedIndex() >= 0);

        // A clean but slow run passes stage 1: accuracy opens the next lesson.
        QVERIFY(curriculum.recordResult(0, 12.0, 99.0, 80.0));
        QVERIFY(curriculum.isUnlocked(1));
        QCOMPARE(curriculum.completedCount(), 1);
        const QVariantMap first = curriculum.lessonMap(0);
        QCOMPARE(first.value(QStringLiteral("status")).toString(), QStringLiteral("passed"));

        // The star target is a target, not a second gate.
        QVERIFY(curriculum.recordResult(0, 30.0, 99.0, 80.0));
        QCOMPARE(curriculum.lessonMap(0).value(QStringLiteral("status")).toString(),
                 QStringLiteral("mastered"));
        QVERIFY(curriculum.lessonMap(0).value(QStringLiteral("aimMet")).toBool());

        // A miss does not open anything, even at speed.
        QVERIFY(!curriculum.recordResult(1, 90.0, 60.0, 80.0));
        QVERIFY(!curriculum.isUnlocked(2));
        QCOMPARE(curriculum.lessonMap(1).value(QStringLiteral("attempts")).toInt(), 1);

        // Progress is durable, so a restart resumes where the coach left off.
        Curriculum reloaded(&words);
        reloaded.load(&store);
        QCOMPARE(reloaded.completedCount(), 1);
        QVERIFY(reloaded.isUnlocked(1));
        QCOMPARE(reloaded.indexOfId(QStringLiteral("home")), 1);
        QCOMPARE(reloaded.nextLessonIndex(0), 1);
    }

    void curriculumBuildsFocusedDrillsAndPlacement()
    {
        const QString path = QFINDTESTDATA("../src/data/english.txt");
        QVERIFY(!path.isEmpty());
        WordList words;
        QVERIFY(words.load(path));

        QTemporaryDir dir;
        StatsStore store(dir.path() + "/legato.db");
        QVERIFY(store.open());

        Curriculum curriculum(&words);
        curriculum.load(&store);

        const QStringList drill = curriculum.buildDrill(1, 40, {}, 9);
        QCOMPARE(drill.size(), 40);
        for (const QString &token : drill)
            QVERIFY(!token.isEmpty());
        // Same seed, same drill: restarting must not reshuffle the lesson.
        QCOMPARE(curriculum.buildDrill(1, 40, {}, 9), drill);

        // Adaptive lessons accept the diagnostic's focus keys.
        const int weakIndex = curriculum.indexOfId(QStringLiteral("weak-keys"));
        QVERIFY(weakIndex >= 0);
        const QStringList adaptive = curriculum.buildDrill(weakIndex, 30,
                                                           {QStringLiteral("t"), QStringLiteral("y")}, 4);
        QCOMPARE(adaptive.size(), 30);

        // Placement only unlocks what it can prove, and distrusts low accuracy.
        QCOMPARE(curriculum.unlockFromPlacement(85.0, 99.0), 5);
        QVERIFY(curriculum.isUnlocked(curriculum.indexOfId(QStringLiteral("look-ahead"))));
        QVERIFY(!curriculum.isUnlocked(curriculum.indexOfId(QStringLiteral("record"))));
        QCOMPARE(curriculum.unlockFromPlacement(10.0, 99.0), 5); // never demotes
        QCOMPARE(curriculum.unlockFromPlacement(140.0, 70.0), 5); // accuracy veto

        // Locked lessons still explain why.
        const QVariantMap locked = curriculum.lessonMap(curriculum.indexOfId(QStringLiteral("record")));
        QCOMPARE(locked.value(QStringLiteral("unlocked")).toBool(), false);
        QVERIFY(!locked.value(QStringLiteral("lockReason")).toString().isEmpty());
    }

    void diagnoserFindsWeakFingerAndPrescribesIt()
    {
        const QString path = QFINDTESTDATA("../src/data/english.txt");
        QVERIFY(!path.isEmpty());
        WordList words;
        QVERIFY(words.load(path));

        QTemporaryDir dir;
        StatsStore store(dir.path() + "/legato.db");
        QVERIFY(store.open());

        Diagnoser diagnoser;
        diagnoser.load(&store);

        auto keyTotal = [](const QString &key, int hits, int misses, double mean) {
            QVariantMap map;
            map.insert(QStringLiteral("key"), key);
            map.insert(QStringLiteral("hits"), hits);
            map.insert(QStringLiteral("misses"), misses);
            map.insert(QStringLiteral("samples"), hits);
            map.insert(QStringLiteral("emaMs"), mean);
            return map;
        };

        QVariantList totals;
        // Every other finger moves at ~210 ms; left ring is far slower.
        totals.append(keyTotal(QStringLiteral("a"), 40, 0, 210));
        totals.append(keyTotal(QStringLiteral("s"), 40, 4, 520));
        totals.append(keyTotal(QStringLiteral("d"), 40, 0, 205));
        totals.append(keyTotal(QStringLiteral("f"), 40, 0, 200));
        totals.append(keyTotal(QStringLiteral("j"), 40, 0, 208));
        totals.append(keyTotal(QStringLiteral("k"), 40, 0, 211));
        totals.append(keyTotal(QStringLiteral("l"), 40, 0, 209));
        totals.append(keyTotal(QStringLiteral("space"), 60, 0, 190));

        QVariantMap summary;
        summary.insert(QStringLiteral("count"), 1);
        diagnoser.refresh(totals, summary);

        const QVariantMap profile = diagnoser.profile();
        QVERIFY(profile.value(QStringLiteral("fingers")).toList().size() >= 6);
        QCOMPARE(profile.value(QStringLiteral("weakestFingerName")).toString(),
                 QStringLiteral("Left ring"));
        QCOMPARE(profile.value(QStringLiteral("keystrokes")).toInt(), 40 * 7 + 60 + 4);

        // The weak finger produces a diagnosis and a matching prescription.
        bool sawWeakFinger = false;
        const QVariantList diagnoses = diagnoser.diagnoses();
        for (const QVariant &entry : diagnoses) {
            const QVariantMap map = entry.toMap();
            if (map.value(QStringLiteral("id")).toString() == QStringLiteral("finger:lr")) {
                sawWeakFinger = true;
                QCOMPARE(map.value(QStringLiteral("lessonId")).toString(), QStringLiteral("wo"));
                QVERIFY(map.value(QStringLiteral("keys")).toStringList().contains(QStringLiteral("s")));
            }
        }
        QVERIFY(sawWeakFinger);
        QCOMPARE(diagnoser.prescription().value(QStringLiteral("lessonId")).toString(),
                 QStringLiteral("wo"));
        QVERIFY(diagnoser.prescription().value(QStringLiteral("diagnosticDone")).toBool());
    }

    void diagnosticRunsFourStepsAndPersists()
    {
        const QString path = QFINDTESTDATA("../src/data/english.txt");
        QVERIFY(!path.isEmpty());
        WordList words;
        QVERIFY(words.load(path));

        QTemporaryDir dir;
        StatsStore store(dir.path() + "/legato.db");
        QVERIFY(store.open());

        Diagnoser diagnoser;
        diagnoser.load(&store);
        QVERIFY(!diagnoser.diagnosticDone());

        diagnoser.beginDiagnostic();
        QVERIFY(diagnoser.diagnosticStarted());
        QCOMPARE(diagnoser.diagnosticStep(), 0);
        QCOMPARE(diagnoser.diagnosticTotal(), 4);

        for (int step = 0; step < 4; ++step) {
            const QStringList wordsForStep = diagnoser.diagnosticWords(step, &words, 12, 3);
            QCOMPARE(wordsForStep.size(), 12);
            for (const QString &word : wordsForStep)
                QVERIFY(!word.isEmpty());
            diagnoser.completeDiagnosticStep();
        }

        QVERIFY(diagnoser.diagnosticDone());
        QVERIFY(!diagnoser.diagnosticStarted());
        QCOMPARE(diagnoser.diagnosticStep(), 4);
        QVERIFY(diagnoser.diagnostic().value(QStringLiteral("progress")).toDouble() >= 1.0);

        Diagnoser reloaded;
        reloaded.load(&store);
        QVERIFY(reloaded.diagnosticDone());
        QCOMPARE(reloaded.diagnosticStep(), 4);

        // Reset clears the profile and the persisted state together.
        reloaded.reset(&store);
        Diagnoser clean;
        clean.load(&store);
        QVERIFY(!clean.diagnosticDone());
        QVERIFY(!clean.diagnosticStarted());
        QCOMPARE(clean.profile().value(QStringLiteral("tests")).toInt(), 0);
    }

    void diagnoserIngestsMistakesAndBigrams()
    {
        QTemporaryDir dir;
        StatsStore store(dir.path() + "/legato.db");
        QVERIFY(store.open());

        Diagnoser diagnoser;
        diagnoser.load(&store);

        QVariantMap mistake;
        mistake.insert(QStringLiteral("expected"), QStringLiteral("h"));
        mistake.insert(QStringLiteral("typed"), QStringLiteral("j"));
        mistake.insert(QStringLiteral("count"), 6);
        QVariantMap bigram;
        bigram.insert(QStringLiteral("from"), QStringLiteral("t"));
        bigram.insert(QStringLiteral("to"), QStringLiteral("h"));
        bigram.insert(QStringLiteral("meanMs"), 480.0);
        bigram.insert(QStringLiteral("samples"), 5);
        QVariantMap result;
        result.insert(QStringLiteral("mistakes"), QVariantList{mistake});
        result.insert(QStringLiteral("bigrams"), QVariantList{bigram});
        diagnoser.ingest(result);
        diagnoser.ingest(result);
        diagnoser.ingest(result);

        QVariantList totals;
        QVariantMap key;
        key.insert(QStringLiteral("key"), QStringLiteral("h"));
        key.insert(QStringLiteral("hits"), 200);
        key.insert(QStringLiteral("misses"), 6);
        key.insert(QStringLiteral("samples"), 200);
        key.insert(QStringLiteral("emaMs"), 240.0);
        totals.append(key);
        diagnoser.refresh(totals, {});

        QVERIFY(diagnoser.diagnosticDone()); // real typing completed the baseline
        bool sawPair = false;
        for (const QVariant &entry : diagnoser.diagnoses()) {
            const QVariantMap map = entry.toMap();
            if (map.value(QStringLiteral("id")).toString() == QStringLiteral("pair:h>j"))
                sawPair = true;
        }
        QVERIFY(sawPair);
    }
};

QTEST_MAIN(LegatoTests)
#include "legato_tests.moc"
