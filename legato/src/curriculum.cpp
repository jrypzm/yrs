#include "curriculum.h"

#include "keymap.h"
#include "statsstore.h"
#include "wordlist.h"

#include <QDateTime>
#include <QRandomGenerator>
#include <QSet>
#include <QtMath>

namespace {
QString accuracyText(int accuracy)
{
    return QStringLiteral("%1% accuracy").arg(accuracy);
}
} // namespace

Curriculum::Curriculum(WordList *words, QObject *parent)
    : QObject(parent), m_words(words)
{
    buildCourse();
}

void Curriculum::load(StatsStore *store)
{
    m_store = store;
    if (m_lessons.isEmpty())
        buildCourse();
    loadProgress(store);
    emit changed();
    emit selectionChanged();
}

void Curriculum::reset(StatsStore *store)
{
    m_store = store;
    m_progress.clear();
    m_placementLevel = 0;
    m_selectedLevel = 1;
    m_selectedIndex = -1;
    saveProgress(store);
    emit changed();
    emit selectionChanged();
}

void Curriculum::buildCourse()
{
    m_stages = {
        {1, QStringLiteral("Home row"),
         QStringLiteral("Posture, anchor, F and J"),
         QStringLiteral("Learn the position every other key returns to. Slow, clean, eyes up.")},
        {2, QStringLiteral("Top row"),
         QStringLiteral("Reach up without leaving home"),
         QStringLiteral("Each finger owns a column. The hand stays anchored while one finger reaches.")},
        {3, QStringLiteral("Bottom row"),
         QStringLiteral("Reach down and come back"),
         QStringLiteral("The awkward reaches: C, B, M, X, Z and the punctuation at the edge.")},
        {4, QStringLiteral("Real text"),
         QStringLiteral("Shift, punctuation, numbers, symbols"),
         QStringLiteral("Capitals with the opposite hand, punctuation without a pause, the full keyboard.")},
        {5, QStringLiteral("Rhythm"),
         QStringLiteral("Words as chunks, eyes ahead"),
         QStringLiteral("Stop thinking letter by letter. Train common words, letter pairs and look-ahead.")},
        {6, QStringLiteral("Speed"),
         QStringLiteral("Pressure, endurance, the record"),
         QStringLiteral("Expose the hands to a higher gear, then make it survive a full test at 98%.")},
    };

    auto add = [this](const QString &id, int level, const QString &title, const QString &subtitle,
                      const QString &why, const QString &how, const QString &watch,
                      const QStringList &keys, const QString &alphabet, const QStringList &patterns,
                      const QStringList &demoKeys, int seconds, int passAccuracy, int aimWpm,
                      bool chunks = false, bool adaptive = false, bool literalOnly = false,
                      int passWpm = 0) {
        Lesson lesson;
        lesson.id = id;
        lesson.level = level;
        lesson.title = title;
        lesson.subtitle = subtitle;
        lesson.why = why;
        lesson.how = how;
        lesson.watch = watch;
        lesson.keys = keys;
        lesson.alphabet = alphabet;
        lesson.patterns = patterns;
        lesson.demoKeys = demoKeys;
        lesson.drillSeconds = seconds;
        lesson.passAccuracy = passAccuracy;
        lesson.aimWpm = aimWpm;
        lesson.passWpm = passWpm;
        lesson.chunks = chunks;
        lesson.adaptive = adaptive;
        lesson.literalOnly = literalOnly;
        m_lessons.append(lesson);
    };

    // Stage 1 — the anchor.
    add(QStringLiteral("setup"), 1, QStringLiteral("Set up to be fast"),
        QStringLiteral("The five-minute setup that removes most tension."),
        QStringLiteral("Speed is a relaxed skill. If your wrists are bent, your shoulders are up or your screen is low, your hands pay for it on every word. A neutral setup lets the fingers move with small, quiet motions instead of forcing speed through tension."),
        QStringLiteral("Feet flat, hips a little higher than your knees. Screen top at or just below eye level, about an arm's length away. Elbows hang loosely, bent past 90 degrees. Float your wrists, curve your fingers as if holding a small ball, and press only until the key registers."),
        QStringLiteral("Do not rest your palms hard on the desk or laptop edge. Do not chase a low, flat hand position. If your forearms burn or your hands tingle, stop and reset; pain is a warning, not a workout."),
        {QStringLiteral("f"), QStringLiteral("j")}, QStringLiteral("fj"),
        {QStringLiteral("ff"), QStringLiteral("jj"), QStringLiteral("fj"), QStringLiteral("jf"),
         QStringLiteral("fff"), QStringLiteral("jjj"), QStringLiteral("fjf"), QStringLiteral("jfj")},
        {QStringLiteral("f"), QStringLiteral("j"), QStringLiteral("f"), QStringLiteral("j")},
        30, 97, 15, false, false, true);

    add(QStringLiteral("home"), 1, QStringLiteral("The home row is home"),
        QStringLiteral("A S D F and J K L ; — the anchor for every reach."),
        QStringLiteral("Touch typing is not a rule about which finger is allowed to move. It is a rule about where the hand returns. Every key is one small reach away from the home row, so the hand never has to search for its next position."),
        QStringLiteral("Find the bumps on F and J with your index fingers. Left pinky on A, ring on S, middle on D, index on F. Right index on J, middle on K, ring on L, pinky on ;. Thumbs rest lightly on Space. After every reach, come back to these eight keys."),
        QStringLiteral("Do not park your fingers on the number row or let the hand drift after a reach. Do not press hard enough to hear the keyboard from another room. The bumps are there so you never need to look down."),
        {QStringLiteral("a"), QStringLiteral("s"), QStringLiteral("d"), QStringLiteral("f"),
         QStringLiteral("j"), QStringLiteral("k"), QStringLiteral("l"), QStringLiteral(";")},
        QStringLiteral("asdfjkl"),
        {QStringLiteral("as"), QStringLiteral("df"), QStringLiteral("jk"), QStringLiteral("l;"),
         QStringLiteral("aa"), QStringLiteral("ss"), QStringLiteral("dd"), QStringLiteral("ff"),
         QStringLiteral("jj"), QStringLiteral("kk"), QStringLiteral("ll"), QStringLiteral(";;")},
        {QStringLiteral("a"), QStringLiteral("s"), QStringLiteral("d"), QStringLiteral("f"),
         QStringLiteral("j"), QStringLiteral("k"), QStringLiteral("l"), QStringLiteral(";")},
        30, 97, 20);

    add(QStringLiteral("edit-keys"), 1, QStringLiteral("Space, Backspace and the edit keys"),
        QStringLiteral("The keys around the letters — and the finger each one wants."),
        QStringLiteral("The letters are only half of typing. Space, Backspace, Enter, Tab and Shift are pressed constantly, and every one of them has a finger. Reach for them with the wrong one and the whole hand leaves the home row, so the next word starts from the wrong place and the errors pile up."),
        QStringLiteral("Space is a thumb — rest both thumbs on the bar and tap with either. Everything at the edges belongs to a pinky: Backspace and Enter are the right pinky reaching up and across; Tab and Caps Lock are the left pinky. Shift is the opposite hand's pinky, held while the other hand types the capital. Reach, tap, and bring the pinky or thumb straight back home."),
        QStringLiteral("Do not reach for Backspace with the ring finger or slide your whole right hand over to find it. Do not hammer Backspace to fix one letter — one tap, then retype. Do not hold Shift with the hand that types the letter, and do not use Caps Lock for a single capital."),
        {QStringLiteral("a"), QStringLiteral("s"), QStringLiteral("d"), QStringLiteral("f"),
         QStringLiteral("j"), QStringLiteral("k"), QStringLiteral("l")},
        QStringLiteral("asdfghjkl"),
        {QStringLiteral("a"), QStringLiteral("sad"), QStringLiteral("lad"), QStringLiteral("ask"),
         QStringLiteral("all"), QStringLiteral("fall"), QStringLiteral("hall"), QStringLiteral("flask"),
         QStringLiteral("glass"), QStringLiteral("gall"), QStringLiteral("salad"), QStringLiteral("dad")},
        {QStringLiteral("space"), QStringLiteral("backspace"), QStringLiteral("enter"), QStringLiteral("tab")},
        45, 97, 20, false, false, true);

    add(QStringLiteral("gh"), 1, QStringLiteral("G and H: the index stretch"),
        QStringLiteral("Two keys in the middle, two index fingers."),
        QStringLiteral("G and H sit between the hands, so they are the first places where a self-taught reach goes wrong. G belongs to the left index; H belongs to the right index. The hand stays put and only the index finger stretches sideways."),
        QStringLiteral("From F, slide the left index right to G and come back. From J, slide the right index left to H and come back. Keep the other three fingers on their home keys. Feel the stretch, not a whole-hand shift."),
        QStringLiteral("Do not use the middle fingers for G and H. Do not move the palm to the middle of the keyboard. If the other fingers lift, slow down until only the index finger travels."),
        {QStringLiteral("g"), QStringLiteral("h")}, QStringLiteral("asdfghjkl"),
        {QStringLiteral("gg"), QStringLiteral("hh"), QStringLiteral("gh"), QStringLiteral("hg"),
         QStringLiteral("fg"), QStringLiteral("jh"), QStringLiteral("ghg"), QStringLiteral("hgh")},
        {QStringLiteral("g"), QStringLiteral("h"), QStringLiteral("f"), QStringLiteral("j")},
        30, 97, 22);

    add(QStringLiteral("home-words"), 1, QStringLiteral("Words from home"),
        QStringLiteral("Turn eight keys into real words."),
        QStringLiteral("Isolated keys become useful when they appear in words. Real words also train the transitions between fingers, which is where speed actually lives. At this stage the win is no looking and no tension, not a big number."),
        QStringLiteral("Type each word as one movement, not eight decisions. Say the word silently, let the fingers find it, and keep your eyes on the screen. If a word goes wrong, correct it calmly and continue; do not restart the drill for one mistake."),
        QStringLiteral("Do not memorise the order of the words. Do not glance at the keyboard to check a key. If your accuracy is under 97%, slow down by 10% until every word is clean."),
        {QStringLiteral("a"), QStringLiteral("s"), QStringLiteral("d"), QStringLiteral("f"),
         QStringLiteral("g"), QStringLiteral("h"), QStringLiteral("j"), QStringLiteral("k"),
         QStringLiteral("l")},
        QStringLiteral("asdfghjkl"),
        {QStringLiteral("as"), QStringLiteral("ask"), QStringLiteral("sad"), QStringLiteral("lad"),
         QStringLiteral("fall"), QStringLiteral("hall"), QStringLiteral("flag"), QStringLiteral("glass")},
        {QStringLiteral("a"), QStringLiteral("d"), QStringLiteral("g"), QStringLiteral("h"),
         QStringLiteral("j"), QStringLiteral(";")},
        45, 97, 25);

    // Stage 2 — reach up.
    add(QStringLiteral("ei"), 2, QStringLiteral("E and I: middle fingers up"),
        QStringLiteral("One row up, no hand movement."),
        QStringLiteral("The middle finger is the strongest finger and owns a full column: E, D, C on the left; I, K, comma on the right. Reaching up to E or I should feel like a small lift, not a wrist rotation."),
        QStringLiteral("Keep D and K under the middle fingers as your anchor. Lift the left middle finger to E and return to D. Lift the right middle finger to I and return to K. The rest of the hand stays quiet."),
        QStringLiteral("Do not let the index fingers take E or I because they feel faster. Do not tilt the whole hand toward the top row. The middle finger does the work."),
        {QStringLiteral("e"), QStringLiteral("i")}, QStringLiteral("asdfghjklei"),
        {QStringLiteral("ee"), QStringLiteral("ii"), QStringLiteral("ei"), QStringLiteral("ie"),
         QStringLiteral("ded"), QStringLiteral("kik"), QStringLiteral("ed"), QStringLiteral("ik")},
        {QStringLiteral("e"), QStringLiteral("i"), QStringLiteral("d"), QStringLiteral("k")},
        30, 97, 28);

    add(QStringLiteral("ru"), 2, QStringLiteral("R and U: index fingers up"),
        QStringLiteral("The busy index fingers take another column."),
        QStringLiteral("Each index finger owns two columns. R and T belong to the left index; Y and U belong to the right. R and U are the closer pair: straight up from F and J."),
        QStringLiteral("From F, lift the left index to R and return. From J, lift the right index to U and return. Keep the middle, ring and pinky fingers resting. Imagine the fingertip moving on a short vertical rail."),
        QStringLiteral("Do not reach with the middle finger for R or U. Do not lift the entire hand off the home row. If the pinky rises, slow down and let it stay heavy."),
        {QStringLiteral("r"), QStringLiteral("u")}, QStringLiteral("asdfghjklru"),
        {QStringLiteral("rr"), QStringLiteral("uu"), QStringLiteral("ru"), QStringLiteral("ur"),
         QStringLiteral("frf"), QStringLiteral("juj"), QStringLiteral("rt"), QStringLiteral("uy")},
        {QStringLiteral("r"), QStringLiteral("u"), QStringLiteral("f"), QStringLiteral("j")},
        30, 97, 30);

    add(QStringLiteral("ty"), 2, QStringLiteral("T and Y: the long reach"),
        QStringLiteral("The top centre keys, and the mistake almost everyone makes."),
        QStringLiteral("T and Y sit above the gap between the hands. They are long index reaches, not middle-finger keys. Getting these two right keeps words such as the, that, you and type from turning into a hand shuffle."),
        QStringLiteral("T is the left index stretching up and slightly right. Y is the right index stretching up and slightly left. Reach, tap, return to F or J. Let the index finger lengthen; do not move the palm."),
        QStringLiteral("T is not a middle-finger key. Y is not a left-hand key. If your hand rotates, the next word starts from the wrong address and the error rate climbs."),
        {QStringLiteral("t"), QStringLiteral("y")}, QStringLiteral("asdfghjklty"),
        {QStringLiteral("tt"), QStringLiteral("yy"), QStringLiteral("ty"), QStringLiteral("yt"),
         QStringLiteral("ftf"), QStringLiteral("jyj"), QStringLiteral("th"), QStringLiteral("ye")},
        {QStringLiteral("t"), QStringLiteral("y"), QStringLiteral("t"), QStringLiteral("y")},
        30, 97, 32);

    add(QStringLiteral("wo"), 2, QStringLiteral("W and O: ring fingers up"),
        QStringLiteral("The ring fingers take their top-row keys."),
        QStringLiteral("W and O belong to the ring fingers. The ring finger is the least independent finger for most people, so this is a coordination lesson, not a strength lesson. Small, clean lifts beat a fast grab."),
        QStringLiteral("From S, lift the left ring finger to W and return. From L, lift the right ring finger to O and return. Keep the pinkies resting and the wrists neutral. Practise the lift slowly enough that the ring finger arrives without the hand tilting."),
        QStringLiteral("Do not use the pinky or middle finger for W and O. Do not let the ring finger collapse sideways. If the hand rotates, reduce the reach height and try again."),
        {QStringLiteral("w"), QStringLiteral("o")}, QStringLiteral("asdfghjklwo"),
        {QStringLiteral("ww"), QStringLiteral("oo"), QStringLiteral("wo"), QStringLiteral("ow"),
         QStringLiteral("sws"), QStringLiteral("lol"), QStringLiteral("we"), QStringLiteral("or")},
        {QStringLiteral("w"), QStringLiteral("o"), QStringLiteral("s"), QStringLiteral("l")},
        30, 97, 34);

    add(QStringLiteral("qp"), 2, QStringLiteral("Q and P: pinky edges"),
        QStringLiteral("The outer keys belong to the smallest fingers."),
        QStringLiteral("Q is the left pinky; P is the right pinky. The pinkies also handle Shift, Tab, Enter and Backspace, so teaching them their letter columns now saves a lot of reaching later. They are weak; use a light, deliberate tap."),
        QStringLiteral("From A, lift the left pinky up and slightly right to Q. From ;, lift the right pinky up and slightly left to P. Return immediately. Keep the other fingers anchored; the pinky should travel alone."),
        QStringLiteral("Do not let the ring finger cover Q or P. Do not drag the whole hand outward. If the pinky is tense, tap softer and slower; accuracy comes before a fast outer reach."),
        {QStringLiteral("q"), QStringLiteral("p")}, QStringLiteral("asdfghjklqp"),
        {QStringLiteral("qq"), QStringLiteral("pp"), QStringLiteral("qp"), QStringLiteral("pq"),
         QStringLiteral("aqa"), QStringLiteral(";p;"), QStringLiteral("qu"), QStringLiteral("op")},
        {QStringLiteral("q"), QStringLiteral("p"), QStringLiteral("a"), QStringLiteral(";")},
        30, 97, 36);

    add(QStringLiteral("top-flow"), 2, QStringLiteral("Top row flow"),
        QStringLiteral("Join the top and home rows in real words."),
        QStringLiteral("A row is not a skill until it disappears into words. This drill mixes both rows so your fingers learn relative distance: how far up is E from D, how far is Y from J, and how quickly they can return."),
        QStringLiteral("Warm up by typing each word slowly once, then repeat at a comfortable pace. Keep your eyes on the screen and read a word ahead. The goal is a smooth loop: reach, press, return, next finger."),
        QStringLiteral("Do not chase speed by lifting the hands higher. Do not let the home row drift upward. If the words feel jagged, reduce the pace until the return to home is automatic."),
        {QStringLiteral("q"), QStringLiteral("w"), QStringLiteral("e"), QStringLiteral("r"),
         QStringLiteral("t"), QStringLiteral("y"), QStringLiteral("u"), QStringLiteral("i"),
         QStringLiteral("o"), QStringLiteral("p")},
        QStringLiteral("asdfghjklqwertyuiop"),
        {QStringLiteral("the"), QStringLiteral("and"), QStringLiteral("you"), QStringLiteral("that"),
         QStringLiteral("with"), QStringLiteral("for"), QStringLiteral("are"), QStringLiteral("not")},
        {QStringLiteral("t"), QStringLiteral("h"), QStringLiteral("e"), QStringLiteral("w"),
         QStringLiteral("o"), QStringLiteral("r"), QStringLiteral("k")},
        45, 97, 40);

    // Stage 3 — reach down.
    add(QStringLiteral("c-comma"), 3, QStringLiteral("C and comma: middle fingers down"),
        QStringLiteral("One row below the anchor."),
        QStringLiteral("C and comma continue the middle-finger column below D and K. Downward reaches are easy to fake with a hand tilt, so this lesson trains a clean vertical drop."),
        QStringLiteral("From D, drop the left middle finger to C and return. From K, drop the right middle finger to comma and return. Keep the index fingers on F and J. The palm stays still."),
        QStringLiteral("Do not reach for C with the left index. Do not use the ring finger for comma. If the wrist drops to help, slow down and keep it floating."),
        {QStringLiteral("c"), QStringLiteral(",")}, QStringLiteral("asdfghjklc"),
        {QStringLiteral("cc"), QStringLiteral("c,c"), QStringLiteral(",c,"), QStringLiteral("dcd"),
         QStringLiteral("k,k"), QStringLiteral("ce"), QStringLiteral(",l"), QStringLiteral("c,cm")},
        {QStringLiteral("c"), QStringLiteral(","), QStringLiteral("d"), QStringLiteral("k")},
        30, 97, 40);

    add(QStringLiteral("vn"), 3, QStringLiteral("V and N: index fingers down"),
        QStringLiteral("Close reaches below F and J."),
        QStringLiteral("V belongs to the left index; N belongs to the right index. They are close to home, which makes them a good place to feel the difference between a finger reach and a hand shift."),
        QStringLiteral("From F, drop the left index to V and return. From J, drop the right index to N and return. Keep the middle fingers relaxed. The motion is short; do not lift the whole hand to make room."),
        QStringLiteral("Do not use the middle finger for V or N. Do not move the index finger sideways before dropping. If the key is missed, look at the finger path in the animation, not at your hands."),
        {QStringLiteral("v"), QStringLiteral("n")}, QStringLiteral("asdfghjklvn"),
        {QStringLiteral("vv"), QStringLiteral("nn"), QStringLiteral("vn"), QStringLiteral("nv"),
         QStringLiteral("fvf"), QStringLiteral("jnj"), QStringLiteral("va"), QStringLiteral("in")},
        {QStringLiteral("v"), QStringLiteral("n"), QStringLiteral("f"), QStringLiteral("j")},
        30, 97, 42);

    add(QStringLiteral("bm"), 3, QStringLiteral("B and M: long index reaches"),
        QStringLiteral("The two bottom-row keys everyone argues about."),
        QStringLiteral("B is the left index finger. M is the right index finger. B is the most commonly misassigned key in self-taught typing; using the right hand or a thumb for it creates a reach that never becomes automatic."),
        QStringLiteral("From F, stretch the left index down and right to B, then return. From J, stretch the right index down and left to M, then return. Keep the other fingers near their home keys; the index does the travelling."),
        QStringLiteral("B is not a right-hand key. M is not a ring-finger key. Do not use the thumb for either. If B and M feel slow, that is expected; clean repetition is what makes the reach disappear."),
        {QStringLiteral("b"), QStringLiteral("m")}, QStringLiteral("asdfghjklbm"),
        {QStringLiteral("bb"), QStringLiteral("mm"), QStringLiteral("bm"), QStringLiteral("mb"),
         QStringLiteral("fbf"), QStringLiteral("jmj"), QStringLiteral("by"), QStringLiteral("me")},
        {QStringLiteral("b"), QStringLiteral("m"), QStringLiteral("f"), QStringLiteral("j")},
        30, 97, 44);

    add(QStringLiteral("x-period"), 3, QStringLiteral("X and period: ring fingers down"),
        QStringLiteral("The bottom row's ring-finger pair."),
        QStringLiteral("X belongs to the left ring finger; period belongs to the right ring finger. The period is the most frequent punctuation mark in normal text, so this small reach matters more than it looks."),
        QStringLiteral("From S, drop the left ring finger to X and return. From L, drop the right ring finger to period and return. Keep the pinkies resting; do not let the hand slide inward to help."),
        QStringLiteral("Do not use the middle finger for X or the pinky for period. Do not reach with a flat finger; keep the fingertip curved and the motion controlled."),
        {QStringLiteral("x"), QStringLiteral(".")}, QStringLiteral("asdfghjklx"),
        {QStringLiteral("xx"), QStringLiteral("x."), QStringLiteral(".x"), QStringLiteral("sxs"),
         QStringLiteral("l.l"), QStringLiteral("ex"), QStringLiteral("ox"), QStringLiteral("x.x")},
        {QStringLiteral("x"), QStringLiteral("."), QStringLiteral("s"), QStringLiteral("l")},
        30, 97, 46);

    add(QStringLiteral("z-slash"), 3, QStringLiteral("Z and slash: pinky down"),
        QStringLiteral("The outer corners of the keyboard."),
        QStringLiteral("Z is the left pinky; slash is the right pinky. These are the longest bottom-row reaches and the easiest places to let the wrist collapse. The pinky should move alone and come home."),
        QStringLiteral("From A, drop the left pinky down and right to Z, then return. From ;, drop the right pinky down and left to slash, then return. Keep the ring fingers anchored and the wrists neutral."),
        QStringLiteral("Do not reach for Z with the ring finger or slash with the ring finger. Do not rotate the forearm. If the outer reach feels unstable, press more lightly and slow the return."),
        {QStringLiteral("z"), QStringLiteral("/")}, QStringLiteral("asdfghjklz"),
        {QStringLiteral("zz"), QStringLiteral("//"), QStringLiteral("z/"), QStringLiteral("/z"),
         QStringLiteral("aza"), QStringLiteral(";/;"), QStringLiteral("zip"), QStringLiteral("oz")},
        {QStringLiteral("z"), QStringLiteral("/"), QStringLiteral("a"), QStringLiteral(";")},
        30, 97, 48);

    add(QStringLiteral("alphabet"), 3, QStringLiteral("The full alphabet"),
        QStringLiteral("All twenty-six letters, one anchor."),
        QStringLiteral("You now have a finger for every letter. This is the integration checkpoint: no new keys, just the whole alphabet moving through real words while the hands stay quiet."),
        QStringLiteral("Type at a pace where you can still name the finger if asked. Keep the eyes up and use the look-ahead habit: read the next word while finishing this one. Return to home after every reach."),
        QStringLiteral("If a specific letter keeps failing, do not grind random words. Note it and use the weak-key lesson later. The goal here is coverage, not a personal best."),
        {QStringLiteral("a"), QStringLiteral("b"), QStringLiteral("c"), QStringLiteral("d"),
         QStringLiteral("e"), QStringLiteral("f"), QStringLiteral("g"), QStringLiteral("h"),
         QStringLiteral("i"), QStringLiteral("j"), QStringLiteral("k"), QStringLiteral("l"),
         QStringLiteral("m"), QStringLiteral("n"), QStringLiteral("o"), QStringLiteral("p"),
         QStringLiteral("q"), QStringLiteral("r"), QStringLiteral("s"), QStringLiteral("t"),
         QStringLiteral("u"), QStringLiteral("v"), QStringLiteral("w"), QStringLiteral("x"),
         QStringLiteral("y"), QStringLiteral("z")},
        QStringLiteral("abcdefghijklmnopqrstuvwxyz"),
        {QStringLiteral("the"), QStringLiteral("quick"), QStringLiteral("brown"), QStringLiteral("fox"),
         QStringLiteral("jumps"), QStringLiteral("over"), QStringLiteral("lazy"), QStringLiteral("dog")},
        {QStringLiteral("b"), QStringLiteral("y"), QStringLiteral("g"), QStringLiteral("h"),
         QStringLiteral("v"), QStringLiteral("n")},
        60, 97, 50);

    // Stage 4 — real text.
    add(QStringLiteral("shift"), 4, QStringLiteral("Shift: capitals without a twist"),
        QStringLiteral("One hand holds, the other hand types."),
        QStringLiteral("A capital is a two-hand chord: the pinky of the opposite hand holds Shift while the letter finger presses. Using the same hand for both twists the wrist. Opposite-hand Shift keeps the letter finger free and the hand straight."),
        QStringLiteral("For a capital typed with the left hand, hold the right Shift with the right pinky. For a capital typed with the right hand, hold the left Shift with the left pinky. Release Shift immediately, return the pinky to ; or A, and continue."),
        QStringLiteral("Do not use Caps Lock for single capitals. Do not hold Shift with the same hand that types the letter. Do not leave Shift down after the capital; that is how a whole word becomes uppercase."),
        {QStringLiteral("shift")}, QString(),
        {QStringLiteral("The"), QStringLiteral("And"), QStringLiteral("That"), QStringLiteral("With"),
         QStringLiteral("For"), QStringLiteral("You"), QStringLiteral("Are"), QStringLiteral("Not"),
         QStringLiteral("Ada"), QStringLiteral("Linus"), QStringLiteral("Paris"), QStringLiteral("Monday")},
        {QStringLiteral("T"), QStringLiteral("M"), QStringLiteral("A"), QStringLiteral("N")},
        45, 97, 55, false, false, true);

    add(QStringLiteral("punctuation"), 4, QStringLiteral("Punctuation without a pause"),
        QStringLiteral("Commas, periods, apostrophes, quotes, questions."),
        QStringLiteral("Fast typists lose more time to punctuation than to rare letters. The period and comma are ring/middle reaches, while the apostrophe and semicolon belong to the right pinky. Quotes and questions are chords with the opposite-hand Shift."),
        QStringLiteral("Keep the sentence rhythm: do not stop before a comma, and do not stab at the period. Type the punctuation as part of the word. For quotes and question marks, prepare the opposite Shift while the letter finger moves."),
        QStringLiteral("Do not use the index finger for comma or period. Do not let the pinky drift after an apostrophe. If punctuation breaks your rhythm, drill the sentence slowly until the mark is just another key."),
        {QStringLiteral(","), QStringLiteral("."), QStringLiteral("'"), QStringLiteral(";"),
         QStringLiteral("?"), QStringLiteral("!")}, QString(),
        {QStringLiteral("end."), QStringLiteral("start,"), QStringLiteral("don't"),
         QStringLiteral("we're"), QStringLiteral("wait;"), QStringLiteral("why?"),
         QStringLiteral("yes!"), QStringLiteral("\"quote\""), QStringLiteral("it's"),
         QStringLiteral("today."), QStringLiteral("really?"), QStringLiteral("stop!")},
        {QStringLiteral("."), QStringLiteral(","), QStringLiteral("'"), QStringLiteral(";"),
         QStringLiteral("?"), QStringLiteral("!")},
        60, 97, 55, false, false, true);

    add(QStringLiteral("numbers"), 4, QStringLiteral("The number row"),
        QStringLiteral("Same columns, one row higher."),
        QStringLiteral("Numbers use the same finger columns as the letters below them. 1 and 0 are pinky keys; 2 and 9 ring; 3 and 8 middle; 4/5 and 6/7 index. The hand reaches up and immediately returns home."),
        QStringLiteral("Lift one finger at a time and return to the home row after each digit. For 4 and 5 use the left index; for 6 and 7 use the right index. Keep the wrists neutral and the reach small."),
        QStringLiteral("Do not look down to find a number. Do not leave the hand on the number row between digits. If you need a symbol above a number, hold the opposite Shift and use the same finger."),
        {QStringLiteral("1"), QStringLiteral("2"), QStringLiteral("3"), QStringLiteral("4"),
         QStringLiteral("5"), QStringLiteral("6"), QStringLiteral("7"), QStringLiteral("8"),
         QStringLiteral("9"), QStringLiteral("0")}, QString(),
        {QStringLiteral("1"), QStringLiteral("2"), QStringLiteral("3"), QStringLiteral("4"),
         QStringLiteral("5"), QStringLiteral("6"), QStringLiteral("7"), QStringLiteral("8"),
         QStringLiteral("9"), QStringLiteral("0"), QStringLiteral("10"), QStringLiteral("42"),
         QStringLiteral("365"), QStringLiteral("2026"), QStringLiteral("7:30"),
         QStringLiteral("1,250")},
        {QStringLiteral("1"), QStringLiteral("4"), QStringLiteral("7"), QStringLiteral("0")},
        45, 97, 50, false, false, true);

    add(QStringLiteral("symbols"), 4, QStringLiteral("Symbols and code punctuation"),
        QStringLiteral("The complete keyboard, including the awkward ones."),
        QStringLiteral("Symbols are Shift plus a number or a punctuation key. They matter less for prose tests, but they matter for code, email addresses, prices and passwords. The rule is always the same: opposite-hand Shift, same base-key finger."),
        QStringLiteral("Learn the pairs: 1!, 2@, 3#, 4$, 5%, 6^, 7&, 8*, 9(, 0). Brackets, braces and pipes are right-pinky keys; underscore and plus are right-pinky with the left Shift. Type a symbol, release Shift, return home."),
        QStringLiteral("Do not hunt for the symbol with the wrong finger. Do not hold Shift with the same hand. If a symbol is rare, slow down for it; speed on code comes from clean chords, not from guessing."),
        {QStringLiteral("!"), QStringLiteral("@"), QStringLiteral("#"), QStringLiteral("$"),
         QStringLiteral("%"), QStringLiteral("^"), QStringLiteral("&"), QStringLiteral("*"),
         QStringLiteral("("), QStringLiteral(")"), QStringLiteral("_"), QStringLiteral("+"),
         QStringLiteral("{"), QStringLiteral("}"), QStringLiteral("["), QStringLiteral("]"),
         QStringLiteral("|"), QStringLiteral("\\")}, QString(),
        {QStringLiteral("@"), QStringLiteral("#"), QStringLiteral("$"), QStringLiteral("%"),
         QStringLiteral("&"), QStringLiteral("*"), QStringLiteral("("), QStringLiteral(")"),
         QStringLiteral("["), QStringLiteral("]"), QStringLiteral("{"), QStringLiteral("}"),
         QStringLiteral("<"), QStringLiteral(">"), QStringLiteral("+"), QStringLiteral("="),
         QStringLiteral("_"), QStringLiteral("/"), QStringLiteral("\\"), QStringLiteral("|"),
         QStringLiteral("`"), QStringLiteral("~")},
        {QStringLiteral("@"), QStringLiteral("$"), QStringLiteral("_"), QStringLiteral("(")},
        60, 97, 50, false, false, true);

    // Stage 5 — rhythm.
    add(QStringLiteral("common-words"), 5, QStringLiteral("The words that do the work"),
        QStringLiteral("The most common English words, typed as whole movements."),
        QStringLiteral("A small set of words makes up a large share of everyday text. When those words become single motor chunks, your brain stops spending attention on them and can look further ahead. This is the beginning of real speed."),
        QStringLiteral("Type each word as one shape. Do not sound out the letters. Start slowly and let the word repeat; the hand learns the pattern after a few clean repetitions. Keep your eyes on the upcoming word, not the cursor."),
        QStringLiteral("Do not memorise the sequence. Do not sprint through easy words and brake on long ones; keep one steady cadence. If a common word still needs thought, it is a chunk to repeat, not a race to win."),
        {QStringLiteral("a"), QStringLiteral("b"), QStringLiteral("c"), QStringLiteral("d"),
         QStringLiteral("e"), QStringLiteral("f"), QStringLiteral("g"), QStringLiteral("h"),
         QStringLiteral("i"), QStringLiteral("j"), QStringLiteral("k"), QStringLiteral("l"),
         QStringLiteral("m"), QStringLiteral("n"), QStringLiteral("o"), QStringLiteral("p"),
         QStringLiteral("q"), QStringLiteral("r"), QStringLiteral("s"), QStringLiteral("t"),
         QStringLiteral("u"), QStringLiteral("v"), QStringLiteral("w"), QStringLiteral("x"),
         QStringLiteral("y"), QStringLiteral("z")}, QString(),
        {QStringLiteral("the"), QStringLiteral("of"), QStringLiteral("and"), QStringLiteral("to"),
         QStringLiteral("in"), QStringLiteral("a"), QStringLiteral("is"), QStringLiteral("that"),
         QStringLiteral("for"), QStringLiteral("it"), QStringLiteral("with"), QStringLiteral("as"),
         QStringLiteral("was"), QStringLiteral("on"), QStringLiteral("be"), QStringLiteral("at"),
         QStringLiteral("by"), QStringLiteral("this"), QStringLiteral("had"), QStringLiteral("not"),
         QStringLiteral("are"), QStringLiteral("but"), QStringLiteral("from"), QStringLiteral("or"),
         QStringLiteral("have"), QStringLiteral("an"), QStringLiteral("they"), QStringLiteral("which"),
         QStringLiteral("one"), QStringLiteral("you"), QStringLiteral("were"), QStringLiteral("her"),
         QStringLiteral("all"), QStringLiteral("she"), QStringLiteral("there"), QStringLiteral("would"),
         QStringLiteral("their"), QStringLiteral("we"), QStringLiteral("him"), QStringLiteral("been"),
         QStringLiteral("has"), QStringLiteral("when"), QStringLiteral("who"), QStringLiteral("will"),
         QStringLiteral("more"), QStringLiteral("no"), QStringLiteral("if"), QStringLiteral("out"),
         QStringLiteral("so"), QStringLiteral("said"), QStringLiteral("what"), QStringLiteral("up"),
         QStringLiteral("its"), QStringLiteral("about"), QStringLiteral("into"), QStringLiteral("than"),
         QStringLiteral("them"), QStringLiteral("can"), QStringLiteral("only"), QStringLiteral("other"),
         QStringLiteral("new"), QStringLiteral("some"), QStringLiteral("could"), QStringLiteral("time"),
         QStringLiteral("these"), QStringLiteral("two"), QStringLiteral("may"), QStringLiteral("then"),
         QStringLiteral("do"), QStringLiteral("first"), QStringLiteral("any"), QStringLiteral("my"),
         QStringLiteral("now"), QStringLiteral("such"), QStringLiteral("like"), QStringLiteral("our"),
         QStringLiteral("over"), QStringLiteral("man"), QStringLiteral("me"), QStringLiteral("even"),
         QStringLiteral("most"), QStringLiteral("made"), QStringLiteral("after"), QStringLiteral("also"),
         QStringLiteral("did"), QStringLiteral("many"), QStringLiteral("before"), QStringLiteral("must"),
         QStringLiteral("through"), QStringLiteral("back"), QStringLiteral("years"), QStringLiteral("where"),
         QStringLiteral("much"), QStringLiteral("your"), QStringLiteral("way"), QStringLiteral("well"),
         QStringLiteral("down"), QStringLiteral("should"), QStringLiteral("because"), QStringLiteral("each")},
        {QStringLiteral("t"), QStringLiteral("h"), QStringLiteral("e"), QStringLiteral("a"),
         QStringLiteral("n"), QStringLiteral("d")},
        60, 98, 60, false, false, true);

    add(QStringLiteral("chunks"), 5, QStringLiteral("Bigrams and trigrams"),
        QStringLiteral("Train the transitions, not just the letters."),
        QStringLiteral("Common letter combinations are the syllables of typing. TH, HE, IN, ER and ING are reused constantly, and skilled typists fire them as one prepared movement. Alternating hands can overlap; same-finger pairs need a clean lift."),
        QStringLiteral("Type each chunk as a unit, with a small pause between chunks. Feel the rollover: when the next letter uses the other hand, let it start before the first finger fully lifts. Keep the same-finger pairs controlled and separate."),
        QStringLiteral("Do not force overlap on same-finger pairs such as DE or LO; that creates collisions. Do not turn chunks into a speed contest. The win is that the chunk stops needing conscious thought."),
        {QStringLiteral("t"), QStringLiteral("h"), QStringLiteral("e"), QStringLiteral("i"),
         QStringLiteral("n"), QStringLiteral("r"), QStringLiteral("a"), QStringLiteral("o")},
        QString(), {QStringLiteral("th"), QStringLiteral("he"), QStringLiteral("in"),
                   QStringLiteral("er"), QStringLiteral("an"), QStringLiteral("ing"),
                   QStringLiteral("tion"), QStringLiteral("the"), QStringLiteral("and")},
        {QStringLiteral("t"), QStringLiteral("h"), QStringLiteral("e"), QStringLiteral("i"),
         QStringLiteral("n"), QStringLiteral("g")},
        60, 98, 65, true);

    add(QStringLiteral("look-ahead"), 5, QStringLiteral("Read one word ahead"),
        QStringLiteral("Move the bottleneck from the eyes to the hands."),
        QStringLiteral("If your eyes check the letter you are pressing, your hands can never move faster than conscious seeing. Fast typists keep a rolling buffer of one or two words. The hands execute the word they already know while the eyes prepare the next one."),
        QStringLiteral("While typing the current word, look at the next one. Do not move your eyes back to the cursor. Trust the hands and let mistakes be visible in your peripheral vision. Start at a pace where you can maintain the buffer for the whole drill."),
        QStringLiteral("Do not use look-ahead as an excuse to rush. If accuracy falls below 98%, shorten the buffer to one word and slow down. The buffer should make you calmer, not busier."),
        {QStringLiteral("a"), QStringLiteral("b"), QStringLiteral("c"), QStringLiteral("d"),
         QStringLiteral("e"), QStringLiteral("f"), QStringLiteral("g"), QStringLiteral("h"),
         QStringLiteral("i"), QStringLiteral("j"), QStringLiteral("k"), QStringLiteral("l"),
         QStringLiteral("m"), QStringLiteral("n"), QStringLiteral("o"), QStringLiteral("p"),
         QStringLiteral("q"), QStringLiteral("r"), QStringLiteral("s"), QStringLiteral("t"),
         QStringLiteral("u"), QStringLiteral("v"), QStringLiteral("w"), QStringLiteral("x"),
         QStringLiteral("y"), QStringLiteral("z")}, QString(),
        {QStringLiteral("read"), QStringLiteral("ahead"), QStringLiteral("not"), QStringLiteral("down"),
         QStringLiteral("keep"), QStringLiteral("your"), QStringLiteral("eyes"), QStringLiteral("two"),
         QStringLiteral("words"), QStringLiteral("in"), QStringLiteral("front")},
        {QStringLiteral("r"), QStringLiteral("e"), QStringLiteral("a"), QStringLiteral("d")},
        60, 98, 70);

    add(QStringLiteral("weak-keys"), 5, QStringLiteral("Repair your weakest keys"),
        QStringLiteral("A drill built from your own slowest letters."),
        QStringLiteral("Random tests spend most repetitions on keys you already own. Your ceiling lives in the slowest few percent of transitions. This lesson reads your per-key history and builds the drill around the keys that are actually costing you speed."),
        QStringLiteral("Type the drill slowly enough that each weak key gets the correct finger. Then repeat at a normal pace. If the same key keeps failing, isolate it for a few tokens before returning to words. Accuracy first, then one small push."),
        QStringLiteral("Do not avoid the weak key by guessing the word. Do not let a mistake cascade into three more. Correct calmly, reset the rhythm, and continue. The drill is working when the weak key feels boring."),
        {QStringLiteral("a"), QStringLiteral("s"), QStringLiteral("d"), QStringLiteral("f"),
         QStringLiteral("j"), QStringLiteral("k"), QStringLiteral("l")}, QString(),
        {QStringLiteral("the"), QStringLiteral("and"), QStringLiteral("that"), QStringLiteral("with")},
        {QStringLiteral("f"), QStringLiteral("j"), QStringLiteral("d"), QStringLiteral("k")},
        45, 98, 70, false, true);

    // Stage 6 — speed.
    add(QStringLiteral("bursts"), 6, QStringLiteral("Speed bursts"),
        QStringLiteral("A short look at a higher gear, followed by control."),
        QStringLiteral("Short sprints teach the nervous system that faster movement exists. They are seasoning, not the meal. A sloppy 15-second burst is not a new skill; it is a glimpse of one. Always finish with clean typing so the hands remember control."),
        QStringLiteral("Warm up for a minute. Then type one 15-second burst at about 110% of your normal pace, without caring about the final number. Rest, then finish with a calm accuracy run. One or two bursts per session is enough."),
        QStringLiteral("Do not turn every session into a sprint. Do not accept accuracy below 96% in a burst. If your hands tighten or your form changes, stop the burst and return to a pace you can control."),
        {QStringLiteral("a"), QStringLiteral("b"), QStringLiteral("c"), QStringLiteral("d"),
         QStringLiteral("e"), QStringLiteral("f"), QStringLiteral("g"), QStringLiteral("h"),
         QStringLiteral("i"), QStringLiteral("j"), QStringLiteral("k"), QStringLiteral("l"),
         QStringLiteral("m"), QStringLiteral("n"), QStringLiteral("o"), QStringLiteral("p"),
         QStringLiteral("q"), QStringLiteral("r"), QStringLiteral("s"), QStringLiteral("t"),
         QStringLiteral("u"), QStringLiteral("v"), QStringLiteral("w"), QStringLiteral("x"),
         QStringLiteral("y"), QStringLiteral("z")}, QString(),
        {QStringLiteral("the"), QStringLiteral("and"), QStringLiteral("that"), QStringLiteral("with"),
         QStringLiteral("for"), QStringLiteral("you")},
        {QStringLiteral("t"), QStringLiteral("h"), QStringLiteral("e"), QStringLiteral("a"),
         QStringLiteral("n"), QStringLiteral("d")},
        20, 96, 80);

    add(QStringLiteral("pressure"), 6, QStringLiteral("Hold 80 under the clock"),
        QStringLiteral("A full minute at 98% accuracy."),
        QStringLiteral("At speed, one mistake is expensive: a wrong key, a Backspace, a re-type and a moment of lost attention. The skill is not avoiding every error; it is recovering without panicking. This is the first speed checkpoint where the number matters."),
        QStringLiteral("Warm up, then run a clean 60-second test. If you make a mistake, correct it once, breathe out, and keep the rhythm. Do not try to win the lost second back in one reckless burst. Finish at 98% or better."),
        QStringLiteral("Do not restart after a typo. Do not mash Backspace. Do not chase 80 by typing sloppily; the gate includes accuracy for a reason. If you miss, repeat the lesson after a short accuracy drill."),
        {QStringLiteral("a"), QStringLiteral("b"), QStringLiteral("c"), QStringLiteral("d"),
         QStringLiteral("e"), QStringLiteral("f"), QStringLiteral("g"), QStringLiteral("h"),
         QStringLiteral("i"), QStringLiteral("j"), QStringLiteral("k"), QStringLiteral("l"),
         QStringLiteral("m"), QStringLiteral("n"), QStringLiteral("o"), QStringLiteral("p"),
         QStringLiteral("q"), QStringLiteral("r"), QStringLiteral("s"), QStringLiteral("t"),
         QStringLiteral("u"), QStringLiteral("v"), QStringLiteral("w"), QStringLiteral("x"),
         QStringLiteral("y"), QStringLiteral("z")}, QString(),
        {QStringLiteral("the"), QStringLiteral("and"), QStringLiteral("that"), QStringLiteral("with")},
        {QStringLiteral("t"), QStringLiteral("h"), QStringLiteral("e"), QStringLiteral("w")},
        60, 98, 80, false, false, false, 80);

    add(QStringLiteral("endurance"), 6, QStringLiteral("Two minutes at pace"),
        QStringLiteral("Make the speed survive longer than a burst."),
        QStringLiteral("A 15-second number can be adrenaline. A two-minute number is technique. Endurance exposes tension, shallow breathing and a hand position that only works for short runs. Relaxed shoulders and a steady cadence matter more than one fast word."),
        QStringLiteral("Settle into a pace you can hold for the whole two minutes. Keep the wrists floating, breathe normally and let the eyes stay ahead. If you feel yourself tightening, drop the pace slightly instead of stopping."),
        QStringLiteral("Do not sprint the first twenty seconds. Do not hold your breath. Do not continue through pain or numbness. This is a long drill, not a test of toughness."),
        {QStringLiteral("a"), QStringLiteral("b"), QStringLiteral("c"), QStringLiteral("d"),
         QStringLiteral("e"), QStringLiteral("f"), QStringLiteral("g"), QStringLiteral("h"),
         QStringLiteral("i"), QStringLiteral("j"), QStringLiteral("k"), QStringLiteral("l"),
         QStringLiteral("m"), QStringLiteral("n"), QStringLiteral("o"), QStringLiteral("p"),
         QStringLiteral("q"), QStringLiteral("r"), QStringLiteral("s"), QStringLiteral("t"),
         QStringLiteral("u"), QStringLiteral("v"), QStringLiteral("w"), QStringLiteral("x"),
         QStringLiteral("y"), QStringLiteral("z")}, QString(),
        {QStringLiteral("the"), QStringLiteral("and"), QStringLiteral("that"), QStringLiteral("with")},
        {QStringLiteral("t"), QStringLiteral("h"), QStringLiteral("e"), QStringLiteral("a")},
        120, 98, 100, false, false, false, 100);

    add(QStringLiteral("record"), 6, QStringLiteral("The 150 attempt"),
        QStringLiteral("The goal, on the clock: 150 WPM at 98%."),
        QStringLiteral("150 WPM is roughly the top 0.1% of typists. It is rare, it takes months or years of deliberate practice, and no coach can honestly guarantee it. What this lesson guarantees is a clean attempt: the technique, the warmup and the accuracy floor are already built."),
        QStringLiteral("Warm up for five minutes below your top speed. Run one calm 60-second test. If it is not the day, stop; the record is a byproduct of the process, not a thing to force. One or two reach attempts per session, never twenty."),
        QStringLiteral("Do not sacrifice accuracy for a lucky number. Do not change your technique mid-run. Do not treat a miss as failure; log the weak transition and bring it to the next session. Speed follows clean, relaxed repetition."),
        {QStringLiteral("a"), QStringLiteral("b"), QStringLiteral("c"), QStringLiteral("d"),
         QStringLiteral("e"), QStringLiteral("f"), QStringLiteral("g"), QStringLiteral("h"),
         QStringLiteral("i"), QStringLiteral("j"), QStringLiteral("k"), QStringLiteral("l"),
         QStringLiteral("m"), QStringLiteral("n"), QStringLiteral("o"), QStringLiteral("p"),
         QStringLiteral("q"), QStringLiteral("r"), QStringLiteral("s"), QStringLiteral("t"),
         QStringLiteral("u"), QStringLiteral("v"), QStringLiteral("w"), QStringLiteral("x"),
         QStringLiteral("y"), QStringLiteral("z")}, QString(),
        {QStringLiteral("the"), QStringLiteral("and"), QStringLiteral("that"), QStringLiteral("with")},
        {QStringLiteral("t"), QStringLiteral("h"), QStringLiteral("e"), QStringLiteral("a")},
        60, 98, 150, false, false, false, 150);
}

