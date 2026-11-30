#include "statsstore.h"

#include <QDate>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonValue>
#include <QSet>
#include <QSqlError>
#include <QSqlQuery>
#include <QStandardPaths>
#include <QUuid>

StatsStore::StatsStore(const QString &path, QObject *parent)
    : QObject(parent)
{
    m_path = path;
    if (m_path.isEmpty()) {
        const QString directory = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
        m_path = directory + QStringLiteral("/legato.db");
    }
    QDir().mkpath(QFileInfo(m_path).absolutePath());
    m_connection = QStringLiteral("legato_") + QUuid::createUuid().toString(QUuid::WithoutBraces);
    open();
}

StatsStore::~StatsStore()
{
    if (m_db.isOpen())
        m_db.close();
    m_db = QSqlDatabase();
    QSqlDatabase::removeDatabase(m_connection);
}

void StatsStore::setError(const QString &error)
{
    m_error = error;
}

bool StatsStore::open()
{
    if (m_open)
        return true;

    m_db = QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"), m_connection);
    m_db.setDatabaseName(m_path);
    if (!m_db.open()) {
        setError(m_db.lastError().text());
        return false;
    }

    QSqlQuery pragma(m_db);
    pragma.exec(QStringLiteral("PRAGMA journal_mode=WAL"));
    pragma.exec(QStringLiteral("PRAGMA foreign_keys=ON"));

    if (!createSchema()) {
        m_db.close();
        return false;
    }
    m_open = true;
    return true;
}

bool StatsStore::createSchema()
{
    const QStringList statements{
        QStringLiteral("CREATE TABLE IF NOT EXISTS tests ("
                       "id INTEGER PRIMARY KEY AUTOINCREMENT,"
                       "created_at TEXT NOT NULL,"
                       "mode TEXT NOT NULL,"
                       "mode_key TEXT NOT NULL,"
                       "duration_ms INTEGER NOT NULL,"
                       "wpm REAL NOT NULL,"
                       "raw_wpm REAL NOT NULL,"
                       "accuracy REAL NOT NULL,"
                       "consistency REAL NOT NULL,"
                       "correct_chars INTEGER NOT NULL,"
                       "total_chars INTEGER NOT NULL,"
                       "errors INTEGER NOT NULL,"
                       "word_count INTEGER NOT NULL,"
                       "duration_setting INTEGER NOT NULL,"
                       "pb INTEGER NOT NULL DEFAULT 0,"
                       "valid INTEGER NOT NULL DEFAULT 1)"),
        QStringLiteral("CREATE INDEX IF NOT EXISTS idx_tests_created ON tests(created_at)"),
        QStringLiteral("CREATE INDEX IF NOT EXISTS idx_tests_mode ON tests(mode_key)"),
        QStringLiteral("CREATE TABLE IF NOT EXISTS key_samples ("
                       "test_id INTEGER NOT NULL,"
                       "key TEXT NOT NULL,"
                       "hits INTEGER NOT NULL,"
                       "misses INTEGER NOT NULL,"
                       "mean_ms REAL NOT NULL,"
                       "best_ms REAL NOT NULL,"
                       "FOREIGN KEY(test_id) REFERENCES tests(id) ON DELETE CASCADE)"),
        QStringLiteral("CREATE INDEX IF NOT EXISTS idx_key_samples_test ON key_samples(test_id)"),
        QStringLiteral("CREATE TABLE IF NOT EXISTS key_totals ("
                       "key TEXT PRIMARY KEY,"
                       "hits INTEGER NOT NULL,"
                       "misses INTEGER NOT NULL,"
                       "samples INTEGER NOT NULL,"
                       "ema_ms REAL NOT NULL,"
                       "best_ms REAL NOT NULL)"),
        QStringLiteral("CREATE TABLE IF NOT EXISTS settings ("
                       "key TEXT PRIMARY KEY,"
                       "value TEXT NOT NULL)")
    };

    for (const QString &statement : statements) {
        QSqlQuery query(m_db);
        if (!query.exec(statement)) {
            setError(query.lastError().text());
            return false;
        }
    }
    return true;
}

