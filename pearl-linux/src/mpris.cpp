#include "mpris.h"
#include "files.h"
#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDir>
#include <QFutureWatcher>
#include <QtConcurrentRun>

static const QString NAME = "org.mpris.MediaPlayer2.pearl", PATH = "/org/mpris/MediaPlayer2", PLAYER = "org.mpris.MediaPlayer2.Player";

MprisPlayer::MprisPlayer(App *app, const QString &dir) : QDBusAbstractAdaptor(app), app(app), cache(dir) {
    setAutoRelaySignals(true);
    connect(app, &App::playingChanged, this, [this] { tell({{"PlaybackStatus", status()}}); });
    connect(app, &App::modeChanged, this, [this] { tell({{"LoopStatus", loop()}}); });
    connect(app, &App::volumeChanged, this, [this] { tell({{"Volume", volume()}}); });
    connect(app, &App::libraryChanged, this, [this] { tell({{"CanPlay", can()}, {"CanPause", can()}, {"CanGoNext", can()}, {"CanGoPrevious", can()}, {"CanSeek", can()}}); });
    connect(app, &App::songChanged, this, [this] { cover(); tell({{"Metadata", metadata()}, {"PlaybackStatus", status()}}); });
    connect(app, &App::sought, this, [this](qint64 ms) { emit Seeked(ms * 1000); });
}
QVariantMap MprisPlayer::metadata() const {
    if (app->path().isEmpty()) return {{"mpris:trackid", QVariant::fromValue(QDBusObjectPath("/org/mpris/MediaPlayer2/TrackList/NoTrack"))}};
    QVariantMap m{{"mpris:trackid", QVariant::fromValue(QDBusObjectPath("/app/yrs/pearl/" + QString::number(qHash(app->path()), 16)))}, {"mpris:length", qlonglong(app->duration()) * 1000},
        {"xesam:title", app->name()}, {"xesam:artist", QStringList{app->who()}}, {"xesam:album", app->album()}, {"xesam:url", QUrl::fromLocalFile(app->path()).toString(QUrl::FullyEncoded)}};
    if (artOf == app->path() && !art.isEmpty()) m["mpris:artUrl"] = QUrl::fromLocalFile(art).toString();
    return m;
}
/** Other programs can only show a picture that is a file. */
void MprisPlayer::cover() {
    const QString p = app->path();
    if (p.isEmpty() || p == artOf) return;
    auto *w = new QFutureWatcher<QString>(this);
    connect(w, &QFutureWatcherBase::finished, this, [this, w, p] { w->deleteLater(); if (p != app->path()) return; art = w->result(); artOf = p; tell({{"Metadata", metadata()}}); });
    w->setFuture(QtConcurrent::run([p, to = cache + "/now-" + QCryptographicHash::hash(p.toUtf8(), QCryptographicHash::Md5).toHex().left(12) + ".jpg"]() -> QString {
        const QImage i = Files::cover(p);
        if (i.isNull()) return {};
        for (const auto &old : QDir(QFileInfo(to).path()).entryInfoList({"now-*.jpg"}, QDir::Files)) if (old.filePath() != to) QFile::remove(old.filePath());
        return i.scaled(512, 512, Qt::KeepAspectRatio, Qt::SmoothTransformation).save(to, "JPG", 90) ? to : QString();
    }));
}
void MprisPlayer::tell(const QVariantMap &changed) {
    auto m = QDBusMessage::createSignal(PATH, "org.freedesktop.DBus.Properties", "PropertiesChanged");
    m << PLAYER << changed << QStringList();
    QDBusConnection::sessionBus().send(m);
}

bool claimBus(App *app, const QString &cache) {
    new MprisRoot(app);
    new MprisPlayer(app, cache);
    auto bus = QDBusConnection::sessionBus();
    return bus.registerObject(PATH, app, QDBusConnection::ExportAdaptors) && bus.registerService(NAME);
}
bool handOver(const QList<QUrl> &files) {
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected() || !bus.interface()->isServiceRegistered(NAME)) return false;
    bus.call(QDBusMessage::createMethodCall(NAME, PATH, "org.mpris.MediaPlayer2", "Raise"));
    if (!files.isEmpty()) { auto m = QDBusMessage::createMethodCall(NAME, PATH, PLAYER, "OpenUri"); m << files.first().toString(QUrl::FullyEncoded); bus.call(m); }
    return true;
}
