#include "cover.h"
#include "files.h"
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QPainter>
#include <QPainterPath>
#include <QSaveFile>
#include <QUrl>

class CoverJob : public QQuickImageResponse, public QRunnable {
public:
    CoverJob(QString path, double radius, int size, QString cache) : path(std::move(path)), radius(radius), size(size), cache(std::move(cache)) { setAutoDelete(false); }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(image); }
    // never given up halfway: a row that comes back would be left without its cover
    void run() override {
        make();
        emit finished();
    }
private:
    void make() {
        // small ones are kept on disk, so a long list scrolls without opening every file
        const bool small = size <= 200;
        const QString kept = cache + '/' + QCryptographicHash::hash((path + QString::number(QFileInfo(path).lastModified().toSecsSinceEpoch())).toUtf8(), QCryptographicHash::Sha1).toHex() + ".jpg";
        QImage from;
        if (small) from.load(kept);
        if (from.isNull()) {
            from = Files::cover(path);
            if (from.isNull()) return;
            const int s = qMin(from.width(), from.height());
            from = from.copy((from.width() - s) / 2, (from.height() - s) / 2, s, s);
            if (small) { from = from.scaled(200, 200, Qt::KeepAspectRatio, Qt::SmoothTransformation); QSaveFile f(kept); if (f.open(QIODevice::WriteOnly) && from.save(&f, "JPG", 90)) f.commit(); }
        }
        from = from.scaled(size, size, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        image = QImage(size, size, QImage::Format_ARGB32_Premultiplied);
        image.fill(Qt::transparent);
        QPainter p(&image);
        p.setRenderHint(QPainter::Antialiasing);
        QPainterPath shape;
        shape.addRoundedRect(QRectF(0, 0, size, size), radius, radius);
        p.fillPath(shape, QBrush(from));
    }
    QString path;
    double radius;
    int size;
    QString cache;
    QImage image;
};

CoverProvider::CoverProvider(const QString &dir) : cache(dir) {
    QDir().mkpath(cache);
    pool.setMaxThreadCount(3);
}
QQuickImageResponse *CoverProvider::requestImageResponse(const QString &id, const QSize &size) {
    auto *job = new CoverJob(QUrl::fromPercentEncoding(id.section('/', 1).toUtf8()), id.section('/', 0, 0).toDouble(), size.width() > 0 ? size.width() : 64, cache);
    pool.start(job);
    return job;
}
