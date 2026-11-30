#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

// Turns history into one opinionated next action and a daily session. The
// coach is intentionally conservative: accuracy comes before speed, and the
// user should never have to choose what to practise.
class Coach : public QObject {
    Q_OBJECT

public:
    explicit Coach(QObject *parent = nullptr) : QObject(parent) {}

    QVariantMap evaluate(const QVariantMap &summary, const QStringList &weakKeys, int dailyGoal) const;

    static int levelForWpm(double wpm);
    static QString levelName(int level);
    static int levelTarget(int level);
    static QString gateForLevel(int level);
};
