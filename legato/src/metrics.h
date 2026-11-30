#pragma once

#include <QVector>

// Pure typing math. Kept free of UI and engine state so every formula can be
// tested against known inputs.
namespace Metrics {

double wpm(int correctChars, qint64 elapsedMs);
double rawWpm(int totalKeystrokes, qint64 elapsedMs);
double accuracy(int correctKeystrokes, int totalKeystrokes);
double consistency(const QVector<double> &perSecondWpm);
double mean(const QVector<double> &values);
double stddev(const QVector<double> &values);

} // namespace Metrics