QVariantList Curriculum::levels() const
{
    QVariantList out;
    for (const Stage &stage : m_stages) {
        int total = 0;
        int passed = 0;
        int aims = 0;
        int firstIndex = -1;
        for (int i = 0; i < m_lessons.size(); ++i) {
            if (m_lessons.at(i).level != stage.number)
                continue;
            if (firstIndex < 0)
                firstIndex = i;
            ++total;
            const Progress p = m_progress.value(m_lessons.at(i).id);
            if (p.passed)
                ++passed;
            if (p.aimMet)
                ++aims;
        }
        QVariantMap map;
        map.insert(QStringLiteral("number"), stage.number);
        map.insert(QStringLiteral("name"), stage.name);
        map.insert(QStringLiteral("tagline"), stage.tagline);
        map.insert(QStringLiteral("description"), stage.description);
        map.insert(QStringLiteral("firstIndex"), firstIndex);
        map.insert(QStringLiteral("total"), total);
        map.insert(QStringLiteral("passed"), passed);
        map.insert(QStringLiteral("aims"), aims);
        map.insert(QStringLiteral("unlocked"), firstIndex >= 0 && isUnlocked(firstIndex));
        map.insert(QStringLiteral("complete"), total > 0 && passed == total);
        map.insert(QStringLiteral("mastered"), total > 0 && aims == total);
        map.insert(QStringLiteral("progress"), total > 0 ? double(passed) / total : 0.0);
        out.append(map);
    }
    return out;
}

