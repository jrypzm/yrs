#pragma once

#include <QFileSystemWatcher>
#include <QObject>
#include <QProcess>
#include <QTimer>

// Follows the Omarchy accent live, hands QML a readable color to put on it,
// and tracks Hyprland's window rounding as `radius`. Colours that are not part
// of the theme are fixed by the app so the test surface stays calm.
class Theme : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString accent READ accent NOTIFY changed)
    Q_PROPERTY(QString accentForeground READ accentForeground NOTIFY changed)
    Q_PROPERTY(int radius READ radius NOTIFY changed)
    Q_PROPERTY(QString mono READ mono CONSTANT)
    Q_PROPERTY(QString sans READ sans CONSTANT)
    Q_PROPERTY(QString background READ background CONSTANT)
    Q_PROPERTY(QString backgroundAlt READ backgroundAlt CONSTANT)
    Q_PROPERTY(QString panel READ panel CONSTANT)
    Q_PROPERTY(QString panelHi READ panelHi CONSTANT)
    Q_PROPERTY(QString border READ border CONSTANT)
    Q_PROPERTY(QString borderSoft READ borderSoft CONSTANT)
    Q_PROPERTY(QString text READ text CONSTANT)
    Q_PROPERTY(QString muted READ muted CONSTANT)
    Q_PROPERTY(QString dim READ dim CONSTANT)
    Q_PROPERTY(QString faint READ faint CONSTANT)
    Q_PROPERTY(QString track READ track CONSTANT)
    Q_PROPERTY(QString error READ error CONSTANT)
    Q_PROPERTY(QString success READ success CONSTANT)
    Q_PROPERTY(QString warning READ warning CONSTANT)

public:
    explicit Theme(const QString &currentDirectory = {}, QObject *parent = nullptr, const QString &hyprctl = {});
    ~Theme() override;

    QString accent() const { return m_accent; }
    QString accentForeground() const;
    int radius() const { return m_radius; }

    QString mono() const { return QStringLiteral("JetBrains Mono"); }
    QString sans() const
    {
#if defined(Q_OS_WIN)
        return QStringLiteral("Segoe UI");
#elif defined(Q_OS_MACOS)
        return QStringLiteral("Helvetica Neue");
#else
        return QStringLiteral("Adwaita Sans");
#endif
    }
    QString background() const { return QStringLiteral("#0d0d0f"); }
    QString backgroundAlt() const { return QStringLiteral("#101014"); }
    QString panel() const { return QStringLiteral("#151519"); }
    QString panelHi() const { return QStringLiteral("#1c1c22"); }
    QString border() const { return QStringLiteral("#282830"); }
    QString borderSoft() const { return QStringLiteral("#1e1e25"); }
    QString text() const { return QStringLiteral("#eceae7"); }
    QString muted() const { return QStringLiteral("#8c8c96"); }
    QString dim() const { return QStringLiteral("#5a5a63"); }
    QString faint() const { return QStringLiteral("#3a3a43"); }
    QString track() const { return QStringLiteral("#1f1f26"); }
    QString error() const { return QStringLiteral("#ff5f56"); }
    QString success() const { return QStringLiteral("#6fd08a"); }
    QString warning() const { return QStringLiteral("#f0b35f"); }

    static QString readAccent(const QString &path);

signals:
    void changed();

private:
    void reload();
    void refreshRounding();

    QString m_directory;
    QString m_accent = QStringLiteral("#FFD60A");
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
    QString m_hyprctl;
    int m_radius = 0;
    QProcess m_roundingProcess;
    QTimer m_roundingPoll, m_roundingTimeout;
};
