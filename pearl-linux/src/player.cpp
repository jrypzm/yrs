#include "player.h"
#include <QByteArray>
#include <QDateTime>
#include <mpv/client.h>
#include <stdexcept>
#include <vector>

static qint64 stamp() { return QDateTime::currentMSecsSinceEpoch(); }

// ---------- on the sound thread ----------

void Engine::command(std::initializer_list<const char *> args) {
    std::vector<const char *> a(args);
    a.push_back(nullptr);
    mpv_command(mpv, a.data());
}
void Engine::load(int t, const QString &path, qint64 ms, bool play) {
    events(); // what the last song still had to say is settled first
    turn = t;
    open = false;
    next.clear();
    wanted = ms;
    pause(!play);
    mpv_set_property_string(mpv, "start", QByteArray::number(ms / 1000.0, 'f', 3).constData());
    command({"loadfile", path.toUtf8().constData(), "replace"});
    int64_t id = -1;
    mpv_get_property(mpv, "playlist/0/id", MPV_FORMAT_INT64, &id);
    current = id;
}
void Engine::setNext(const QString &path) {
    if (path == next) return;
    next = path;
    command({"playlist-clear"}); // keeps the one playing
    if (!path.isEmpty()) command({"loadfile", path.toUtf8().constData(), "append"});
}
void Engine::pause(bool on) {
    int flag = on;
    mpv_set_property(mpv, "pause", MPV_FORMAT_FLAG, &flag);
}
void Engine::seek(qint64 ms) {
    wanted = ms;
    if (!open) return; // taken along once the file is open
    command({"seek", QByteArray::number(ms / 1000.0, 'f', 3).constData(), "absolute+exact"});
    wanted = -1;
}
void Engine::volume(int percent) {
    double v = percent;
    mpv_set_property(mpv, "volume", MPV_FORMAT_DOUBLE, &v);
}
void Engine::sample() {
    double t = 0;
    if (open && mpv_get_property(mpv, "time-pos", MPV_FORMAT_DOUBLE, &t) >= 0) emit at(turn, qint64(t * 1000), stamp());
}
void Engine::events() {
    for (;;) {
        const mpv_event *e = mpv_wait_event(mpv, 0);
        if (e->event_id == MPV_EVENT_NONE) return;
        if (e->event_id == MPV_EVENT_FILE_LOADED) {
            open = true;
            double t = 0;
            mpv_get_property(mpv, "time-pos", MPV_FORMAT_DOUBLE, &t);
            const qint64 w = wanted;
            if (w > 0 && qAbs(t * 1000 - w) > 500) seek(w);
            wanted = -1;
            mpv_set_property_string(mpv, "start", "none"); // only this song resumes in the middle
            emit loaded(turn, qMax<qint64>(w, 0));
        } else if (e->event_id == MPV_EVENT_START_FILE) {
            const auto id = static_cast<mpv_event_start_file *>(e->data)->playlist_entry_id;
            int64_t first = -1;
            mpv_get_property(mpv, "playlist/0/id", MPV_FORMAT_INT64, &first);
            if (id == current || first != current) continue; // an answer to something already replaced
            current = id;
            open = false;
            wanted = -1;
            const QString now = std::exchange(next, {});
            mpv_set_property_string(mpv, "start", "none");
            command({"playlist-remove", "0"});
            emit movedOn(turn, now);
        } else if (e->event_id == MPV_EVENT_END_FILE) {
            const auto *end = static_cast<mpv_event_end_file *>(e->data);
            if (end->playlist_entry_id != current) continue;
            const bool alone = next.isEmpty();
            if (end->reason == MPV_END_FILE_REASON_ERROR) emit failed(turn, alone);
            else if (end->reason == MPV_END_FILE_REASON_EOF && alone) { open = false; emit finished(turn); }
        }
    }
}

// ---------- for the screens ----------