QVariantList Curriculum::lessons() const
{
    QVariantList out;
    for (int i = 0; i < m_lessons.size(); ++i)
        out.append(lessonMap(i));
    return out;
}

QVariantMap Curriculum::lessonMap(int index) const
{
    if (!validIndex(index))
        return {};

    const Lesson &lesson = m_lessons.at(index);
    const Progress p = m_progress.value(lesson.id);
    const bool unlocked = isUnlocked(index);
    const int recommended = recommendedIndex();

    QVariantMap map;
    map.insert(QStringLiteral("index"), index);
    map.insert(QStringLiteral("id"), lesson.id);
    map.insert(QStringLiteral("level"), lesson.level);
    map.insert(QStringLiteral("levelName"), m_stages.value(lesson.level - 1).name);
    map.insert(QStringLiteral("title"), lesson.title);
    map.insert(QStringLiteral("subtitle"), lesson.subtitle);
    map.insert(QStringLiteral("why"), lesson.why);
    map.insert(QStringLiteral("how"), lesson.how);
    map.insert(QStringLiteral("watch"), lesson.watch);
    map.insert(QStringLiteral("keys"), lesson.keys);
    map.insert(QStringLiteral("demoKeys"), lesson.demoKeys);
    map.insert(QStringLiteral("drillSeconds"), lesson.drillSeconds);
    map.insert(QStringLiteral("passAccuracy"), lesson.passAccuracy);
    map.insert(QStringLiteral("passWpm"), lesson.passWpm);
    map.insert(QStringLiteral("aimWpm"), lesson.aimWpm);
    map.insert(QStringLiteral("unlocked"), unlocked);
    map.insert(QStringLiteral("recommended"), index == recommended);
    map.insert(QStringLiteral("passed"), p.passed);
    map.insert(QStringLiteral("aimMet"), p.aimMet);
    map.insert(QStringLiteral("attempts"), p.attempts);
    map.insert(QStringLiteral("bestWpm"), p.bestWpm);
    map.insert(QStringLiteral("bestAccuracy"), p.bestAccuracy);
    map.insert(QStringLiteral("lastWpm"), p.lastWpm);
    map.insert(QStringLiteral("lastAccuracy"), p.lastAccuracy);
    map.insert(QStringLiteral("passedAt"), p.passedAt);

    QString pass = accuracyText(lesson.passAccuracy);
    if (lesson.passWpm > 0)
        pass += QStringLiteral(" + %1 WPM").arg(lesson.passWpm);
    pass += QStringLiteral(" · %1s drill").arg(lesson.drillSeconds);
    map.insert(QStringLiteral("passText"), pass);

    QString status;
    if (p.passed)
        status = p.aimMet ? QStringLiteral("mastered") : QStringLiteral("passed");
    else if (!unlocked)
        status = QStringLiteral("locked");
    else if (index == recommended)
        status = QStringLiteral("next");
    else
        status = QStringLiteral("open");
    map.insert(QStringLiteral("status"), status);

    QString lockReason;
    if (!unlocked && index > 0)
        lockReason = QStringLiteral("Pass “%1” to unlock.").arg(m_lessons.at(index - 1).title);
    map.insert(QStringLiteral("lockReason"), lockReason);
    return map;
}