bool StatsStore::saveTest(const QVariantMap &result, bool pb)
{
    if (!m_open)
        return false;

    QString createdAt = result.value(QStringLiteral("createdAt")).toString();
    if (createdAt.isEmpty())
        createdAt = QDateTime::currentDateTime().toString(Qt::ISODate);

    QString mode = result.value(QStringLiteral("mode")).toString();
    const int durationSetting = result.value(QStringLiteral("durationSetting")).toInt();
    const int wordCount = result.value(QStringLiteral("wordCount")).toInt();
    QString modeKey = result.value(QStringLiteral("modeKey")).toString();
    if (modeKey.isEmpty())
        modeKey = mode + QLatin1Char(':') + QString::number(durationSetting > 0 ? durationSetting : wordCount);

    if (!m_db.transaction())
        setError(m_db.lastError().text());

    QSqlQuery query(m_db);
    query.prepare(QStringLiteral(
        "INSERT INTO tests (created_at, mode, mode_key, duration_ms, wpm, raw_wpm, accuracy, consistency,"
        " correct_chars, total_chars, errors, word_count, duration_setting, pb, valid)"
        " VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"));
    query.addBindValue(createdAt);
    query.addBindValue(mode);
    query.addBindValue(modeKey);
    query.addBindValue(qint64(result.value(QStringLiteral("durationMs")).toDouble()));
    query.addBindValue(result.value(QStringLiteral("wpm")).toDouble());
    query.addBindValue(result.value(QStringLiteral("rawWpm")).toDouble());
    query.addBindValue(result.value(QStringLiteral("accuracy")).toDouble());
    query.addBindValue(result.value(QStringLiteral("consistency")).toDouble());
    query.addBindValue(result.value(QStringLiteral("correctChars")).toInt());
    query.addBindValue(result.value(QStringLiteral("totalChars")).toInt());
    query.addBindValue(result.value(QStringLiteral("errors")).toInt());
    query.addBindValue(wordCount);
    query.addBindValue(durationSetting);
    query.addBindValue(pb ? 1 : 0);
    query.addBindValue(result.value(QStringLiteral("valid"), true).toBool() ? 1 : 0);

    if (!query.exec()) {
        setError(query.lastError().text());
        m_db.rollback();
        return false;
    }
    const qint64 testId = query.lastInsertId().toLongLong();

    const QVariantList keyStats = result.value(QStringLiteral("keyStats")).toList();
    QSqlQuery keyQuery(m_db);
    keyQuery.prepare(QStringLiteral(
        "INSERT INTO key_samples (test_id, key, hits, misses, mean_ms, best_ms) VALUES (?, ?, ?, ?, ?, ?)"));
    for (const QVariant &value : keyStats) {
        const QVariantMap map = value.toMap();
        keyQuery.addBindValue(testId);
        keyQuery.addBindValue(map.value(QStringLiteral("key")).toString());
        keyQuery.addBindValue(map.value(QStringLiteral("hits")).toInt());
        keyQuery.addBindValue(map.value(QStringLiteral("misses")).toInt());
        keyQuery.addBindValue(map.value(QStringLiteral("meanMs")).toDouble());
        keyQuery.addBindValue(map.value(QStringLiteral("bestMs")).toDouble());
        if (!keyQuery.exec()) {
            setError(keyQuery.lastError().text());
            m_db.rollback();
            return false;
        }
    }

    if (!m_db.commit()) {
        setError(m_db.lastError().text());
        return false;
    }
    return true;
}

double StatsStore::bestWpm(const QString &modeKey) const
{
    if (!m_open)
        return 0;
    QSqlQuery query(m_db);
    query.prepare(QStringLiteral("SELECT MAX(wpm) FROM tests WHERE mode_key = ? AND valid = 1"));
    query.addBindValue(modeKey);
    if (query.exec() && query.next())
        return query.value(0).toDouble();
    return 0;
}

