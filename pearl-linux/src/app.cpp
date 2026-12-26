#include "app.h"
#include "colour.h"
#include "files.h"
#include "names.h"
#include <QCollator>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFutureWatcher>
#include <QMouseEvent>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <QtConcurrentRun>
#include <numeric>

static constexpr quint32 CACHE = 0x50454152; // "PEAR"
static constexpr int CACHE_VERSION = 1;

App::App(const QString &dir, QObject *parent) : QObject(parent), where(dir), settings(dir + "/settings.ini", QSettings::IniFormat), player(new Player) {
    QDir().mkpath(where);
    m_mode = settings.value("mode", All).toInt();
    m_volume = settings.value("volume", 100).toInt();
    m_sort = settings.value("sort", "Title").toString();
    m_backwards = settings.value("backwards", false).toBool();
    m_colour = settings.value("coverColour", true).toBool();
    m_clean = settings.value("cleanNames", true).toBool();
    const QString music = QStandardPaths::writableLocation(QStandardPaths::MusicLocation);
    m_folders = settings.value("folders", QDir(music).exists() && music != QDir::homePath() ? QStringList{music} : QStringList{}).toStringList();
    const auto loved = settings.value("loved").toStringList();
    lib.loved = QSet<QString>(loved.begin(), loved.end());
    player->setVolume(m_volume);

    connect(player.data(), &Player::playingChanged, this, [this] { emit playingChanged(); tick(); m_save.start(); });
    connect(player.data(), &Player::movedOn, this, &App::moved);
    connect(player.data(), &Player::finished, this, [this] { player->load(path(), 0, false); line_up(); emit positionChanged(); });
    connect(player.data(), &Player::failed, this, [this](bool alone) {
        emit say(name() + " can’t be played");
        // a whole list of broken files must not spin for ever
        if (++m_errors >= 5) { player->setNext({}); player->setPlaying(false); m_errors = 0; }
        else if (alone) player->setPlaying(false);
    });
    connect(&m_tick, &QTimer::timeout, this, [this] { emit positionChanged(); if (m_errors && position() > 1500) m_errors = 0; });
    m_save.setSingleShot(true);
    m_save.setInterval(600);
    connect(&m_save, &QTimer::timeout, this, &App::save);

    // what was read last time is there at once; the folders are looked through again behind it
    QFile f(where + "/library");
    if (f.open(QIODevice::ReadOnly)) {
        QDataStream s(&f);
        s.setVersion(QDataStream::Qt_6_4);
        quint32 mark = 0;
        int version = 0;
        s >> mark >> version;
        QList<Track> all;
        if (mark == CACHE && version == CACHE_VERSION) s >> all;
        if (s.status() == QDataStream::Ok && !all.isEmpty()) adopt(all);
    }
    rescan();
}
App::~App() {
    m_stop = true;
    save();
}

// ---------- the library ----------

void App::label(Track &t) const {
    const QString raw = t.title.isEmpty() ? Names::file(t.path).section('.', 0, -2) : t.title;
    t.name = m_clean ? Names::title(raw, t.artist) : raw;
    t.who = t.artist.isEmpty() ? QStringLiteral("Unknown artist") : m_clean ? Names::artist(t.artist) : t.artist;
    t.findName = Names::plain(t.name);
    t.find = Names::plain(t.name + ' ' + t.title + ' ' + t.artist + ' ' + t.album + ' ' + t.albumArtist + ' ' + Names::file(t.path));
}

void App::adopt(QList<Track> tracks) {
    const QString before = path();
    lib.all = std::move(tracks);
    lib.at.clear();
    for (int i = 0; i < lib.all.size(); ++i) { label(lib.all[i]); lib.at.insert(lib.all[i].path, i); }
    order();
    if (!m_restored) restore();
    else if (queue.at >= 0) {
        // the song that plays stays, even if its file has just gone
        const Queue q = queue.keep([&](const QString &p) { return lib.at.contains(p) || p == before; });
        if (q != queue) { queue = q; line_up(); emit queueChanged(); }
    }
    m_next.set({});
    m_next.set(line_shown());
    emit libraryChanged();
    emit songChanged();
}