QVariantMap Curriculum::selectedLesson() const
{
    return lessonMap(m_selectedIndex);
}

int Curriculum::completedCount() const
{
    int count = 0;
    for (auto it = m_progress.constBegin(); it != m_progress.constEnd(); ++it)
        if (it->passed)
            ++count;
    return count;
}

bool Curriculum::isUnlocked(int index) const
{
    if (!validIndex(index))
        return false;
    if (index == 0)
        return true;
    if (m_lessons.at(index).level <= m_placementLevel)
        return true;
    return m_progress.value(m_lessons.at(index - 1).id).passed;
}

bool Curriculum::levelComplete(int level) const
{
    for (const Lesson &lesson : m_lessons) {
        if (lesson.level != level)
            continue;
        if (!m_progress.value(lesson.id).passed)
            return false;
    }
    return true;
}

int Curriculum::recommendedIndex() const
{
    const int start = m_placementLevel > 0 ? m_placementLevel : 1;
    for (int level = 6; level >= start; --level) {
        for (int i = 0; i < m_lessons.size(); ++i) {
            if (m_lessons.at(i).level != level)
                continue;
            if (!m_progress.value(m_lessons.at(i).id).passed && isUnlocked(i))
                return i;
        }
    }
    for (int i = 0; i < m_lessons.size(); ++i) {
        if (!m_progress.value(m_lessons.at(i).id).passed && isUnlocked(i))
            return i;
    }
    return -1;
}

