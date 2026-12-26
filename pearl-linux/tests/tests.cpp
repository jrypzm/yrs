#include "app.h"
#include "colour.h"
#include "names.h"
#include <QDir>
#include <QProcess>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>

static QStringList songs(const Queue &q) { QStringList o; for (const auto &e : q.items) o << e.song; return o; }

class Tests : public QObject {
    Q_OBJECT
    QTemporaryDir box;
    QString music;
    void make(const QString &name, double seconds, const QStringList &tags = {}) {
        QStringList a{"-loglevel", "error", "-y", "-f", "lavfi", "-i", "sine=frequency=440:duration=" + QString::number(seconds)};
        for (const auto &t : tags) a << "-metadata" << t;
        QCOMPARE(QProcess::execute("ffmpeg", a << music + '/' + name), 0);
    }
private slots:
    void initTestCase() {
        qputenv("PEARL_AO", "null");
        std::setlocale(LC_NUMERIC, "C");
        music = box.filePath("music");
        QVERIFY(QDir().mkpath(music + "/deep/er"));
        make("a.flac", 1.2, {"title=Alpha", "artist=One - Topic", "album=First", "track=3", "MOOD=calm"});
        make("b.mp3", 1.2, {"title=Beta", "artist=Two"});
        make("deep/c.ogg", 1.2, {"title=Gamma", "artist=Two"});
        make("deep/er/d.m4a", 30, {"title=Delta", "artist=Three"});
        QFile bad(music + "/e.mp3");
        QVERIFY(bad.open(QIODevice::WriteOnly));
        bad.write("not a song");
        QFile notes(music + "/notes.txt");
        QVERIFY(notes.open(QIODevice::WriteOnly));
    }

    void names() {
        QCOMPARE(Names::title("Tame Impala - Elephant (Official Audio)", "Tame Impala"), QString("Elephant"));
        QCOMPARE(Names::title("Chris Benstead - Porn Factory", "SonySoundtracksVEVO"), QString::fromUtf8("Chris Benstead – Porn Factory"));
        QCOMPARE(Names::title("it's \"so\" good", ""), QString::fromUtf8("it’s “so” good"));
        QCOMPARE(Names::title("(Official Video)", ""), QString("(Official Video)"));
        QCOMPARE(Names::artist("Sade - Topic"), QString("Sade"));
        QCOMPARE(Names::clock(3723000), QString("1:02:03"));
    }
    void colours() {
        QImage red(32, 32, QImage::Format_RGB32), grey = red;
        red.fill(QColor(150, 20, 20));
        grey.fill(QColor(120, 120, 120));
        QVERIFY(pickColour(red).red() > 220 && pickColour(red).blue() < 170);
        QCOMPARE(pickColour(grey), QColor("#DCDCE0"));
        QCOMPARE(pickColour({}), QColor("#DCDCE0"));
    }
    void line() {
        const QStringList all{"0", "1", "2", "3", "4"};
        Queue q = Queue().start(all, 1).add("4").add("0").add("4");
        QCOMPARE(q.picks(), QStringList({"0", "4"}));
        q = q.start(all, 2);
        QCOMPARE(songs(q), QStringList({"0", "1", "2", "0", "4", "3", "4"}));
        Queue r = q.loop();
        QCOMPARE(songs(r), QStringList({"2", "0", "4"}));
        r = r.reached(1);
        QCOMPARE(songs(r), QStringList({"0", "4", "2"}));
        const Queue out = r.unloop();
        QCOMPARE(out.current(), QString("0"));
        QCOMPARE(out.picks(), QStringList({"4", "2"}));
        QCOMPARE(out.clear().items.value(out.at + 1).song, QString("3")); // the list goes on where it was
        Queue once = Queue().start({"0", "1", "2"}, 2).add("9");
        once = once.reached(3).reached(0);
        QCOMPARE(songs(once), QStringList({"0", "1", "2"}));
        QCOMPARE(songs(q.keep([](const QString &s) { return s != "2"; })), QStringList({"0", "1", "0", "4", "3", "4"}));
    }
    void searching() {
        Library lib;
        const QList<QStringList> all{{"Halo", "Beyoncé", "Sasha"}, {"Pearls", "Sade", "Love Deluxe"}, {"Black Pearls", "Coltrane", ""}, {"Love", "Someone", "Pearls of the sea"}, {"Don’t Stop", "Björk", ""}, {"“for so long…”", "codyous", ""}, {"編集", "AFORK", ""}};
        QList<int> order;
        for (const auto &a : all) { Track t; t.name = a[0]; t.who = a[1]; t.path = "/m/" + a[0]; t.findName = Names::plain(a[0]); t.find = Names::plain(a.join(' ')); order << lib.all.size(); lib.at.insert(t.path, lib.all.size()); lib.all << t; }
        SongModel m(&lib);
        QAbstractItemModelTester check(&m, QAbstractItemModelTester::FailureReportingMode::QtTest);
        m.setOrder(order);
        auto found = [&](const QString &f) { m.setFilter(f); QStringList o; for (int i = 0; i < m.rowCount(); ++i) o << m.data(m.index(i), SongModel::Name).toString(); return o; };
        QCOMPARE(found("beyonce"), QStringList({"Halo"}));
        QCOMPARE(found("BJORK dont"), QStringList({QString::fromUtf8("Don’t Stop")}));
        QCOMPARE(found("don't"), QStringList({QString::fromUtf8("Don’t Stop")}));
        QCOMPARE(found("pearl"), QStringList({"Pearls", "Black Pearls", "Love"}));
        QCOMPARE(found("sade pearls"), QStringList({"Pearls"}));
        QCOMPARE(found("  love "), QStringList({"Love", "Pearls"}));
        QCOMPARE(found("so long"), QStringList({QString::fromUtf8("“for so long…”")}));
        QCOMPARE(found(QString::fromUtf8("編")), QStringList({QString::fromUtf8("編集")}));
        QCOMPARE(found("zzz").size(), 0);
        QCOMPARE(found("!?").size(), 7);
        QCOMPARE(found("").size(), 7);
        found("halo");
        QCOMPARE(m.around().size(), 7); // what plays on is the whole list, not the one result
        lib.loved.insert("/m/Halo");
        m.setLovedOnly(true);
        QCOMPARE(found("pearls").size(), 3);
        QCOMPARE(found("").size(), 1);
        QCOMPARE(m.around().size(), 1);
    }
    void rows() {
        Library lib;
        for (const char *n : {"a", "b", "c", "d", "e"}) { Track t; t.path = t.name = n; lib.at.insert(n, lib.all.size()); lib.all << t; }
        UpNextModel m(&lib);
        QAbstractItemModelTester check(&m, QAbstractItemModelTester::FailureReportingMode::QtTest);
        auto now = [&] { QString s; for (int i = 0; i < m.rowCount(); ++i) s += m.data(m.index(i), SongModel::Path).toString(); return s; };
        for (const QString s : {"abc", "bca", "cab", "a", "eab", "bae", "", "abcde", "bcdea", "edcba", "ca"}) { QStringList l; for (auto c : s) l << c; m.set(l); QCOMPARE(now(), s); }
        QSignalSpy moves(&m, &QAbstractItemModel::rowsMoved);
        m.set({"a", "b", "c", "d"}); moves.clear();
        m.set({"b", "c", "d", "a"});
        QCOMPARE(moves.size(), 1);
    }

