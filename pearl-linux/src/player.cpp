#include "player.h"
#include <QByteArray>
#include <QMetaObject>
#include <mpv/client.h>
#include <stdexcept>
#include <vector>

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
    mpv_set_wakeup_callback(mpv, [](void *self) { QMetaObject::invokeMethod(static_cast<Player *>(self), [self] { static_cast<Player *>(self)->events(); }, Qt::QueuedConnection); }, this);
}
Player::~Player() {
    mpv_set_wakeup_callback(mpv, nullptr, nullptr);
    mpv_terminate_destroy(mpv);
}

void Player::command(std::initializer_list<const char *> args) {
    std::vector<const char *> a(args);
    a.push_back(nullptr);
    mpv_command(mpv, a.data());
}

void Player::load(const QString &path, qint64 ms, bool play) {
    m_loaded = false;
    m_next.clear();
    m_base = m_wanted = ms;
    m_since.restart();
    int flag = !play;
    mpv_set_property(mpv, "pause", MPV_FORMAT_FLAG, &flag);
    mpv_set_property_string(mpv, "start", QByteArray::number(ms / 1000.0, 'f', 3).constData());
    command({"loadfile", path.toUtf8().constData(), "replace"});
    int64_t id = -1;
    mpv_get_property(mpv, "playlist/0/id", MPV_FORMAT_INT64, &id);
    m_current = id;
    if (m_playing != play) { m_playing = play; emit playingChanged(); }
}

void Player::setNext(const QString &path) {
    if (path == m_next) return;
    m_next = path;
    command({"playlist-clear"}); // keeps the one playing
    if (!path.isEmpty()) command({"loadfile", path.toUtf8().constData(), "append"});
}

void Player::setPlaying(bool on) {
    m_base = position();
    m_since.restart();
    int flag = !on;
    mpv_set_property(mpv, "pause", MPV_FORMAT_FLAG, &flag);
    if (m_playing != on) { m_playing = on; emit playingChanged(); }
}

void Player::seek(qint64 ms) {
    m_base = m_wanted = ms;
    m_since.restart();
    m_sample.restart();
    if (!m_loaded) return; // taken along once the file is open
    command({"seek", QByteArray::number(ms / 1000.0, 'f', 3).constData(), "absolute+exact"});
    m_wanted = -1;
}

/** Glides between the moments mpv reports, so a line drawn from it never jumps. */
qint64 Player::position() {
    if (!m_playing || !m_loaded) return m_base;
    if (!m_sample.isValid() || m_sample.elapsed() > 900) {
        m_sample.restart();
        double t = 0;
        if (mpv_get_property(mpv, "time-pos", MPV_FORMAT_DOUBLE, &t) >= 0) {
            const qint64 real = qint64(t * 1000), mine = m_base + m_since.elapsed();
            m_base = qAbs(real - mine) > 300 ? real : mine + (real - mine) / 8;
            m_since.restart();
        }
    }
    return m_base + m_since.elapsed();
}

void Player::setVolume(int percent) {
    double v = percent;
    mpv_set_property(mpv, "volume", MPV_FORMAT_DOUBLE, &v);
}

void Player::events() {
    for (;;) {
        const mpv_event *e = mpv_wait_event(mpv, 0);
        if (e->event_id == MPV_EVENT_NONE) return;
        if (e->event_id == MPV_EVENT_FILE_LOADED) {
            m_loaded = true;
            m_sample.restart();
            m_since.restart();
            if (m_wanted > 0) { const qint64 w = m_wanted; double t = 0; mpv_get_property(mpv, "time-pos", MPV_FORMAT_DOUBLE, &t); if (qAbs(t * 1000 - w) > 500) seek(w); }
            m_wanted = -1;
            mpv_set_property_string(mpv, "start", "none"); // only this song resumes in the middle
        } else if (e->event_id == MPV_EVENT_START_FILE) {
            const auto id = static_cast<mpv_event_start_file *>(e->data)->playlist_entry_id;
            if (id == m_current) continue;
            int64_t now = -1;
            mpv_get_property(mpv, "playlist/0/id", MPV_FORMAT_INT64, &now);
            if (now != m_current) continue; // an answer to something already replaced
            m_current = id;
            m_next.clear();
            m_loaded = false;
            m_base = 0;
            m_since.restart();
            mpv_set_property_string(mpv, "start", "none");
            command({"playlist-remove", "0"});
            emit movedOn();
        } else if (e->event_id == MPV_EVENT_END_FILE) {
            const auto *end = static_cast<mpv_event_end_file *>(e->data);
            if (end->playlist_entry_id != m_current) continue;
            const bool alone = m_next.isEmpty();
            if (end->reason == MPV_END_FILE_REASON_ERROR) emit failed(alone);
            else if (end->reason == MPV_END_FILE_REASON_EOF && alone) { m_base = 0; m_loaded = false; if (m_playing) { m_playing = false; emit playingChanged(); } emit finished(); }
        }
    }
}