void Curriculum::selectLevel(int level)
{
    level = qBound(1, level, int(m_stages.size()));
    m_selectedLevel = level;
    m_selectedIndex = -1;
    for (int i = 0; i < m_lessons.size(); ++i) {
        if (m_lessons.at(i).level == level) {
            m_selectedIndex = i;
            break;
        }
    }
    emit selectionChanged();
}

void Curriculum::selectLesson(int index)
{
    if (!validIndex(index))
        return;
    m_selectedIndex = index;
    m_selectedLevel = m_lessons.at(index).level;
    emit selectionChanged();
}

void Curriculum::selectRecommended()
{
    const int index = recommendedIndex();
    if (index < 0) {
        clearSelection();
        return;
    }
    selectLesson(index);
}

void Curriculum::stepLesson(int delta)
{
    if (m_lessons.isEmpty())
        return;
    if (m_selectedIndex < 0) {
        selectRecommended();
        if (m_selectedIndex < 0)
            selectLevel(m_selectedLevel);
        return;
    }

    const int level = m_lessons.at(m_selectedIndex).level;
    QVector<int> indices;
    for (int i = 0; i < m_lessons.size(); ++i)
        if (m_lessons.at(i).level == level)
            indices.append(i);
    if (indices.isEmpty())
        return;

    int pos = indices.indexOf(m_selectedIndex);
    if (pos < 0)
        pos = 0;
    pos = (pos + delta) % indices.size();
    if (pos < 0)
        pos += indices.size();
    selectLesson(indices.at(pos));
}

