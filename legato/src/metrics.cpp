#include "metrics.h"

#include <QtMath>
#include <cmath>

namespace Metrics {

double wpm(int correctChars, qint64 elapsedMs)
{
    if (elapsedMs <= 0)
        return 0.0;
    return (correctChars / 5.0) / (elapsedMs / 60000.0);
}

double rawWpm(int totalKeystrokes, qint64 elapsedMs)
{
    if (elapsedMs <= 0)
        return 0.0;
    return (totalKeystrokes / 5.0) / (elapsedMs / 60000.0);
}

double accuracy(int correctKeystrokes, int totalKeystrokes)
{
    if (totalKeystrokes <= 0)
        return 0.0;
    return 100.0 * correctKeystrokes / totalKeystrokes;
}

double mean(const QVector<double> &values)
{
    if (values.isEmpty())
        return 0.0;
    double sum = 0.0;
    for (double value : values)
        sum += value;
    return sum / values.size();
}

double stddev(const QVector<double> &values)
{
    if (values.size() < 2)
        return 0.0;
    const double average = mean(values);
    double sum = 0.0;
    for (double value : values) {
        const double delta = value - average;
        sum += delta * delta;
    }
    return std::sqrt(sum / values.size());
}

// The same shape MonkeyType uses: convert the coefficient of variation into a
// 0-100 score, so a steady typist scores near 100 and a spiky one near 0.
double consistency(const QVector<double> &perSecondWpm)
{
    if (perSecondWpm.size() < 2)
        return 0.0;
    const double average = mean(perSecondWpm);
    if (average <= 0.0)
        return 0.0;
    const double cv = stddev(perSecondWpm) / average;
    const double score = 100.0 * (1.0 - std::tanh(cv + cv * cv * cv / 3.0 + std::pow(cv, 5) / 5.0));
    return qBound(0.0, score, 100.0);
}

} // namespace Metrics
