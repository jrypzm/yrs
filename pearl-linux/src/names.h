#pragma once
#include <QString>
/** Tidy names, on screen only: files and their tags are never changed. */
namespace Names {
QString title(const QString &raw, const QString &artist);
QString artist(const QString &raw);
QString clock(qint64 ms);
QString file(const QString &path);
QString place(const QString &folder);
}