void Curriculum::stepLevel(int delta)
{
    selectLevel(m_selectedLevel + delta);
}

int Curriculum::nextLessonIndex(int index) const
{
    for (int i = qMax(0, index + 1); i < m_lessons.size(); ++i) {
        if (isUnlocked(i))
            return i;
    }
    return -1;
}

int Curriculum::indexOfId(const QString &id) const
{
    for (int i = 0; i < m_lessons.size(); ++i)
        if (m_lessons.at(i).id == id)
            return i;
    return -1;
}

void Curriculum::clearSelection()
{
    m_selectedIndex = -1;
    emit selectionChanged();
}

bool Curriculum::recordResult(int index, double wpm, double accuracy, double consistency)
{
    Q_UNUSED(consistency)
    if (!validIndex(index))
        return false;

    const Lesson &lesson = m_lessons.at(index);
    Progress &p = m_progress[lesson.id];
    ++p.attempts;
    p.lastWpm = wpm;
    p.lastAccuracy = accuracy;
    p.bestWpm = qMax(p.bestWpm, wpm);
    p.bestAccuracy = qMax(p.bestAccuracy, accuracy);

    const bool accuracyOk = accuracy >= lesson.passAccuracy;
    const bool speedOk = lesson.passWpm <= 0 || wpm >= lesson.passWpm;
    const bool passed = accuracyOk && speedOk;
    if (passed) {
        p.passed = true;
        if (p.passedAt.isEmpty())
            p.passedAt = QDateTime::currentDateTime().toString(Qt::ISODate);
    }
    if (passed && lesson.aimWpm > 0 && wpm >= lesson.aimWpm)
        p.aimMet = true;

    saveProgress(m_store);
    emit changed();
    emit selectionChanged();
    return passed;
}