Player::Player(QObject *parent) : QObject(parent) {
    mpv = mpv_create();
    if (!mpv) throw std::runtime_error("mpv could not start");
    auto set = [&](const char *k, const char *v) { mpv_set_option_string(mpv, k, v); };
    set("config", "no");
    set("vid", "no");
    set("sid", "no");
    set("audio-display", "no");
    set("cover-art-auto", "no");
    set("sub-auto", "no");
    set("audio-file-auto", "no");
    set("load-scripts", "no");
    set("ytdl", "no");
    set("terminal", "no");
    set("idle", "yes");
    set("gapless-audio", "weak"); // no gap between songs, and each still plays at its own sample rate
    set("prefetch-playlist", "yes");
    set("audio-client-name", "Pearl");
    set("volume-max", "100");
    set("demuxer-max-bytes", "8MiB");
    set("demuxer-max-back-bytes", "4MiB");
    if (const QByteArray ao = qgetenv("PEARL_AO"); !ao.isEmpty()) set("ao", ao.constData());
    if (mpv_initialize(mpv) < 0) throw std::runtime_error("mpv could not start");

    engine = new Engine(mpv);
    engine->moveToThread(&thread);
    thread.setObjectName("sound");
    thread.start();
    // messages about a song that has been replaced since are dropped
    connect(engine, &Engine::loaded, this, [this](int t, qint64) { if (t != m_turn) return; m_loaded = true; m_since.restart(); m_sample.restart(); });
    connect(engine, &Engine::at, this, [this](int t, qint64 ms, qint64 when) {
        if (t != m_turn || !m_playing || !m_loaded) return;
        const qint64 real = ms + (stamp() - when), mine = m_base + m_since.elapsed();
        m_base = qAbs(real - mine) > 300 ? real : mine + (real - mine) / 8;
        m_since.restart();
    });
    connect(engine, &Engine::movedOn, this, [this](int t, const QString &path) { if (t != m_turn) return; m_loaded = false; m_base = 0; emit movedOn(path); });
    connect(engine, &Engine::finished, this, [this](int t) {
        if (t != m_turn) return;
        m_base = 0;
        m_loaded = false;
        if (std::exchange(m_playing, false)) emit playingChanged();
        emit finished();
    });
    connect(engine, &Engine::failed, this, [this](int t, bool alone) { if (t == m_turn) emit failed(alone); });
    mpv_set_wakeup_callback(mpv, [](void *e) { QMetaObject::invokeMethod(static_cast<Engine *>(e), &Engine::events, Qt::QueuedConnection); }, engine);
}
Player::~Player() {
    mpv_set_wakeup_callback(mpv, nullptr, nullptr);
    thread.quit();
    thread.wait();
    delete engine;
    mpv_terminate_destroy(mpv);
}

void Player::load(const QString &path, qint64 ms, bool play) {
    m_loaded = false;
    m_base = ms;
    ask([e = engine, t = ++m_turn, path, ms, play] { e->load(t, path, ms, play); });
    if (m_playing != play) { m_playing = play; emit playingChanged(); }
}
void Player::setNext(const QString &path) { ask([e = engine, path] { e->setNext(path); }); }
void Player::setPlaying(bool on) {
    if (m_playing == on) return;
    m_base = position();
    m_since.restart();
    m_playing = on;
    ask([e = engine, on] { e->pause(!on); });
    emit playingChanged();
}
void Player::seek(qint64 ms) {
    m_base = ms;
    m_since.restart();
    m_sample.restart();
    ask([e = engine, ms] { e->seek(ms); });
}
void Player::setVolume(int percent) { ask([e = engine, percent] { e->volume(percent); }); }

/** Glides between the moments mpv reports, so a line drawn from it never jumps and never waits. */
qint64 Player::position() {
    if (!m_playing || !m_loaded) return m_base;
    if (!m_sample.isValid() || m_sample.elapsed() > 900) {
        m_sample.restart();
        ask([e = engine] { e->sample(); });
    }
    return m_base + m_since.elapsed();
}