QVariantMap StatsStore::summary(int days) const
{
    QVariantMap out;
    out.insert(QStringLiteral("count"), 0);
    out.insert(QStringLiteral("avgWpm"), 0.0);
    out.insert(QStringLiteral("avgRawWpm"), 0.0);
    out.insert(QStringLiteral("avgAccuracy"), 0.0);
    out.insert(QStringLiteral("avgConsistency"), 0.0);
    out.insert(QStringLiteral("minutes"), 0.0);
    out.insert(QStringLiteral("bestWpm"), 0.0);
    out.insert(QStringLiteral("streak"), 0);
    out.insert(QStringLiteral("todayMinutes"), 0);
    out.insert(QStringLiteral("daysSincePb"), 999);
    if (!m_open)
        return out;

    const QString cutoff = QDateTime::currentDateTime().addDays(-days).toString(Qt::ISODate);
    QSqlQuery query(m_db);
    query.prepare(QStringLiteral(
        "SELECT COUNT(*), AVG(wpm), AVG(raw_wpm), AVG(accuracy), AVG(consistency),"
        " SUM(duration_ms), MAX(wpm), MAX(created_at)"
        " FROM tests WHERE valid = 1 AND created_at >= ?"));
    query.addBindValue(cutoff);
    if (query.exec() && query.next()) {
        out.insert(QStringLiteral("count"), query.value(0).toInt());
        out.insert(QStringLiteral("avgWpm"), query.value(1).toDouble());
        out.insert(QStringLiteral("avgRawWpm"), query.value(2).toDouble());
        out.insert(QStringLiteral("avgAccuracy"), query.value(3).toDouble());
        out.insert(QStringLiteral("avgConsistency"), query.value(4).toDouble());
        out.insert(QStringLiteral("minutes"), query.value(5).toDouble() / 60000.0);
        out.insert(QStringLiteral("bestWpm"), query.value(6).toDouble());
        out.insert(QStringLiteral("lastTest"), query.value(7).toString());
    }

    QSqlQuery daysQuery(m_db);
    daysQuery.prepare(QStringLiteral(
        "SELECT DISTINCT substr(created_at, 1, 10) FROM tests WHERE valid = 1 ORDER BY 1 DESC LIMIT 366"));
    if (daysQuery.exec()) {
        QSet<QString> active;
        while (daysQuery.next())
            active.insert(daysQuery.value(0).toString());
        QDate day = QDate::currentDate();
        if (!active.contains(day.toString(Qt::ISODate)))
            day = day.addDays(-1);
        int streak = 0;
        while (active.contains(day.toString(Qt::ISODate))) {
            ++streak;
            day = day.addDays(-1);
        }
        out.insert(QStringLiteral("streak"), streak);
    }

    QSqlQuery todayQuery(m_db);
    todayQuery.prepare(QStringLiteral(
        "SELECT SUM(duration_ms) FROM tests WHERE valid = 1 AND substr(created_at, 1, 10) = ?"));
    todayQuery.addBindValue(QDate::currentDate().toString(Qt::ISODate));
    if (todayQuery.exec() && todayQuery.next())
        out.insert(QStringLiteral("todayMinutes"), int(todayQuery.value(0).toDouble() / 60000.0));

    QSqlQuery pbQuery(m_db);
    pbQuery.prepare(QStringLiteral("SELECT MAX(created_at) FROM tests WHERE valid = 1 AND pb = 1"));
    if (pbQuery.exec() && pbQuery.next() && !pbQuery.value(0).toString().isEmpty()) {
        const QDate pbDate = QDate::fromString(pbQuery.value(0).toString().left(10), Qt::ISODate);
        if (pbDate.isValid())
            out.insert(QStringLiteral("daysSincePb"), pbDate.daysTo(QDate::currentDate()));
    }

    return out;
}

QVariantList StatsStore::trend(int days) const
{
    QVariantList out;
    if (!m_open)
        return out;
    const QString cutoff = QDateTime::currentDateTime().addDays(-days).toString(Qt::ISODate);
    QSqlQuery query(m_db);
    query.prepare(QStringLiteral(
        "SELECT substr(created_at, 1, 10) AS day, AVG(wpm), AVG(accuracy), MAX(wpm)"
        " FROM tests WHERE valid = 1 AND created_at >= ? GROUP BY day ORDER BY day"));
    query.addBindValue(cutoff);
    if (query.exec()) {
        while (query.next()) {
            QVariantMap point;
            point.insert(QStringLiteral("date"), query.value(0).toString());
            point.insert(QStringLiteral("wpm"), query.value(1).toDouble());
            point.insert(QStringLiteral("accuracy"), query.value(2).toDouble());
            point.insert(QStringLiteral("best"), query.value(3).toDouble());
            out.append(point);
        }
    }
    return out;
}