int Curriculum::unlockFromPlacement(double wpm, double accuracy)
{
    if (accuracy < 95.0)
        return m_placementLevel;
    const int level = levelForPlacement(wpm);
    if (level > m_placementLevel)
        m_placementLevel = level;
    saveProgress(m_store);
    emit changed();
    emit selectionChanged();
    return m_placementLevel;
}

int Curriculum::levelForPlacement(double wpm) const
{
    if (wpm < 30.0)
        return 1;
    if (wpm < 45.0)
        return 2;
    if (wpm < 60.0)
        return 3;
    if (wpm < 80.0)
        return 4;
    if (wpm < 100.0)
        return 5;
    return 6;
}

QVariantMap Curriculum::fingerHint(const QString &key) const
{
    QVariantMap map;
    if (key.isEmpty())
        return map;

    // The keys around the letters — Space, Backspace, Enter, Tab, Caps, Shift.
    if (KeyMap::isNamedKey(key)) {
        const QString lower = key.toLower();
        const QString finger = KeyMap::fingerForNamed(lower);
        map.insert(QStringLiteral("key"), lower);
        map.insert(QStringLiteral("display"), lower);
        map.insert(QStringLiteral("base"), lower);     // KeyboardMap highlights by this name
        map.insert(QStringLiteral("label"), KeyMap::namedLabel(lower));
        map.insert(QStringLiteral("finger"), finger);
        map.insert(QStringLiteral("fingerName"), KeyMap::fingerName(finger));
        map.insert(QStringLiteral("hand"), KeyMap::handForFinger(finger));
        map.insert(QStringLiteral("shift"), false);
        map.insert(QStringLiteral("control"), true);
        if (lower == QStringLiteral("shift")) {
            // Shift is a two-pinky key; name the other one so the demo lights both.
            map.insert(QStringLiteral("shiftFinger"), QStringLiteral("lp"));
            map.insert(QStringLiteral("shiftFingerName"), KeyMap::fingerName(QStringLiteral("lp")));
            map.insert(QStringLiteral("shift"), true);
        }
        return map;
    }

    QString display = key == QStringLiteral("space") ? QStringLiteral(" ") : key;
    const QChar raw = display.at(0);
    QChar base = KeyMap::physicalKey(raw);
    bool shift = KeyMap::needsShift(raw);

    const QString finger = KeyMap::fingerForKey(base);
    map.insert(QStringLiteral("key"), raw.isSpace() ? QStringLiteral("space") : QString(display));
    map.insert(QStringLiteral("display"), raw.isSpace() ? QStringLiteral("space") : QString(display));
    map.insert(QStringLiteral("base"), QString(base));
    map.insert(QStringLiteral("finger"), finger);
    map.insert(QStringLiteral("fingerName"), KeyMap::fingerName(finger));
    map.insert(QStringLiteral("hand"), KeyMap::handForFinger(finger));
    map.insert(QStringLiteral("shift"), shift);
    if (shift) {
        const QString shiftFinger = KeyMap::handForFinger(finger) == QStringLiteral("left") ||
                                    finger == QStringLiteral("thumb") ? QStringLiteral("rp")
                                                                    : QStringLiteral("lp");
        map.insert(QStringLiteral("shiftFinger"), shiftFinger);
        map.insert(QStringLiteral("shiftFingerName"), KeyMap::fingerName(shiftFinger));
    }
    return map;
}

