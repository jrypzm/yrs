// What the screens talk to.
#pragma once
#include "models.h"
#include "player.h"
#include "queue.h"
#include <QColor>
#include <QSettings>
#include <QTimer>
#include <QUrl>
#include <QVariant>
#include <QWindow>
#include <atomic>

class App : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString path READ path NOTIFY songChanged)
    Q_PROPERTY(QString name READ name NOTIFY songChanged)
    Q_PROPERTY(QString who READ who NOTIFY songChanged)
    Q_PROPERTY(QString album READ album NOTIFY songChanged)
    Q_PROPERTY(QString quality READ quality NOTIFY songChanged)
    Q_PROPERTY(qint64 duration READ duration NOTIFY songChanged)
    Q_PROPERTY(qint64 position READ position NOTIFY positionChanged)
    Q_PROPERTY(bool playing READ playing NOTIFY playingChanged)
    Q_PROPERTY(int mode READ mode NOTIFY modeChanged)
    Q_PROPERTY(bool loops READ loops NOTIFY queueChanged)
    Q_PROPERTY(bool loved READ loved NOTIFY lovedChanged)
    Q_PROPERTY(QColor accent READ accent NOTIFY accentChanged)
    Q_PROPERTY(int volume READ volume WRITE setVolume NOTIFY volumeChanged)
    Q_PROPERTY(int total READ total NOTIFY libraryChanged)
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
    Q_PROPERTY(QStringList folders READ folders NOTIFY foldersChanged)
    Q_PROPERTY(QString sort READ sort NOTIFY sortChanged)
    Q_PROPERTY(bool backwards READ backwards NOTIFY sortChanged)
    Q_PROPERTY(bool coverColour READ coverColour WRITE setCoverColour NOTIFY settingsChanged)
    Q_PROPERTY(bool cleanNames READ cleanNames WRITE setCleanNames NOTIFY settingsChanged)
    Q_PROPERTY(bool visible READ visible WRITE setVisible NOTIFY visibleChanged)
    Q_PROPERTY(SongModel *songs READ songs CONSTANT)
    Q_PROPERTY(SongModel *adds READ adds CONSTANT)
    Q_PROPERTY(UpNextModel *upNext READ upNext CONSTANT)
