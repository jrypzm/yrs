#include "models.h"
#include "names.h"

QHash<int, QByteArray> SongModel::names() {
    return {{Path, "path"}, {Name, "name"}, {Who, "who"}, {Album, "album"}, {Length, "length"}, {Loved, "loved"}, {Picked, "picked"}};
}
QHash<int, QByteArray> SongModel::roleNames() const { return names(); }

QVariant SongModel::of(const Library *lib, const Track &t, int role) {
    switch (role) {
    case Path: return t.path;
    case Qt::DisplayRole:
    case Name: return t.name;
    case Who: return t.who;
    case Album: return t.album;
    case Length: return Names::clock(t.ms);
    case Loved: return lib->loved.contains(t.path);
    case Picked: return lib->picked.contains(t.path);
    }
    return {};
}
QVariant SongModel::data(const QModelIndex &i, int role) const {
    if (!i.isValid() || i.row() >= rows.size()) return {};
    return of(lib, lib->all[rows[i.row()]], role);
}
void SongModel::setFilter(const QString &f) {
    if (f == m_filter) return;
    const bool same = Names::plain(f) == Names::plain(m_filter);
    m_filter = f;
    if (!same) refresh();
}
void SongModel::setLovedOnly(bool on) { if (on == m_loved) return; m_loved = on; refresh(); }
void SongModel::setOrder(const QList<int> &o) { beginResetModel(); order = o; rebuild(); endResetModel(); emit changed(); }
void SongModel::refresh() { beginResetModel(); rebuild(); endResetModel(); emit changed(); }
void SongModel::rebuild() {
    rows.clear();
    const QString text = Names::plain(m_filter);
    if (text.isEmpty()) {
        for (int i : order) if (!m_loved || lib->loved.contains(lib->all[i].path)) rows << i;
        return;
    }
    // every word has to be somewhere, in any order; the closer the match, the higher it stands
    const auto words = text.split(' ');
    QList<int> tier[5];
    for (int i : order) {
        const Track &t = lib->all[i];
        if (!std::all_of(words.begin(), words.end(), [&](const QString &w) { return t.find.contains(w); })) continue;
        const QString name = ' ' + t.findName;
        const int at = t.findName.startsWith(text) ? 0
            : name.contains(' ' + text) ? 1
            : std::all_of(words.begin(), words.end(), [&](const QString &w) { return (' ' + t.find).contains(' ' + w); }) ? (name.contains(' ' + words.first()) ? 2 : 3)
            : 4;
        tier[at] << i;
    }
    for (const auto &t : tier) rows << t;
}
QStringList SongModel::around() const {
    QStringList out;
    for (int i : order) if (!m_loved || !Names::plain(m_filter).isEmpty() || lib->loved.contains(lib->all[i].path)) out << lib->all[i].path;
    return out;
}
void SongModel::marks(int role) {
    if (role == Loved && m_loved && Names::plain(m_filter).isEmpty()) { refresh(); return; }
    if (!rows.isEmpty()) emit dataChanged(index(0), index(rows.size() - 1), {role});
}
QStringList SongModel::paths() const {
    QStringList out;
    out.reserve(rows.size());
    for (int i : rows) out << lib->all[i].path;
    return out;
}

QVariant UpNextModel::data(const QModelIndex &i, int role) const {
    if (!i.isValid() || i.row() >= rows.size()) return {};
    const Track *t = lib->find(rows[i.row()]);
    return t ? SongModel::of(lib, *t, role) : QVariant();
}
void UpNextModel::set(const QStringList &want) {
    if (want == rows) return;
    for (int i = rows.size() - 1; i >= 0; --i) {
        if (want.contains(rows[i])) continue;
        beginRemoveRows({}, i, i);
        rows.removeAt(i);
        endRemoveRows();
    }
    for (int i = 0; i < want.size(); ++i) {
        if (i < rows.size() && rows[i] == want[i]) continue;
        // the first one going to the bottom is one step, not a step for each of the others
        if (i + 1 < rows.size() && rows[i + 1] == want[i]) {
            const int to = want.indexOf(rows[i]);
            if (to > i && to < rows.size()) { beginMoveRows({}, i, i, {}, to + 1); rows.move(i, to); endMoveRows(); if (rows[i] == want[i]) continue; }
        }
        if (const int j = rows.indexOf(want[i], i); j > 0) { beginMoveRows({}, j, j, {}, i); rows.move(j, i); endMoveRows(); }
        else { beginInsertRows({}, i, i); rows.insert(i, want[i]); endInsertRows(); }
    }
    emit changed();
}
