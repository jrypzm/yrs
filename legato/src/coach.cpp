#include "coach.h"

#include <QtMath>

int Coach::levelForWpm(double wpm)
{
    if (wpm < 40)
        return 0;
    if (wpm < 60)
        return 1;
    if (wpm < 80)
        return 2;
    if (wpm < 100)
        return 3;
    if (wpm < 120)
        return 4;
    return 5;
}

QString Coach::levelName(int level)
{
    switch (level) {
    case 0:
        return QStringLiteral("Foundation");
    case 1:
        return QStringLiteral("Fluency");
    case 2:
        return QStringLiteral("Speed");
    case 3:
        return QStringLiteral("Fast");
    case 4:
        return QStringLiteral("Elite");
    default:
        return QStringLiteral("Record");
    }
}

int Coach::levelTarget(int level)
{
    static const int targets[] = {40, 60, 80, 100, 120, 150};
    return targets[qBound(0, level, 5)];
}

QString Coach::gateForLevel(int level)
{
    const int target = levelTarget(level);
    const int accuracy = level >= 4 ? 98 : 97;
    return QStringLiteral("%1 WPM at %2% on a 60s test").arg(target).arg(accuracy);
}

QVariantMap Coach::evaluate(const QVariantMap &summary, const QStringList &weakKeys, int dailyGoal) const
{
    const int count = summary.value(QStringLiteral("count")).toInt();
    const double avg = summary.value(QStringLiteral("avgWpm")).toDouble();
    const double accuracy = summary.value(QStringLiteral("avgAccuracy")).toDouble();
    const double consistency = summary.value(QStringLiteral("avgConsistency")).toDouble();
    const int daysSincePb = summary.value(QStringLiteral("daysSincePb"), 999).toInt();
    const double weakScore = summary.value(QStringLiteral("weakScore")).toDouble();
    const QStringList rustyKeys = summary.value(QStringLiteral("rustyKeys")).toStringList();
    const int masteredCount = summary.value(QStringLiteral("masteredCount")).toInt();
    const double trendSlope = summary.value(QStringLiteral("trendSlope")).toDouble();

    const int level = levelForWpm(avg);
    const int target = levelTarget(level);
    const int minimum = level == 0 ? 0 : levelTarget(level - 1);
    const double levelProgress = target > minimum
                                     ? qBound(0.0, (avg - minimum) / double(target - minimum), 1.0)
                                     : 0.0;

    QVariantMap recommendation;
    if (count < 1) {
        recommendation.insert(QStringLiteral("title"), QStringLiteral("Take a baseline"));
        recommendation.insert(QStringLiteral("detail"),
                              QStringLiteral("A 60-second test gives us your starting point. Type normally."));
        recommendation.insert(QStringLiteral("action"), QStringLiteral("baseline"));
        recommendation.insert(QStringLiteral("minutes"), 5);
    } else if (accuracy < 96.0) {
        recommendation.insert(QStringLiteral("title"), QStringLiteral("Accuracy reset"));
        recommendation.insert(QStringLiteral("detail"),
                              QStringLiteral("Your average accuracy is below 97%. Slow down by 10% and hit every key."));
        recommendation.insert(QStringLiteral("action"), QStringLiteral("accuracy"));
        recommendation.insert(QStringLiteral("minutes"), 10);
    } else if (weakScore > 1.15 && !weakKeys.isEmpty()) {
        recommendation.insert(QStringLiteral("title"), QStringLiteral("Drill your weak keys"));
        recommendation.insert(QStringLiteral("detail"),
                              QStringLiteral("Your slowest keys are %1. A short focused drill will lift them.")
                                  .arg(weakKeys.join(QStringLiteral(", "))));
        recommendation.insert(QStringLiteral("action"), QStringLiteral("drill"));
        recommendation.insert(QStringLiteral("keys"), weakKeys);
        recommendation.insert(QStringLiteral("minutes"), 8);
    } else if (consistency > 0 && consistency < 75.0) {
        recommendation.insert(QStringLiteral("title"), QStringLiteral("Smooth your rhythm"));
        recommendation.insert(QStringLiteral("detail"),
                              QStringLiteral("Your speed swings a lot. Chunk drills train common letter transitions."));
        recommendation.insert(QStringLiteral("action"), QStringLiteral("chunks"));
        recommendation.insert(QStringLiteral("minutes"), 8);
    } else if (!rustyKeys.isEmpty()) {
        recommendation.insert(QStringLiteral("title"), QStringLiteral("Refresh rusty keys"));
        recommendation.insert(QStringLiteral("detail"),
                              QStringLiteral("%1 were fast once and have slipped. A short review locks them back in — "
                                             "spaced practice is how skills stick.")
                                  .arg(rustyKeys.join(QStringLiteral(", "))));
        recommendation.insert(QStringLiteral("action"), QStringLiteral("drill"));
        recommendation.insert(QStringLiteral("keys"), rustyKeys);
        recommendation.insert(QStringLiteral("minutes"), 6);
    } else if (daysSincePb > 14) {
        recommendation.insert(QStringLiteral("title"), QStringLiteral("Break the plateau"));
        recommendation.insert(QStringLiteral("detail"),
                              QStringLiteral("No personal best in %1 days. Short bursts at 110% speed, then a 60-second test.")
                                  .arg(daysSincePb));
        recommendation.insert(QStringLiteral("action"), QStringLiteral("burst"));
        recommendation.insert(QStringLiteral("minutes"), 8);
    } else if (level >= 4) {
        recommendation.insert(QStringLiteral("title"), QStringLiteral("Build endurance"));
        recommendation.insert(QStringLiteral("detail"),
                              QStringLiteral("Fast typing has to survive longer than a burst. Hold your pace for two minutes."));
        recommendation.insert(QStringLiteral("action"), QStringLiteral("endurance"));
        recommendation.insert(QStringLiteral("minutes"), 10);
    } else {
        recommendation.insert(QStringLiteral("title"), QStringLiteral("Chase the next gate"));
        recommendation.insert(QStringLiteral("detail"),
                              QStringLiteral("Stay at 97% accuracy. Your next gate is %1.").arg(gateForLevel(level)));
        recommendation.insert(QStringLiteral("action"), QStringLiteral("test60"));
        recommendation.insert(QStringLiteral("minutes"), 5);
    }
    recommendation.insert(QStringLiteral("targetWpm"),
                          avg > 0 ? qBound(30, qRound(avg * 1.08), 160) : 40);

    const int goal = qBound(15, dailyGoal, 90);
    const int focusMinutes = goal <= 15 ? 8 : goal <= 25 ? 10 : goal <= 45 ? 15 : 20;
    const int testMinutes = goal <= 25 ? 5 : goal <= 45 ? 10 : 15;
    const int reviewMinutes = goal >= 25 ? 3 : 0;
    const int optionalMinutes = qMax(0, goal - (2 + focusMinutes + testMinutes + reviewMinutes));

    QVariantList plan;
    auto block = [](const QString &title, int minutes, const QString &action, const QString &detail) {
        QVariantMap item;
        item.insert(QStringLiteral("title"), title);
        item.insert(QStringLiteral("minutes"), minutes);
        item.insert(QStringLiteral("action"), action);
        item.insert(QStringLiteral("detail"), detail);
        return item;
    };

    plan.append(block(QStringLiteral("Warm up"), 2, QStringLiteral("drill"),
                      QStringLiteral("Two easy minutes on your weakest keys.")));
    plan.append(block(QStringLiteral("Focus"), focusMinutes,
                      recommendation.value(QStringLiteral("action")).toString(),
                      QStringLiteral("The one thing today is about.")));
    plan.append(block(QStringLiteral("Test"), testMinutes, QStringLiteral("test60"),
                      QStringLiteral("A clean run at 97% accuracy or better.")));
    if (reviewMinutes > 0)
        plan.append(block(QStringLiteral("Review"), reviewMinutes, QStringLiteral("review"),
                          QStringLiteral("Read the three things worth fixing.")));
    if (optionalMinutes > 0)
        plan.append(block(QStringLiteral("Endurance"), optionalMinutes, QStringLiteral("endurance"),
                          QStringLiteral("Hold the pace for longer than feels comfortable.")));

    QVariantMap out;
    out.insert(QStringLiteral("level"), level);
    out.insert(QStringLiteral("levelName"), levelName(level));
    out.insert(QStringLiteral("levelTarget"), target);
    out.insert(QStringLiteral("levelMin"), minimum);
    out.insert(QStringLiteral("levelProgress"), levelProgress);
    out.insert(QStringLiteral("overallProgress"), qBound(0.0, avg / 150.0, 1.0));
    out.insert(QStringLiteral("avgWpm"), avg);
    out.insert(QStringLiteral("pb"), summary.value(QStringLiteral("bestWpm"), 0.0));
    out.insert(QStringLiteral("accuracy"), accuracy);
    out.insert(QStringLiteral("consistency"), consistency);
    out.insert(QStringLiteral("streak"), summary.value(QStringLiteral("streak"), 0));
    out.insert(QStringLiteral("todayMinutes"), summary.value(QStringLiteral("todayMinutes"), 0));
    out.insert(QStringLiteral("dailyGoal"), goal);
    out.insert(QStringLiteral("daysSincePb"), daysSincePb);
    out.insert(QStringLiteral("targetWpm"), recommendation.value(QStringLiteral("targetWpm")));
    out.insert(QStringLiteral("weakKeys"), weakKeys);
    out.insert(QStringLiteral("recommendation"), recommendation);
    out.insert(QStringLiteral("plan"), plan);
    out.insert(QStringLiteral("gate"), gateForLevel(level));
    out.insert(QStringLiteral("plateau"), daysSincePb > 21);
    out.insert(QStringLiteral("masteredCount"), masteredCount);
    out.insert(QStringLiteral("rustyKeys"), rustyKeys);

    // An honest learning-rate read: at the recent slope, how many daily sessions
    // until the next gate. Silent when the trend is flat or falling — no hype.
    QString projection;
    if (trendSlope > 0.08 && avg > 0 && avg < target) {
        const int days = qCeil((target - avg) / trendSlope);
        if (days > 0 && days <= 400)
            projection = QStringLiteral("about %1 session%2 to %3 WPM at your current pace")
                             .arg(days).arg(days == 1 ? QString() : QStringLiteral("s")).arg(target);
    } else if (avg >= target && target < 150) {
        projection = QStringLiteral("You've reached the %1 gate — hold it clean to advance.").arg(target);
    }
    out.insert(QStringLiteral("projection"), projection);
    return out;
}
