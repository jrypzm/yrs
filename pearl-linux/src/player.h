// The sound: mpv, holding the song that plays and the one after it, so they join without a gap.
#pragma once
#include <QElapsedTimer>
#include <QObject>
struct mpv_handle;

class Player : public QObject {
    Q_OBJECT
public:
    explicit Player(QObject *parent = nullptr);
    ~Player() override;
    void load(const QString &path, qint64 ms, bool play);
    /** What follows on its own; empty for nothing. */
    void setNext(const QString &path);
    void setPlaying(bool on);
    bool playing() const { return m_playing; }
    void seek(qint64 ms);
    qint64 position();
    void setVolume(int percent);
signals:
    void movedOn();          // the next song took over by itself
    void finished();         // the end, and nothing follows
    void failed(bool alone); // could not be played; alone when nothing took over
    void playingChanged();
private:
    void events();
    void command(std::initializer_list<const char *> args);
    mpv_handle *mpv = nullptr;
    bool m_playing = false, m_loaded = false;
    qint64 m_current = -1, m_base = 0, m_wanted = -1;
    QString m_next;
    QElapsedTimer m_since, m_sample;
};
