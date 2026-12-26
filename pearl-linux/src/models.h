#pragma once
#include "track.h"
#include <QAbstractListModel>
#include <QHash>
#include <QSet>

/** The songs of this computer, and what is known about each. */
struct Library {
    QList<Track> all;
    QHash<QString, int> at;
    QSet<QString> loved, picked;
    const Track *find(const QString &path) const { const auto i = at.constFind(path); return i == at.constEnd() ? nullptr : &all[*i]; }
};

/** Songs in the chosen order, narrowed down by words. */
class SongModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY changed)
    Q_PROPERTY(bool lovedOnly READ lovedOnly WRITE setLovedOnly NOTIFY changed)
    Q_PROPERTY(int count READ size NOTIFY changed)
public:
    enum Role { Path = Qt::UserRole + 1, Name, Who, Album, Length, Loved, Picked };
    explicit SongModel(const Library *lib, QObject *parent = nullptr) : QAbstractListModel(parent), lib(lib) {}
    int rowCount(const QModelIndex &p = {}) const override { return p.isValid() ? 0 : rows.size(); }
    QVariant data(const QModelIndex &i, int role) const override;
    QHash<int, QByteArray> roleNames() const override;
    static QVariant of(const Library *lib, const Track &t, int role);
    static QHash<int, QByteArray> names();
    QString filter() const { return m_filter; }
    void setFilter(const QString &f);
    bool lovedOnly() const { return m_loved; }
    void setLovedOnly(bool on);
    int size() const { return rows.size(); }
    /** order is every song, sorted. */
    void setOrder(const QList<int> &order);
    void refresh();
    /** The heart or the plus of some songs changed. */
    void marks(int role);
    QStringList paths() const;
    /** The list a song from here belongs to: a search only finds it, what plays after it is the whole list. */
    QStringList around() const;
signals:
    void changed();
private:
    void rebuild();
    const Library *lib;
    QList<int> order, rows;
    QString m_filter;
    bool m_loved = false;
};

/** The song that plays, then the ones in line. Changes one row at a time, so the list can show what moved. */
class UpNextModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ size NOTIFY changed)
public:
    explicit UpNextModel(const Library *lib, QObject *parent = nullptr) : QAbstractListModel(parent), lib(lib) {}
    int rowCount(const QModelIndex &p = {}) const override { return p.isValid() ? 0 : rows.size(); }
    QVariant data(const QModelIndex &i, int role) const override;
    QHash<int, QByteArray> roleNames() const override { return SongModel::names(); }
    int size() const { return rows.size(); }
    void set(const QStringList &songs);
signals:
    void changed();
private:
    const Library *lib;
    QStringList rows;
};