QVariantList StatsStore::calendar(int days) const
{
    QVariantList out;
    if (!m_open)
        return out;
    const QString cutoff = QDateTime::currentDateTime().addDays(-days).toString(Qt::ISODate);
    QSqlQuery query(m_db);
    query.prepare(QStringLiteral(
        "SELECT substr(created_at, 1, 10) AS day, SUM(duration_ms) / 60000.0"
        " FROM tests WHERE valid = 1 AND created_at >= ? GROUP BY day ORDER BY day"));
    query.addBindValue(cutoff);
    if (query.exec()) {
        while (query.next()) {
            QVariantMap point;
            point.insert(QStringLiteral("date"), query.value(0).toString());
            point.insert(QStringLiteral("minutes"), query.value(1).toDouble());
            out.append(point);
        }
    }
    return out;
}

QVariantList StatsStore::recentTests(int limit) const
{
    QVariantList out;
    if (!m_open)
        return out;
    QSqlQuery query(m_db);
    query.prepare(QStringLiteral(
        "SELECT id, created_at, mode, mode_key, duration_ms, wpm, raw_wpm, accuracy, consistency,"
        " errors, word_count, duration_setting, pb FROM tests ORDER BY id DESC LIMIT ?"));
    query.addBindValue(qMax(1, limit));
    if (query.exec()) {
        while (query.next()) {
            QVariantMap row;
            row.insert(QStringLiteral("id"), query.value(0).toInt());
            row.insert(QStringLiteral("date"), query.value(1).toString());
            row.insert(QStringLiteral("mode"), query.value(2).toString());
            row.insert(QStringLiteral("modeKey"), query.value(3).toString());
            row.insert(QStringLiteral("durationMs"), query.value(4).toDouble());
            row.insert(QStringLiteral("wpm"), query.value(5).toDouble());
            row.insert(QStringLiteral("rawWpm"), query.value(6).toDouble());
            row.insert(QStringLiteral("accuracy"), query.value(7).toDouble());
            row.insert(QStringLiteral("consistency"), query.value(8).toDouble());
            row.insert(QStringLiteral("errors"), query.value(9).toInt());
            row.insert(QStringLiteral("wordCount"), query.value(10).toInt());
            row.insert(QStringLiteral("durationSetting"), query.value(11).toInt());
            row.insert(QStringLiteral("pb"), query.value(12).toBool());
            out.append(row);
        }
    }
    return out;
}

QVariantList StatsStore::keyTotals() const
{
    QVariantList out;
    if (!m_open)
        return out;
    QSqlQuery query(m_db);
    if (query.exec(QStringLiteral("SELECT key, hits, misses, samples, ema_ms, best_ms FROM key_totals"))) {
        while (query.next()) {
            QVariantMap row;
            row.insert(QStringLiteral("key"), query.value(0).toString());
            row.insert(QStringLiteral("hits"), query.value(1).toInt());
            row.insert(QStringLiteral("misses"), query.value(2).toInt());
            row.insert(QStringLiteral("samples"), query.value(3).toInt());
            row.insert(QStringLiteral("emaMs"), query.value(4).toDouble());
            row.insert(QStringLiteral("bestMs"), query.value(5).toDouble());
            out.append(row);
        }
    }
    return out;
}

bool StatsStore::saveKeyTotals(const QVariantList &totals)
{
    if (!m_open)
        return false;
    if (!m_db.transaction())
        setError(m_db.lastError().text());

    QSqlQuery query(m_db);
    query.prepare(QStringLiteral(
        "INSERT OR REPLACE INTO key_totals (key, hits, misses, samples, ema_ms, best_ms)"
        " VALUES (?, ?, ?, ?, ?, ?)"));
    for (const QVariant &value : totals) {
        const QVariantMap row = value.toMap();
        query.addBindValue(row.value(QStringLiteral("key")).toString());
        query.addBindValue(row.value(QStringLiteral("hits")).toInt());
        query.addBindValue(row.value(QStringLiteral("misses")).toInt());
        query.addBindValue(row.value(QStringLiteral("samples")).toInt());
        query.addBindValue(row.value(QStringLiteral("emaMs")).toDouble());
        query.addBindValue(row.value(QStringLiteral("bestMs")).toDouble());
        if (!query.exec()) {
            setError(query.lastError().text());
            m_db.rollback();
            return false;
        }
    }
    if (!m_db.commit()) {
        setError(m_db.lastError().text());
        return false;
    }
    return true;
}

