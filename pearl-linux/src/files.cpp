#include "files.h"
#include "names.h"
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QLocale>
#include <QSet>
#include <aifffile.h>
#include <attachedpictureframe.h>
#include <fileref.h>
#include <flacfile.h>
#include <id3v2tag.h>
#include <mp4file.h>
#include <mpegfile.h>
#include <opusfile.h>
#include <tpropertymap.h>
#include <vorbisfile.h>
#include <wavfile.h>
#include <xiphcomment.h>

static QString q(const TagLib::String &s) { return QString::fromStdString(s.to8Bit(true)).trimmed(); }

static const QHash<QString, QString> &kinds() {
    static const QHash<QString, QString> k{{"flac", "FLAC"}, {"mp3", "MP3"}, {"m4a", "AAC"}, {"m4b", "AAC"}, {"aac", "AAC"}, {"ogg", "OGG"}, {"oga", "OGG"},
        {"opus", "OPUS"}, {"wav", "WAV"}, {"aif", "AIFF"}, {"aiff", "AIFF"}, {"wv", "WV"}, {"ape", "APE"}, {"wma", "WMA"}, {"mka", "MKA"}};
    return k;
}
bool Files::isSound(const QString &path) { return kinds().contains(path.section('.', -1).toLower()); }

Track Files::read(const QString &path) {
    Track t;
    const QFileInfo f(path);
    t.path = path;
    t.size = f.size();
    t.mtime = f.lastModified().toSecsSinceEpoch();
    t.codec = kinds().value(f.suffix().toLower());
    TagLib::FileRef r(path.toUtf8().constData());
    if (r.isNull()) return t;
    if (const auto *a = r.audioProperties()) {
        t.ms = a->lengthInMilliseconds();
        t.rate = a->sampleRate();
        t.kbps = a->bitrate();
        if (const auto *p = dynamic_cast<const TagLib::FLAC::Properties *>(a)) t.bits = p->bitsPerSample();
        else if (const auto *w = dynamic_cast<const TagLib::RIFF::WAV::Properties *>(a)) t.bits = w->bitsPerSample();
        else if (const auto *i = dynamic_cast<const TagLib::RIFF::AIFF::Properties *>(a)) t.bits = i->bitsPerSample();
        else if (const auto *m = dynamic_cast<const TagLib::MP4::Properties *>(a); m && m->codec() == TagLib::MP4::Properties::ALAC) {
            t.bits = m->bitsPerSample();
            t.codec = "ALAC";
        }
    }
    if (const auto *g = r.tag()) {
        t.title = q(g->title());
        t.artist = q(g->artist());
        t.album = q(g->album());
        t.year = g->year();
    }
    const auto map = r.file()->properties();
    if (map.contains("ALBUMARTIST")) t.albumArtist = q(map["ALBUMARTIST"].toString(", "));
    return t;
}

QList<Track> Files::scan(const QStringList &folders, const QHash<QString, Track> &known, const std::atomic_bool &stop) {
    QList<Track> out;
    QSet<QString> seen;
    for (const auto &folder : folders) {
        QDirIterator it(folder, QDir::Files | QDir::Readable, QDirIterator::Subdirectories | QDirIterator::FollowSymlinks);
        while (it.hasNext()) {
            if (stop) return {};
            const QString path = it.next();
            if (!isSound(path) || seen.contains(path)) continue;
            seen.insert(path);
            const QFileInfo f = it.fileInfo();
            const auto old = known.constFind(path);
            if (old != known.constEnd() && old->size == f.size() && old->mtime == f.lastModified().toSecsSinceEpoch()) out << *old;
            else out << read(path);
        }
    }
    return out;
}

static QImage from(const TagLib::ByteVector &v) { return QImage::fromData(reinterpret_cast<const uchar *>(v.data()), int(v.size())); }
static QImage from(const TagLib::ID3v2::Tag *tag) {
    if (!tag) return {};
    for (auto *f : tag->frameListMap()["APIC"])
        if (auto *p = dynamic_cast<TagLib::ID3v2::AttachedPictureFrame *>(f))
            if (QImage i = from(p->picture()); !i.isNull()) return i;
    return {};
}
static QImage from(const TagLib::List<TagLib::FLAC::Picture *> &list) {
    QImage any;
    for (auto *p : list) {
        QImage i = from(p->data());
        if (i.isNull()) continue;
        if (p->type() == TagLib::FLAC::Picture::FrontCover) return i;
        if (any.isNull()) any = i;
    }
    return any;
}

