#pragma once

#include <QObject>
#include <QSqlDatabase>
#include <QVariantList>
#include <QVariantMap>

// Local-only history. SQLite is deliberately overkill for a personal typing
// app, which is exactly why it is a good fit: fast queries, atomic writes and
// an easy JSON export later.
class StatsStore : public QObject {
    Q_OBJECT

public:
    explicit StatsStore(const QString &path = {}, QObject *parent = nullptr);
    ~StatsStore() override;

    bool open();
    bool isOpen() const { return m_open; }
    QString path() const { return m_path; }
    QString lastError() const { return m_error; }

    bool saveTest(const QVariantMap &result, bool pb);
    double bestWpm(const QString &modeKey) const;
    QVariantMap summary(int days = 30) const;
    QVariantList trend(int days = 90) const;
    QVariantList calendar(int days = 84) const;
    QVariantList recentTests(int limit = 12) const;
    QVariantList keyTotals() const;
    bool saveKeyTotals(const QVariantList &totals);
    QVariantList personalBests() const;
    QVariantList allTests() const;
    bool clearHistory();

    bool setSetting(const QString &key, const QVariant &value);
    QVariant setting(const QString &key, const QVariant &fallback = {}) const;

private:
    bool createSchema();
    void setError(const QString &error);

    QString m_path;
    QString m_connection;
    QSqlDatabase m_db;
    QString m_error;
    bool m_open = false;
};
