QT += core gui qml quick quickcontrols2 sql

CONFIG += c++17 release warn_on
TARGET = legato
TEMPLATE = app

HEADERS += \
    src/backend.h \
    src/coach.h \
    src/curriculum.h \
    src/diagnostics.h \
    src/keymap.h \
    src/metrics.h \
    src/statsstore.h \
    src/theme.h \
    src/trainer.h \
    src/translator.h \
    src/typingengine.h \
    src/typingview.h \
    src/wordlist.h

SOURCES += \
    src/backend.cpp \
    src/coach.cpp \
    src/curriculum.cpp \
    src/diagnostics.cpp \
    src/main.cpp \
    src/metrics.cpp \
    src/statsstore.cpp \
    src/theme.cpp \
    src/trainer.cpp \
    src/translator.cpp \
    src/typingengine.cpp \
    src/typingview.cpp \
    src/wordlist.cpp

RESOURCES += src/resources.qrc
