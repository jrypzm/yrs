// The sound: mpv, holding the song that plays and the one after it, so they join without a gap.
// mpv lives on a thread of its own: opening a file or pausing takes it a moment, and the screen must not wait for that.
#pragma once
#include <QElapsedTimer>
#include <QObject>
#include <QThread>
struct mpv_handle;

/** On the sound thread. Every message carries the number of the load it belongs to. */
class Engine : public QObject {
    Q_OBJECT
public:
    explicit Engine(mpv_handle *mpv) : mpv(mpv) {}
    void load(int turn, const QString &path, qint64 ms, bool play);
    void setNext(const QString &path);
    void pause(bool on);
    void seek(qint64 ms);
    void volume(int percent);
    void sample();
    void events();
signals:
    void loaded(int turn, qint64 ms);
    void at(int turn, qint64 ms, qint64 stamp);
    void movedOn(int turn, const QString &path);
    void finished(int turn);
    void failed(int turn, bool alone);
private:
    void command(std::initializer_list<const char *> args);
    mpv_handle *mpv;
    int turn = 0;
    bool open = false;
    qint64 current = -1, wanted = -1;
    QString next;
};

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
    void movedOn(const QString &path); // the next song took over by itself
    void finished();                   // the end, and nothing follows
    void failed(bool alone);           // could not be played; alone when nothing took over
    void playingChanged();
private:
    template <class F> void ask(F f) { QMetaObject::invokeMethod(engine, std::move(f), Qt::QueuedConnection); }
    mpv_handle *mpv = nullptr;
    QThread thread;
    Engine *engine = nullptr;
    int m_turn = 0;
    bool m_playing = false, m_loaded = false;
    qint64 m_base = 0;
    QElapsedTimer m_since, m_sample;
};