QStringList Curriculum::buildDrill(int index, int count, const QStringList &adaptiveFocus, quint32 seed) const
{
    if (!validIndex(index) || count <= 0)
        return {};

    const Lesson &lesson = m_lessons.at(index);
    QStringList focus = lesson.keys;
    if (lesson.adaptive && !adaptiveFocus.isEmpty())
        focus = adaptiveFocus;
    focus.removeAll(QStringLiteral("shift"));

    QSet<QChar> alphabet;
    for (QChar c : lesson.alphabet) {
        if (c.isLetter())
            alphabet.insert(c.toLower());
    }

    QStringList out;
    if (!lesson.patterns.isEmpty()) {
        const int intro = lesson.literalOnly ? count : qMin(count, qMax(8, count / 3));
        for (int i = 0; i < intro; ++i)
            out.append(lesson.patterns.at(i % lesson.patterns.size()));
    }

    if (out.size() < count && lesson.literalOnly) {
        int cursor = out.size();
        while (out.size() < count) {
            out.append(lesson.patterns.at(cursor % lesson.patterns.size()));
            ++cursor;
        }
    } else if (out.size() < count && m_words) {
        const int remaining = count - out.size();
        if (lesson.chunks)
            out.append(m_words->generateChunks(remaining, focus, alphabet, seed));
        else
            out.append(m_words->generate(remaining, focus, alphabet, seed));
    }

    if (out.isEmpty())
        out.append(QStringLiteral("as"));

    return out;
}

void Curriculum::loadProgress(StatsStore *store)
{
    m_progress.clear();
    m_placementLevel = 0;
    if (!store)
        return;

    const QVariantMap payload = store->setting(QStringLiteral("curriculum.progress")).toMap();
    m_placementLevel = qBound(0, payload.value(QStringLiteral("placement"), 0).toInt(), 6);

    const QVariantMap entries = payload.value(QStringLiteral("lessons")).toMap();
    for (auto it = entries.constBegin(); it != entries.constEnd(); ++it) {
        const QVariantMap value = it.value().toMap();
        Progress p;
        p.passed = value.value(QStringLiteral("passed"), false).toBool();
        p.aimMet = value.value(QStringLiteral("aimMet"), false).toBool();
        p.attempts = value.value(QStringLiteral("attempts"), 0).toInt();
        p.bestWpm = value.value(QStringLiteral("bestWpm"), 0).toDouble();
        p.bestAccuracy = value.value(QStringLiteral("bestAccuracy"), 0).toDouble();
        p.lastWpm = value.value(QStringLiteral("lastWpm"), 0).toDouble();
        p.lastAccuracy = value.value(QStringLiteral("lastAccuracy"), 0).toDouble();
        p.passedAt = value.value(QStringLiteral("passedAt")).toString();
        m_progress.insert(it.key(), p);
    }
}

void Curriculum::saveProgress(StatsStore *store)
{
    if (!store)
        return;

    QVariantMap entries;
    for (auto it = m_progress.constBegin(); it != m_progress.constEnd(); ++it) {
        if (it->attempts <= 0)
            continue;
        QVariantMap value;
        value.insert(QStringLiteral("passed"), it->passed);
        value.insert(QStringLiteral("aimMet"), it->aimMet);
        value.insert(QStringLiteral("attempts"), it->attempts);
        value.insert(QStringLiteral("bestWpm"), it->bestWpm);
        value.insert(QStringLiteral("bestAccuracy"), it->bestAccuracy);
        value.insert(QStringLiteral("lastWpm"), it->lastWpm);
        value.insert(QStringLiteral("lastAccuracy"), it->lastAccuracy);
        value.insert(QStringLiteral("passedAt"), it->passedAt);
        entries.insert(it.key(), value);
    }

    QVariantMap payload;
    payload.insert(QStringLiteral("placement"), m_placementLevel);
    payload.insert(QStringLiteral("lessons"), entries);
    store->setSetting(QStringLiteral("curriculum.progress"), payload);
}
