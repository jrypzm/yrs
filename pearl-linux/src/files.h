// Everything that is read from music files.
#pragma once
#include "track.h"
#include <QHash>
#include <QImage>
#include <QList>
#include <QStringList>
#include <atomic>

namespace Files {
/** Every sound file in the folders, deep. Files that have not changed since known are not opened again. */
QList<Track> scan(const QStringList &folders, const QHash<QString, Track> &known, const std::atomic_bool &stop);
Track read(const QString &path);
/** The picture inside the file, or one lying next to it. */
QImage cover(const QString &path);
QString quality(const Track &t);
/** All that the file says about itself: name and value. */
QList<QPair<QString, QString>> tags(const Track &t);
bool isSound(const QString &path);
}