public:
    enum Mode { Off, All, One };
    /** where: a folder for everything this app keeps. */
    explicit App(const QString &where, QObject *parent = nullptr);
    ~App() override;

    QString path() const { return queue.current(); }
    QString name() const { return now().name; }
    QString who() const { return now().who; }
    QString album() const { return now().album; }
    QString quality() const;
    qint64 duration() const { return now().ms; }
    qint64 position() const { return player.isNull() ? 0 : qBound<qint64>(0, player->position(), qMax<qint64>(duration(), 0)); }
    bool playing() const { return player->playing(); }
    int mode() const { return loops() ? int(All) : m_mode; }
    bool loops() const { return queue.loops(); }
    bool loved() const { return lib.loved.contains(path()); }
    QColor accent() const { return m_accent; }
    int volume() const { return m_volume; }
    void setVolume(int v);
    int total() const { return lib.all.size(); }
    bool scanning() const { return m_scanning; }
    QStringList folders() const { return m_folders; }
    QString sort() const { return m_sort; }
    bool backwards() const { return m_backwards; }
    bool coverColour() const { return m_colour; }
    void setCoverColour(bool on);
    bool cleanNames() const { return m_clean; }
    void setCleanNames(bool on);
    bool visible() const { return m_visible; }
    void setVisible(bool on);
    SongModel *songs() { return &m_songs; }
    SongModel *adds() { return &m_adds; }
    UpNextModel *upNext() { return &m_next; }
    const Queue &line() const { return queue; }
    const Track &now() const { const Track *t = lib.find(path()); static const Track none; return t ? *t : none; }

    /** A song in the list on screen: it plays, and the list goes on after it. */
    Q_INVOKABLE void play(int row);
    Q_INVOKABLE void toggle();
    Q_INVOKABLE void next();
    Q_INVOKABLE void previous();
    Q_INVOKABLE void seek(qint64 ms);
    Q_INVOKABLE void jump(int seconds) { seek(qMin(position() + seconds * 1000, qMax<qint64>(0, duration() - 500))); }
    Q_INVOKABLE void nextMode();
    void setMode(int mode);
    Q_INVOKABLE void love(const QString &path);

    Q_INVOKABLE void pick(const QString &path, bool next = false);
    Q_INVOKABLE void unpick(const QString &path);
    /** Rows of the Up next list. */
    Q_INVOKABLE void movePick(int from, int to);
    Q_INVOKABLE void playPick(int row);
    Q_INVOKABLE void clearUpNext();
    Q_INVOKABLE void loopUpNext(bool on);

    Q_INVOKABLE void sortBy(const QString &what);
    Q_INVOKABLE void addFolder(const QUrl &url);
    Q_INVOKABLE void addPath(const QString &path);
    Q_INVOKABLE void removeFolder(const QString &path);
    Q_INVOKABLE void rescan();
    /** Files and folders dropped on the window, or handed over by the file manager. */
    Q_INVOKABLE void open(const QList<QUrl> &urls);
    Q_INVOKABLE QVariantList details(const QString &path) const;
    Q_INVOKABLE QString place(const QString &folder) const;
    Q_INVOKABLE QString clock(qint64 ms) const;
    Q_INVOKABLE QString nameOf(const QString &path) const { const Track *t = lib.find(path); return t ? t->name : QString(); }
    Q_INVOKABLE QString whoOf(const QString &path) const { const Track *t = lib.find(path); return t ? t->who : QString(); }
    Q_INVOKABLE int rowOf(const QString &path) const;
    Q_INVOKABLE void showFile(const QString &path) const;
    /** Says where the pointer is, over whatever part of the window. */
    Q_INVOKABLE void watch(QWindow *w) { w->installEventFilter(this); }
    /** Both at once is possible: a maximised window that also covers the taskbar, and is still maximised without that. */
    Q_INVOKABLE void shapeWindow(QWindow *w, bool screen, bool maximised) const {
        w->setWindowStates((screen ? Qt::WindowFullScreen : Qt::WindowNoState) | (maximised ? Qt::WindowMaximized : Qt::WindowNoState));
        w->setVisible(true); // not show(): that would also undo the size
    }
    Q_INVOKABLE void moveWindow(QWindow *w) const { if (w) w->startSystemMove(); }
    Q_INVOKABLE void resizeWindow(QWindow *w, int edges) const { if (w) w->startSystemResize(Qt::Edges(edges)); }
    Q_INVOKABLE QVariant recall(const QString &key, const QVariant &otherwise) const { return settings.value(key, otherwise); }
    Q_INVOKABLE void remember(const QString &key, const QVariant &value) { settings.setValue(key, value); }
    void save();
    bool eventFilter(QObject *o, QEvent *e) override;
signals:
    void songChanged();
    void positionChanged();
    void sought(qint64 ms);
    void playingChanged();
    void modeChanged();
    void queueChanged();
    void lovedChanged();
    void accentChanged();
    void volumeChanged();
    void libraryChanged();
    void scanningChanged();
    void foldersChanged();
    void sortChanged();
    void settingsChanged();
    void visibleChanged();
    void say(const QString &text);
    void raise();
    void pointer(qreal y);
    void quit();
private:
    void adopt(QList<Track> tracks);
    void order();
    void setQueue(const Queue &q);
    void begin(const QString &path, qint64 ms, bool play);
    int following() const;
    void line_up();
    bool playFile(const QString &path);
    QStringList line_shown() const { return path().isEmpty() ? QStringList() : QStringList{path()} + queue.picks(); }
    void moved(const QString &song);
    void tint();
    void restore();
    void tick();
    void label(Track &t) const;

    QString where;
    QSettings settings;
    Library lib;
    SongModel m_songs{&lib}, m_adds{&lib};
    UpNextModel m_next{&lib};
    QScopedPointer<Player> player;
    Queue queue;
    int m_mode = Off, m_volume = 100, m_errors = 0;
    QColor m_accent{"#DCDCE0"};
    QHash<QString, QColor> m_colours;
    QStringList m_folders;
    QString m_sort, m_wish;
    bool m_backwards = false, m_colour = true, m_clean = true, m_scanning = false, m_again = false, m_visible = true, m_restored = false;
    std::atomic_bool m_stop = false;
    QTimer m_tick, m_save;
};