    void plays() {
        const QString home = box.filePath("home");
        QString a, d;
        {
            App app(home);
            QCOMPARE(app.upNext()->rowCount(), 0);
            app.addPath(music);
            QTRY_COMPARE(app.total(), 5);
            auto *s = app.songs();
            auto name = [&](int i) { return s->data(s->index(i), SongModel::Name).toString(); };
            QCOMPARE(name(0), QString("Alpha"));
            QCOMPARE(s->data(s->index(0), SongModel::Who).toString(), QString("One"));
            a = s->data(s->index(0), SongModel::Path).toString();
            s->setFilter("two gam");
            QCOMPARE(s->rowCount(), 1);
            s->setFilter("");
            bool mood = false;
            for (const auto &v : app.details(a)) mood |= v.toMap()["key"] == "Mood" && v.toMap()["value"] == "calm";
            QVERIFY(mood);

            // one song runs into the next by itself, a broken one is stepped over
            QSignalSpy said(&app, &App::say);
            app.play(0);
            QTRY_COMPARE_WITH_TIMEOUT(app.name(), QString("Beta"), 6000);
            QVERIFY(app.playing());
            const int bad = s->paths().indexOf(music + "/e.mp3");
            app.play(bad);
            QTRY_VERIFY_WITH_TIMEOUT(said.size() > 0, 5000);
            QTRY_VERIFY_WITH_TIMEOUT(app.path() != music + "/e.mp3", 5000);
            QVERIFY(app.playing());

            // a song found by searching, and then the list goes on
            s->setFilter("gamma");
            QCOMPARE(s->rowCount(), 1);
            app.play(0);
            QCOMPARE(app.name(), QString("Gamma"));
            QTRY_VERIFY_WITH_TIMEOUT(app.name() != "Gamma", 5000);
            s->setFilter("");

            // up next, round and round, for real
            app.clearUpNext();
            app.play(0);
            app.pick(music + "/b.mp3");
            app.pick(music + "/deep/c.ogg");
            app.loopUpNext(true);
            QCOMPARE(app.upNext()->rowCount(), 3);
            QStringList heard;
            connect(&app, &App::songChanged, this, [&] { heard << app.name(); });
            QTRY_VERIFY_WITH_TIMEOUT(heard.size() >= 4, 12000);
            QCOMPARE(heard.mid(0, 4), QStringList({"Beta", "Gamma", "Alpha", "Beta"}));
            QVERIFY(app.loops());
            app.setMode(App::One);
            QVERIFY(!app.loops());
            const QString one = app.name();
            heard.clear();
            QTRY_VERIFY_WITH_TIMEOUT(heard.size() >= 2, 8000);
            QCOMPARE(heard[1], one);

            app.setMode(App::Off);
            app.clearUpNext();
            d = music + "/deep/er/d.m4a";
            app.play(s->paths().indexOf(d));
            app.seek(12000);
            QTest::qWait(700);
            QVERIFY2(app.position() > 12300 && app.position() < 13400, qPrintable(QString::number(app.position())));
            app.jump(2);
            QTest::qWait(300);
            QVERIFY(app.position() > 14200);
            app.toggle();
            const auto at = app.position();
            QTest::qWait(300);
            QCOMPARE(app.position(), at);
            app.love(d);
        }
        App again(home);
        QTRY_COMPARE(again.path(), d);
        QVERIFY(!again.playing());
        QVERIFY(again.loved());
        QVERIFY(again.position() > 14000 && again.position() < 16000);
        again.toggle();
        QTest::qWait(700);
        QVERIFY2(again.position() > 14500 && again.position() < 17000, qPrintable(QString::number(again.position())));
        // a drive that is pulled out and put back
        QVERIFY(QDir().rename(music, music + "-away"));
        again.rescan();
        QTRY_VERIFY(!again.scanning());
        QCOMPARE(again.total(), 5);
        QVERIFY(QDir().rename(music + "-away", music));
        again.removeFolder(music);
        QTRY_COMPARE(again.total(), 0);
    }
};
QTEST_GUILESS_MAIN(Tests)
#include "tests.moc"
