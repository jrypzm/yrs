#pragma once
#include <QQuickAsyncImageProvider>
#include <QThreadPool>
/** image://cover/<radius>/<path>: the cover of a song, cut square, with round corners. Nothing when it has none. */
class CoverProvider : public QQuickAsyncImageProvider {
public:
    explicit CoverProvider(const QString &cache);
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &size) override;
private:
    QString cache;
    QThreadPool pool;
};