void App::rescan() {
    if (m_scanning) { m_stop = true; m_again = true; return; }
    m_scanning = true;
    m_stop = false;
    emit scanningChanged();
    QHash<QString, Track> known;
    for (const auto &t : lib.all) known.insert(t.path, t);
    auto *w = new QFutureWatcher<QList<Track>>(this);
    connect(w, &QFutureWatcherBase::finished, this, [this, w] {
        const auto found = w->result();
        w->deleteLater();
        m_scanning = false;
        if (std::exchange(m_again, false)) { rescan(); return; }
        const bool same = found.size() == lib.all.size() && std::equal(found.begin(), found.end(), lib.all.begin(), [](const Track &a, const Track &b) { return a.path == b.path && a.mtime == b.mtime && a.size == b.size; });
        if (!same || !m_restored) {
            adopt(found);
            const QList<Track> all = lib.all;
            const QString to = where + "/library";
            (void)QtConcurrent::run([all, to] {
                QSaveFile f(to);
                if (!f.open(QIODevice::WriteOnly)) return;
                QDataStream s(&f);
                s.setVersion(QDataStream::Qt_6_4);
                s << CACHE << CACHE_VERSION << all;
                f.commit();
            });
        }
        emit scanningChanged();
        if (!m_wish.isEmpty()) playFile(std::exchange(m_wish, {}));
    });
    w->setFuture(QtConcurrent::run([folders = m_folders, known, this] {
        auto found = Files::scan(folders, known, m_stop);
        // a drive that is not plugged in has not lost its songs
        for (const auto &f : folders) if (!QDir(f).exists()) for (const auto &t : known) if (t.path.startsWith(f + '/')) found << t;
        return found;
    }));
}

void App::order() {
    QCollator c;
    c.setCaseSensitivity(Qt::CaseInsensitive);
    c.setNumericMode(true);
    QList<QCollatorSortKey> name;
    name.reserve(lib.all.size());
    // punctuation in front does not decide where a name goes
    for (const auto &t : lib.all) { int i = 0; while (i < t.name.size() - 1 && !t.name[i].isLetterOrNumber()) ++i; name << c.sortKey(t.name.mid(i)); }
    QList<int> o(lib.all.size());
    std::iota(o.begin(), o.end(), 0);
    auto by = [&](auto key) { std::stable_sort(o.begin(), o.end(), [&](int a, int b) { const auto x = key(lib.all[a]), y = key(lib.all[b]); return m_backwards ? y < x : x < y; }); };
    std::stable_sort(o.begin(), o.end(), [&](int a, int b) { return m_sort == "Title" && m_backwards ? name[b] < name[a] : name[a] < name[b]; });
    auto text = [&](auto field) {
        QHash<QString, QCollatorSortKey> keys;
        for (const auto &t : lib.all) if (const QString s = field(t); !keys.contains(s)) keys.insert(s, c.sortKey(s));
        by([keys, field](const Track &t) { return *keys.constFind(field(t)); });
    };
    if (m_sort == "Artist") text([](const Track &t) { return t.who; });
    else if (m_sort == "Album") text([](const Track &t) { return t.album; });
    else if (m_sort == "Length") by([](const Track &t) { return t.ms; });
    else if (m_sort == "Date added") by([](const Track &t) { return t.mtime; });
    m_songs.setOrder(o);
    m_adds.setOrder(o);
}
void App::sortBy(const QString &what) {
    // the same again turns it round; dates start with the newest
    m_backwards = what == m_sort ? !m_backwards : what == "Date added";
    m_sort = what;
    settings.setValue("sort", m_sort);
    settings.setValue("backwards", m_backwards);
    order();
    emit sortChanged();
}