QVariantList StatsStore::personalBests() const
{
    QVariantList out;
    if (!m_open)
        return out;
    QSqlQuery query(m_db);
    if (query.exec(QStringLiteral(
            "SELECT mode_key, wpm, created_at FROM tests WHERE valid = 1 ORDER BY wpm DESC"))) {
        QSet<QString> seen;
        while (query.next()) {
            const QString modeKey = query.value(0).toString();
            if (seen.contains(modeKey))
                continue;
            seen.insert(modeKey);
            QVariantMap row;
            row.insert(QStringLiteral("modeKey"), modeKey);
            row.insert(QStringLiteral("wpm"), query.value(1).toDouble());
            row.insert(QStringLiteral("date"), query.value(2).toString());
            out.append(row);
        }
    }
    return out;
}

QVariantList StatsStore::allTests() const
{
    QVariantList out;
    if (!m_open)
        return out;
    QSqlQuery query(m_db);
    if (query.exec(QStringLiteral(
            "SELECT created_at, mode, mode_key, duration_ms, wpm, raw_wpm, accuracy, consistency,"
            " correct_chars, total_chars, errors, word_count, duration_setting, pb, valid"
            " FROM tests ORDER BY id"))) {
        while (query.next()) {
            QVariantMap row;
            row.insert(QStringLiteral("createdAt"), query.value(0).toString());
            row.insert(QStringLiteral("mode"), query.value(1).toString());
            row.insert(QStringLiteral("modeKey"), query.value(2).toString());
            row.insert(QStringLiteral("durationMs"), query.value(3).toDouble());
            row.insert(QStringLiteral("wpm"), query.value(4).toDouble());
            row.insert(QStringLiteral("rawWpm"), query.value(5).toDouble());
            row.insert(QStringLiteral("accuracy"), query.value(6).toDouble());
            row.insert(QStringLiteral("consistency"), query.value(7).toDouble());
            row.insert(QStringLiteral("correctChars"), query.value(8).toInt());
            row.insert(QStringLiteral("totalChars"), query.value(9).toInt());
            row.insert(QStringLiteral("errors"), query.value(10).toInt());
            row.insert(QStringLiteral("wordCount"), query.value(11).toInt());
            row.insert(QStringLiteral("durationSetting"), query.value(12).toInt());
            row.insert(QStringLiteral("pb"), query.value(13).toBool());
            row.insert(QStringLiteral("valid"), query.value(14).toBool());
            out.append(row);
        }
    }
    return out;
}

bool StatsStore::clearHistory()
{
    if (!m_open)
        return false;
    if (!m_db.transaction())
        setError(m_db.lastError().text());

    const QStringList statements{
        QStringLiteral("DELETE FROM key_samples"),
        QStringLiteral("DELETE FROM tests"),
        QStringLiteral("DELETE FROM key_totals")
    };
    for (const QString &statement : statements) {
        QSqlQuery query(m_db);
        if (!query.exec(statement)) {
            setError(query.lastError().text());
            m_db.rollback();
            return false;
        }
    }
    if (!m_db.commit()) {
        setError(m_db.lastError().text());
        return false;
    }
    return true;
}

bool StatsStore::setSetting(const QString &key, const QVariant &value)
{
    if (!m_open)
        return false;
    // Scalars only serialize through an array wrapper; a bare fromVariant()
    // returns a null document for them, which would bind as SQL NULL.
    const QByteArray json = QJsonDocument(QJsonArray{QJsonValue::fromVariant(value)})
                                .toJson(QJsonDocument::Compact);
    QSqlQuery query(m_db);
    query.prepare(QStringLiteral("INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)"));
    query.addBindValue(key);
    query.addBindValue(QString::fromUtf8(json));
    if (!query.exec()) {
        setError(query.lastError().text());
        return false;
    }
    return true;
}

QVariant StatsStore::setting(const QString &key, const QVariant &fallback) const
{
    if (!m_open)
        return fallback;
    QSqlQuery query(m_db);
    query.prepare(QStringLiteral("SELECT value FROM settings WHERE key = ?"));
    query.addBindValue(key);
    if (!query.exec() || !query.next())
        return fallback;
    const QJsonDocument document = QJsonDocument::fromJson(query.value(0).toString().toUtf8());
    if (document.isNull())
        return fallback;
    if (document.isArray()) {
        const QJsonArray array = document.array();
        return array.isEmpty() ? fallback : array.first().toVariant();
    }
    return document.toVariant();
}
