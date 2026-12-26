#pragma once
#include <QDataStream>
#include <QString>

struct Track {
    QString path, title, artist, album, albumArtist;
    int year = 0, ms = 0, rate = 0, bits = 0, kbps = 0;
    qint64 size = 0, mtime = 0;
    QString codec;
    // as shown, filled in after reading
    QString name, who;
    // what a search looks in: plain letters only
    QString findName, find;
};

inline QDataStream &operator<<(QDataStream &s, const Track &t) {
    return s << t.path << t.title << t.artist << t.album << t.albumArtist << t.year << t.ms << t.rate << t.bits << t.kbps << t.size << t.mtime << t.codec;
}
inline QDataStream &operator>>(QDataStream &s, Track &t) {
    return s >> t.path >> t.title >> t.artist >> t.album >> t.albumArtist >> t.year >> t.ms >> t.rate >> t.bits >> t.kbps >> t.size >> t.mtime >> t.codec;
}