void App::addFolder(const QUrl &url) { addPath(url.toLocalFile()); }
void App::addPath(const QString &path) {
    const QString p = QDir::cleanPath(path);
    if (p.isEmpty() || !QDir(p).exists()) return;
    for (const auto &f : m_folders) if (p == f || p.startsWith(f + '/')) { emit say("Already looking in " + Names::file(p)); rescan(); return; }
    m_folders.removeIf([&](const QString &f) { return f.startsWith(p + '/'); });
    m_folders << p;
    settings.setValue("folders", m_folders);
    emit foldersChanged();
    rescan();
}
void App::removeFolder(const QString &path) {
    if (!m_folders.removeOne(path)) return;
    settings.setValue("folders", m_folders);
    emit foldersChanged();
    rescan();
}
bool App::playFile(const QString &p) {
    if (!lib.at.contains(p)) return false;
    QStringList list;
    for (const auto &t : lib.all) list << t.path;
    if (const auto shown = m_songs.around(); shown.contains(p)) list = shown;
    setQueue(queue.start(list, list.indexOf(p)));
    begin(p, 0, true);
    return true;
}
void App::open(const QList<QUrl> &urls) {
    bool started = false;
    for (const auto &u : urls) {
        const QFileInfo f(u.toLocalFile());
        if (f.isDir()) addPath(f.absoluteFilePath());
        else if (f.exists() && Files::isSound(f.fileName())) {
            const QString p = f.absoluteFilePath();
            if (started) { pick(p); continue; } // the others follow it
            started = true;
            if (!playFile(p)) { m_wish = p; addPath(f.absolutePath()); }
        }
    }
}

// ---------- playing ----------

void App::begin(const QString &p, qint64 ms, bool play) {
    player->load(p, ms, play);
    line_up();
    emit songChanged();
    emit lovedChanged();
    emit positionChanged();
    tick();
    tint();
}
int App::following() const {
    if (queue.at < 0) return -1;
    if (m_mode == One && !loops()) return queue.at;
    if (queue.at + 1 < queue.items.size()) return queue.at + 1;
    return loops() || m_mode == All ? 0 : -1;
}
void App::line_up() { const int n = following(); player->setNext(n < 0 ? QString() : queue.items[n].song); }
void App::moved(const QString &song) {
    int n = following();
    if (n < 0 || queue.items[n].song != song) {
        // the line was changed in the very moment one song ran into the next: go by what is heard
        n = -1;
        for (int i = 0; i < queue.items.size() && n < 0; ++i) if (i != queue.at && queue.items[i].song == song) n = i;
        if (n < 0) { next(); return; }
    }
    setQueue(queue.reached(n));
    line_up();
    emit songChanged();
    emit lovedChanged();
    emit positionChanged();
    tick();
    tint();
}
void App::setQueue(const Queue &q) {
    const bool looped = loops();
    queue = q;
    const auto picks = queue.picks();
    m_next.set(line_shown());
    lib.picked = QSet<QString>(picks.begin(), picks.end());
    m_adds.marks(SongModel::Picked);
    m_songs.marks(SongModel::Picked);
    emit queueChanged();
    if (looped != loops()) emit modeChanged();
    m_save.start();
}