QImage Files::cover(const QString &path) {
    TagLib::FileRef r(path.toUtf8().constData(), false);
    QImage i;
    if (!r.isNull()) {
        auto *f = r.file();
        if (auto *m = dynamic_cast<TagLib::MPEG::File *>(f)) i = from(m->ID3v2Tag());
        else if (auto *l = dynamic_cast<TagLib::FLAC::File *>(f)) { i = from(l->pictureList()); if (i.isNull() && l->hasID3v2Tag()) i = from(l->ID3v2Tag()); }
        else if (auto *o = dynamic_cast<TagLib::Ogg::Vorbis::File *>(f)) { if (o->tag()) i = from(o->tag()->pictureList()); }
        else if (auto *u = dynamic_cast<TagLib::Ogg::Opus::File *>(f)) { if (u->tag()) i = from(u->tag()->pictureList()); }
        else if (auto *w = dynamic_cast<TagLib::RIFF::WAV::File *>(f)) i = from(w->ID3v2Tag());
        else if (auto *a = dynamic_cast<TagLib::RIFF::AIFF::File *>(f)) i = from(a->tag());
        else if (auto *p = dynamic_cast<TagLib::MP4::File *>(f); p && p->tag() && p->tag()->contains("covr"))
            for (const auto &c : p->tag()->item("covr").toCoverArtList()) { i = from(c.data()); if (!i.isNull()) break; }
    }
    if (!i.isNull()) return i;
    const QDir d = QFileInfo(path).dir();
    const auto near = d.entryList({"cover.*", "folder.*", "front.*", "album.*"}, QDir::Files);
    for (const auto &n : near) {
        static const QSet<QString> pictures{"jpg", "jpeg", "png", "webp"};
        if (pictures.contains(n.section('.', -1).toLower())) { i.load(d.filePath(n)); if (!i.isNull()) return i; }
    }
    return {};
}

QString Files::quality(const Track &t) {
    QStringList p{t.codec};
    if (t.bits > 0) p << QStringLiteral("%1 bit").arg(t.bits);
    if (t.rate > 0) p << (t.rate % 1000 ? QString::number(t.rate / 1000.0, 'f', 1) : QString::number(t.rate / 1000)) + " kHz";
    if (t.kbps > 0) p << QLocale(QLocale::English).toString(t.kbps) + " kbps";
    p.removeAll({});
    return p.join(QStringLiteral(" · "));
}

QList<QPair<QString, QString>> Files::tags(const Track &t) {
    static const QList<QPair<const char *, QString>> first{{"TITLE", "Title"}, {"ARTIST", "Artist"}, {"ALBUM", "Album"}, {"ALBUMARTIST", "Album artist"},
        {"TRACKNUMBER", "Track"}, {"DISCNUMBER", "Disc"}, {"DATE", "Year"}, {"GENRE", "Genre"}, {"COMPOSER", "Composer"}, {"BPM", "BPM"}, {"COMMENT", "Comment"}};
    // too long, not words, or codes for computers
    static const QStringList unsaid{"LYRICS", "MUSICBRAINZ", "ACOUSTID", "PICTURE", "COVERART", "SORT", "ASIN", "ITUN", "COMPATIBLE_BRANDS", "MAJOR_BRAND", "MINOR_VERSION"};
    QList<QPair<QString, QString>> out;
    TagLib::FileRef r(t.path.toUtf8().constData(), false);
    if (r.isNull()) return out;
    auto map = r.file()->properties();
    QSet<QString> said{t.name, t.who};
    auto say = [&](const QString &name, const QString &value) {
        if (value.isEmpty() || value == "0" || said.contains(value)) return;
        said.insert(value);
        out << qMakePair(name, value);
    };
    for (const auto &[key, name] : first) if (map.contains(key)) { say(name, q(map[key].toString(", "))); map.erase(key); }
    for (const auto &[key, value] : map) {
        const QString k = q(key).toUpper();
        if (std::any_of(unsaid.begin(), unsaid.end(), [&](const QString &u) { return k.contains(u); })) continue;
        QString name = k.toLower().replace('_', ' ');
        if (!name.isEmpty()) name[0] = name[0].toUpper();
        say(name, q(value.toString(", ")));
    }
    return out;
}
