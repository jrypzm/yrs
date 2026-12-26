// Media keys and KDE's own music controls, over the desktop's shared line (MPRIS).
#pragma once
#include "app.h"
#include <QDBusAbstractAdaptor>
#include <QDBusObjectPath>

class MprisRoot : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2")
    Q_PROPERTY(bool CanQuit READ yes)
    Q_PROPERTY(bool CanRaise READ yes)
    Q_PROPERTY(bool HasTrackList READ no)
    Q_PROPERTY(QString Identity READ identity)
    Q_PROPERTY(QString DesktopEntry READ entry)
    Q_PROPERTY(QStringList SupportedUriSchemes READ schemes)
    Q_PROPERTY(QStringList SupportedMimeTypes READ types)
public:
    explicit MprisRoot(App *app) : QDBusAbstractAdaptor(app), app(app) {}
    bool yes() const { return true; }
    bool no() const { return false; }
    QString identity() const { return "Pearl"; }
    QString entry() const { return "app.yrs.pearl"; }
    QStringList schemes() const { return {"file"}; }
    QStringList types() const { return {"audio/flac", "audio/mpeg", "audio/mp4", "audio/ogg", "audio/opus", "audio/x-wav"}; }
public slots:
    void Raise() { emit app->raise(); }
    void Quit() { emit app->quit(); }
private:
    App *app;
};

class MprisPlayer : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2.Player")
    Q_PROPERTY(QString PlaybackStatus READ status)
    Q_PROPERTY(QString LoopStatus READ loop WRITE setLoop)
    Q_PROPERTY(double Rate READ rate WRITE setRate)
    Q_PROPERTY(QVariantMap Metadata READ metadata)
    Q_PROPERTY(double Volume READ volume WRITE setVolume)
    Q_PROPERTY(qlonglong Position READ position)
    Q_PROPERTY(double MinimumRate READ rate)
    Q_PROPERTY(double MaximumRate READ rate)
    Q_PROPERTY(bool CanGoNext READ can)
    Q_PROPERTY(bool CanGoPrevious READ can)
    Q_PROPERTY(bool CanPlay READ can)
    Q_PROPERTY(bool CanPause READ can)
    Q_PROPERTY(bool CanSeek READ can)
    Q_PROPERTY(bool CanControl READ yes)
public:
    MprisPlayer(App *app, const QString &cache);
    QString status() const { return app->path().isEmpty() ? "Stopped" : app->playing() ? "Playing" : "Paused"; }
    QString loop() const { return app->mode() == App::One ? "Track" : app->mode() == App::All ? "Playlist" : "None"; }
    void setLoop(const QString &s) { app->setMode(s == "Track" ? App::One : s == "Playlist" ? App::All : App::Off); }
    double rate() const { return 1; }
    void setRate(double) {}
    QVariantMap metadata() const;
    double volume() const { return app->volume() / 100.0; }
    void setVolume(double v) { app->setVolume(qRound(v * 100)); }
    qlonglong position() const { return app->position() * 1000; }
    bool can() const { return app->total() > 0; }
    bool yes() const { return true; }
public slots:
    void Next() { app->next(); }
    void Previous() { app->previous(); }
    void Pause() { if (app->playing()) app->toggle(); }
    void PlayPause() { app->toggle(); }
    void Stop() { Pause(); app->seek(0); }
    void Play() { if (!app->playing()) app->toggle(); }
    void Seek(qlonglong by) { app->seek(app->position() + by / 1000); }
    void SetPosition(const QDBusObjectPath &, qlonglong to) { app->seek(to / 1000); }
    void OpenUri(const QString &uri) { app->open({QUrl(uri)}); }
signals:
    void Seeked(qlonglong Position);
private:
    void tell(const QVariantMap &changed);
    void cover();
    App *app;
    QString cache, art, artOf;
};

/** False when a Pearl is already open; that one is asked to come forward and to open the files. */
bool claimBus(App *app, const QString &cache);
bool handOver(const QList<QUrl> &files);