void App::play(int row) {
    const auto shown = m_songs.paths();
    if (row < 0 || row >= shown.size()) return;
    const QString song = shown[row];
    const auto list = m_songs.around();
    m_errors = 0;
    setQueue(queue.start(list, list.indexOf(song)));
    begin(song, 0, true);
}
void App::toggle() {
    if (path().isEmpty()) { play(0); return; }
    player->setPlaying(!playing());
    emit positionChanged();
}
void App::next() {
    if (queue.at < 0) return;
    int n = queue.at + 1 < queue.items.size() ? queue.at + 1 : loops() || m_mode != Off ? 0 : -1;
    if (n < 0) return;
    setQueue(queue.reached(n));
    begin(path(), 0, playing());
}
void App::previous() {
    if (queue.at < 0) return;
    if (position() > 3000 || (queue.at == 0 && !loops())) { seek(0); return; }
    setQueue(queue.reached(loops() ? queue.items.size() - 1 : queue.at - 1));
    begin(path(), 0, playing());
}
void App::seek(qint64 ms) {
    if (path().isEmpty()) return;
    ms = qBound<qint64>(0, ms, duration());
    player->seek(ms);
    emit positionChanged();
    emit sought(ms);
    m_save.start();
}
void App::nextMode() { setMode(mode() == All ? One : mode() == One ? Off : All); }
void App::setMode(int m) {
    if (loops() && m != All) setQueue(queue.unloop()); // any other choice ends the round
    m_mode = m;
    settings.setValue("mode", m);
    line_up();
    emit modeChanged();
}
void App::love(const QString &p) {
    if (p.isEmpty()) return;
    if (!lib.loved.remove(p)) lib.loved.insert(p);
    settings.setValue("loved", QStringList(lib.loved.begin(), lib.loved.end()));
    m_songs.marks(SongModel::Loved);
    emit lovedChanged();
}
void App::setVolume(int v) {
    v = qBound(0, v, 100);
    if (v == m_volume) return;
    m_volume = v;
    player->setVolume(v);
    settings.setValue("volume", v);
    emit volumeChanged();
}

// ---------- up next ----------

void App::pick(const QString &p, bool next) {
    if (!lib.at.contains(p)) return;
    if (queue.at < 0) { setQueue(Queue().start({p}, 0)); begin(p, 0, true); return; } // nothing plays yet: the first pick starts
    setQueue(queue.add(p, next));
    line_up();
}
void App::unpick(const QString &p) {
    for (int i : queue.upcoming()) if (queue.items[i].song == p) { setQueue(queue.remove(i)); line_up(); return; }
}
void App::movePick(int from, int to) {
    const auto up = queue.upcoming();
    if (from < 1 || to < 1 || from > up.size() || to > up.size()) return;
    setQueue(queue.move(up[from - 1], up[to - 1]));
    line_up();
}
void App::playPick(int row) {
    const auto up = queue.upcoming();
    if (row < 1 || row > up.size()) return;
    if (loops()) setQueue(queue.reached(up[row - 1]));
    else { const Queue q = queue.move(up[row - 1], queue.at + 1); setQueue(q.reached(q.at + 1)); }
    begin(path(), 0, true);
}
void App::clearUpNext() { setQueue(queue.clear()); line_up(); }
void App::loopUpNext(bool on) {
    if (on == loops()) return;
    if (on && m_mode == One) { m_mode = All; settings.setValue("mode", m_mode); }
    setQueue(on ? queue.loop() : queue.unloop());
    line_up();
}

// ---------- around it ----------

QString App::quality() const { return path().isEmpty() ? QString() : Files::quality(now()); }

void App::tint() {
    const QString p = path();
    auto put = [this](const QColor &c) { if (c != m_accent) { m_accent = c; emit accentChanged(); } };
    if (!m_colour || p.isEmpty()) { put(QColor(m_colour ? "#DCDCE0" : "#F2A27A")); return; }
    if (const auto c = m_colours.constFind(p); c != m_colours.constEnd()) { put(*c); return; }
    auto *w = new QFutureWatcher<QColor>(this);
    connect(w, &QFutureWatcherBase::finished, this, [this, w, p, put] { m_colours.insert(p, w->result()); w->deleteLater(); if (p == path() && m_colour) put(m_colours[p]); });
    w->setFuture(QtConcurrent::run([p] { return pickColour(Files::cover(p)); }));
}
void App::setCoverColour(bool on) { m_colour = on; settings.setValue("coverColour", on); emit settingsChanged(); tint(); }
void App::setCleanNames(bool on) {
    m_clean = on;
    settings.setValue("cleanNames", on);
    for (auto &t : lib.all) label(t);
    order();
    const auto rows = line_shown();
    m_next.set({});
    m_next.set(rows);
    emit settingsChanged();
    emit songChanged();
}

