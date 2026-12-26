// What plays, and in which order. The same rules as Pearl on the phone.
#pragma once
#include <QList>
#include <QStringList>
#include <optional>

/**
 * The line of songs. Usually the list a song was started from, with the songs picked by hand slipped in right after
 * the one playing. Going round (rest is set): only the playing song and the picked ones, the playing song always first;
 * the list that was playing waits in rest until the round is over.
 */
struct Queue {
    struct Entry {
        QString song;
        bool picked = false;
        bool operator==(const Entry &) const = default;
    };
    struct Rest {
        QStringList songs;
        int anchor = -1;
        bool operator==(const Rest &) const = default;
    };
    QList<Entry> items;
    int at = -1;
    std::optional<Rest> rest;
    bool operator==(const Queue &) const = default;

    bool loops() const { return rest.has_value(); }
    bool valid(int i) const { return i >= 0 && i < items.size(); }
    QString current() const { return valid(at) ? items[at].song : QString(); }

    /** Places in items of what is shown as Up next, in playing order. */
    QList<int> upcoming() const {
        QList<int> out;
        for (int i = loops() ? 0 : at + 1; i < items.size(); ++i)
            if (loops() ? i != at : items[i].picked) out << i;
        return out;
    }
    QStringList picks() const {
        QStringList out;
        for (int i : upcoming()) out << items[i].song;
        return out;
    }
    QStringList base() const {
        if (rest) return rest->songs;
        QStringList out;
        for (const auto &e : items) if (!e.picked) out << e.song;
        return out;
    }

    /** Another song from a list: the picked songs come along and stay right behind it. */
    Queue start(const QStringList &list, int index) const {
        const QString song = list[index];
        Queue q;
        if (loops()) {
            bool asked = false;
            for (const auto &e : items) asked |= e.picked && e.song == song;
            q.items << Entry{song, asked};
            for (int i : upcoming()) if (items[i].picked && items[i].song != song) q.items << items[i];
            if (valid(at) && items[at].picked && items[at].song != song) q.items << items[at];
            q.at = 0;
            q.rest = Rest{list, index};
            return q;
        }
        for (int i = 0; i <= index; ++i) q.items << Entry{list[i], false};
        for (const auto &p : picks()) if (p != song) q.items << Entry{p, true};
        for (int i = index + 1; i < list.size(); ++i) q.items << Entry{list[i], false};
        q.at = index;
        return q;
    }

    /** At the end of the picked songs, or right after the one playing when next. */
    Queue add(const QString &song, bool next = false) const {
        if (at < 0 || current() == song) return *this;
        Queue q = *this;
        for (int i : upcoming()) if (items[i].song == song) { q = remove(i); break; }
        const auto up = q.upcoming();
        q.items.insert((next || up.isEmpty() ? q.at : up.last()) + 1, Entry{song, true});
        return q;
    }
    Queue remove(int i) const {
        if (i == at || !valid(i)) return *this;
        Queue q = *this;
        q.items.removeAt(i);
        if (i < at) --q.at;
        return q;
    }
    Queue move(int from, int to) const {
        if (from == at || to == at || !valid(from) || !valid(to)) return *this;
        Queue q = *this;
        q.items.move(from, to);
        return q;
    }

    /** Only this song and the picked ones, round and round. */
    Queue loop() const {
        if (loops() || at < 0) return *this;
        Queue q;
        int anchor = -1;
        for (int i = 0; i <= at; ++i) anchor += !items[i].picked;
        q.items << items[at];
        for (int i : upcoming()) q.items << items[i];
        q.at = 0;
        q.rest = Rest{base(), anchor};
        return q;
    }

    /** Out of the round: what is still in line plays once more, then the list goes on where it was. */
    Queue unloop() const {
        if (!rest) return *this;
        if (!valid(at)) return {};
        const QString now = items[at].song;
        QStringList before = rest->songs.mid(0, rest->anchor + 1);
        const bool onList = !before.isEmpty() && before.last() == now;
        if (onList) before.removeLast();
        Queue q;
        for (const auto &s : before) q.items << Entry{s, false};
        q.at = q.items.size();
        q.items << Entry{now, !onList};
        for (const auto &s : picks()) if (s != now) q.items << Entry{s, true};
        for (const auto &s : rest->songs.mid(rest->anchor + 1)) q.items << Entry{s, false};
        return q;
    }
    Queue clear() const {
        Queue q = loops() ? unloop() : *this;
        const auto up = q.upcoming();
        for (int k = up.size() - 1; k >= 0; --k) q.items.removeAt(up[k]);
        return q;
    }

    /** Playback moved on to index. In a round, everything before it goes to the bottom. */
    Queue reached(int index) const {
        if (!valid(index)) return *this;
        Queue q = *this;
        if (loops()) {
            q.items = items.mid(index) + items.mid(0, index);
            q.at = 0;
        } else if (index == 0 && at == items.size() - 1 && items.size() > 2) {
            // round the end of a list on Repeat: songs picked once do not come by a second time
            for (int i = q.items.size() - 1; i > 0; --i) if (q.items[i].picked) q.items.removeAt(i);
            q.at = 0;
        } else {
            q.at = index;
        }
        return q;
    }

    /** Songs that are gone drop out; everything else keeps its place. */
    template <class Has> Queue keep(Has has) const {
        Queue q;
        q.at = -1;
        for (int i = 0; i < items.size(); ++i) {
            if (!has(items[i].song)) continue;
            if (i <= at) q.at = q.items.size();
            q.items << items[i];
        }
        if (q.items.isEmpty()) return {};
        q.at = std::max(q.at, 0);
        if (rest) {
            Rest r;
            for (int i = 0; i < rest->songs.size(); ++i) {
                if (!has(rest->songs[i])) continue;
                r.songs << rest->songs[i];
                if (i <= rest->anchor) ++r.anchor;
            }
            q.rest = r;
        }
        return q;
    }
};
