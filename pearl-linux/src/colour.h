#pragma once
#include <QColor>
#include <QImage>
/** One colour out of a cover, bright enough to read on black. Silver when the cover has none. */
QColor pickColour(const QImage &cover);