/** The line moves less than a pixel between two ticks; nothing at all happens while paused or out of sight. */
void App::tick() {
    if (playing() && m_visible) m_tick.start(int(qBound(qint64(33), duration() / 2000, qint64(250))));
    else m_tick.stop();
}
void App::setVisible(bool on) { if (on == m_visible) return; m_visible = on; tick(); emit visibleChanged(); emit positionChanged(); }

QVariantList App::details(const QString &p) const {
    QVariantList out;
    const Track *t = lib.find(p);
    if (!t) return out;
    auto add = [&](const QString &k, const QString &v) { if (!v.isEmpty()) out << QVariantMap{{"key", k}, {"value", v}}; };
    add("File", Names::file(p));
    add("Location", Names::place(QFileInfo(p).path()));
    add("Quality", Files::quality(*t));
    add("Size", QStringLiteral("%1 MB").arg(t->size / 1e6, 0, 'f', 1));
    add("Length", Names::clock(t->ms));
    out << QVariantMap{{"key", ""}, {"value", ""}};
    for (const auto &[k, v] : Files::tags(*t)) add(k, v);
    if (out.last().toMap()["key"].toString().isEmpty()) out.removeLast();
    return out;
}
QString App::place(const QString &f) const { return Names::place(f); }
QString App::clock(qint64 ms) const { return Names::clock(ms); }
int App::rowOf(const QString &p) const { return m_songs.paths().indexOf(p); }
void App::showFile(const QString &p) const {
    auto m = QDBusMessage::createMethodCall("org.freedesktop.FileManager1", "/org/freedesktop/FileManager1", "org.freedesktop.FileManager1", "ShowItems");
    m << QStringList{QUrl::fromLocalFile(p).toString(QUrl::FullyEncoded)} << QString();
    if (!QDBusConnection::sessionBus().send(m)) QDesktopServices::openUrl(QUrl::fromLocalFile(QFileInfo(p).path()));
}

bool App::eventFilter(QObject *o, QEvent *e) {
    if (e->type() == QEvent::MouseMove) emit pointer(static_cast<QMouseEvent *>(e)->position().y());
    else if (e->type() == QEvent::Enter) emit pointer(static_cast<QEnterEvent *>(e)->position().y()); // back from the taskbar
    return QObject::eventFilter(o, e);
}

// ---------- where it was ----------

void App::save() {
    if (!m_restored) return;
    QJsonArray songs, picked, rest;
    for (int i = 0; i < queue.items.size(); ++i) { songs << queue.items[i].song; if (queue.items[i].picked) picked << i; }
    QJsonObject o{{"songs", songs}, {"picked", picked}, {"at", queue.at}, {"position", double(position())}};
    if (queue.rest) { for (const auto &s : queue.rest->songs) rest << s; o["rest"] = rest; o["anchor"] = queue.rest->anchor; }
    QSaveFile f(where + "/queue.json");
    if (f.open(QIODevice::WriteOnly)) { f.write(QJsonDocument(o).toJson(QJsonDocument::Compact)); f.commit(); }
}
void App::restore() {
    if (lib.all.isEmpty() && m_scanning) return;
    m_restored = true;
    QFile f(where + "/queue.json");
    if (!f.open(QIODevice::ReadOnly) || queue.at >= 0) return;
    const auto o = QJsonDocument::fromJson(f.readAll()).object();
    Queue q;
    for (const auto &s : o["songs"].toArray()) q.items << Queue::Entry{s.toString(), false};
    for (const auto &i : o["picked"].toArray()) if (q.valid(i.toInt())) q.items[i.toInt()].picked = true;
    q.at = o["at"].toInt(-1);
    if (o.contains("rest")) { Queue::Rest r; for (const auto &s : o["rest"].toArray()) r.songs << s.toString(); r.anchor = o["anchor"].toInt(-1); q.rest = r; }
    const QString was = q.current();
    q = q.keep([&](const QString &p) { return lib.at.contains(p); });
    if (q.at < 0) return;
    setQueue(q);
    begin(path(), path() == was ? qBound(qint64(0), qint64(o["position"].toDouble()), qint64(qMax(0, now().ms - 1000))) : 0, false);
}
