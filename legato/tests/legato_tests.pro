QT += core gui sql testlib
CONFIG += c++17 testcase console
TARGET = legato_tests
TEMPLATE = app

INCLUDEPATH += ../src

HEADERS += \
    ../src/coach.h \
    ../src/curriculum.h \
    ../src/diagnostics.h \
    ../src/keymap.h \
    ../src/metrics.h \
    ../src/statsstore.h \
    ../src/theme.h \
    ../src/trainer.h \
    ../src/translator.h \
    ../src/typingengine.h \
    ../src/wordlist.h

SOURCES += \
    legato_tests.cpp \
    ../src/coach.cpp \
    ../src/curriculum.cpp \
    ../src/diagnostics.cpp \
    ../src/metrics.cpp \
    ../src/statsstore.cpp \
    ../src/theme.cpp \
    ../src/trainer.cpp \
    ../src/translator.cpp \
    ../src/typingengine.cpp \
    ../src/wordlist.cpp
