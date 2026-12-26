#include "app.h"
#include "cover.h"
#include "mpris.h"
#include <QDir>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QStandardPaths>
#include <clocale>
#include <malloc.h>

int main(int argc, char **argv) {
    mallopt(M_ARENA_MAX, 2); // many helper threads, little memory
    QQuickWindow::setDefaultAlphaBuffer(true); // round window corners
    QGuiApplication gui(argc, argv);
    std::setlocale(LC_NUMERIC, "C"); // mpv insists
    QGuiApplication::setApplicationName("pearl");
    QGuiApplication::setApplicationDisplayName("Pearl");
    QGuiApplication::setApplicationVersion("1.0.2");
    QGuiApplication::setDesktopFileName("app.yrs.pearl");
    QGuiApplication::setWindowIcon(QIcon::fromTheme("app.yrs.pearl", QIcon(":/icons/pearl-128.png")));

    QList<QUrl> files;
    for (const auto &a : gui.arguments().mid(1)) if (!a.startsWith("--")) files << QUrl::fromUserInput(a, QDir::currentPath(), QUrl::AssumeLocalFile);
    if (handOver(files)) return 0;

    for (const char *f : {"inter_regular", "inter_medium", "inter_semibold", "interdisplay_bold"}) QFontDatabase::addApplicationFont(QStringLiteral(":/fonts/%1.ttf").arg(f));

    const QString cache = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/pearl";
    QDir().mkpath(cache);
    App app(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/pearl");
    claimBus(&app, cache);
    QObject::connect(&app, &App::quit, &gui, &QCoreApplication::quit, Qt::QueuedConnection);

    QQmlApplicationEngine engine;
    engine.addImportPath("qrc:/qt/qml");
    engine.addImageProvider("cover", new CoverProvider(cache + "/covers"));
    engine.rootContext()->setContextProperty("app", &app);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &gui, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.load(QUrl("qrc:/qt/qml/Pearl/Main.qml"));
    if (engine.rootObjects().isEmpty()) return 1;
    if (!files.isEmpty()) app.open(files);
    QObject::connect(&app, &App::scanningChanged, &app, [&app] { if (!app.scanning()) malloc_trim(0); });
    return gui.exec();
}
