// legato — a quiet desk for people who want to type faster.

#include <QFont>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QUrl>
#include <QtQml>

#include "backend.h"
#include "theme.h"
#include "translator.h"
#include "typingview.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    app.setApplicationName("legato");
    app.setApplicationDisplayName("legato");
    app.setApplicationVersion("0.1.0");

    // Matches legato.desktop, so the compositor (Wayland app_id) and the
    // launcher pick up the installed icon.
    app.setDesktopFileName("legato");
    app.setWindowIcon(QIcon::fromTheme("legato"));

    QQuickStyle::setStyle("Material");

    // Bundled so the monospace typing grid renders identically on every OS —
    // including Windows and a fresh Linux where JetBrains Mono is not installed.
    for (const QString &path : {QStringLiteral(":/fonts/JetBrainsMono-Regular.ttf"),
                                QStringLiteral(":/fonts/JetBrainsMono-Medium.ttf"),
                                QStringLiteral(":/fonts/JetBrainsMono-SemiBold.ttf"),
                                QStringLiteral(":/fonts/JetBrainsMono-Bold.ttf")})
        QFontDatabase::addApplicationFont(path);

    Theme theme;
    // The UI sans falls back to each platform's native face.
    QGuiApplication::setFont(QFont(theme.sans(), 11));

    // Installed before anything is translated, and every qsTr() binding is
    // re-evaluated when the Omarchy language changes.
    Translator translator;
    app.installTranslator(&translator);

    Backend backend;

    qmlRegisterType<TypingView>("Legato", 1, 0, "TypingView");

    QQmlApplicationEngine engine;
    QObject::connect(&translator, &Translator::changed, &engine, &QQmlEngine::retranslate);
    engine.rootContext()->setContextProperty("translator", &translator);
    engine.rootContext()->setContextProperty("theme", &theme);
    engine.rootContext()->setContextProperty("backend", &backend);
    engine.load(QUrl("qrc:/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;

    return app.exec();
}
