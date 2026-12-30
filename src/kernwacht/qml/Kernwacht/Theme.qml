pragma Singleton
import QtQuick

// Design-Sprache „Kernwacht 4.0": tiefes Obsidian-Canvas (#090C12) mit
// dezenten Ambient-Lichtern + schwebendem Liquid-Glass-Control-Layer.
// WICHTIG: Qt.rgba() erwartet Floats 0.0..1.0 (niemals 0..255!).
// Alle Animationen zentral als federnde Springs. Bei „Reduzierte Bewegung"
// werden alle Springs kritisch gedämpft (damping 1.0 → kein Overshoot).
QtObject {
    id: root

    // "dark" (Standard) | "light" | "system"
    property string mode: "dark"
    property bool reduceTransparency: false
    property bool reduceMotion: false
    // Textskalierung: 1.0 = Standard, 1.15 = Groß, 1.3 = Extra groß.
    property real fontScale: 1.0

    readonly property bool dark: mode === "dark"
        || (mode === "system" && Qt.styleHints.colorScheme === Qt.Dark)

    // Hilfsfunktion: 0..255 RGB → gültiges Qt-Color-Objekt (nie weiß geklemmt)
    function rgba(r, g, b, a) {
        return Qt.rgba(r / 255.0, g / 255.0, b / 255.0, a)
    }

    // ==================================================================
    // Content-Oberflächen
    // ==================================================================
    readonly property color darkBg: "#090C12"
    readonly property color lightBg: "#F1F3F7"
    readonly property color bg: dark ? darkBg : lightBg

    // Karten/Listen: schlankes transluzentes Glas-Fill (performant, kein Live-Blur nötig)
    readonly property color surfaceGrouped: dark
        ? Qt.rgba(1.0, 1.0, 1.0, 0.048)
        : Qt.rgba(1.0, 1.0, 1.0, 0.86)
    readonly property color surfaceHover: dark
        ? Qt.rgba(1.0, 1.0, 1.0, 0.095)
        : Qt.rgba(0.0, 0.0, 0.0, 0.045)
    readonly property color surfaceElevated: dark
        ? rgba(24, 29, 41, 0.94)
        : Qt.rgba(1.0, 1.0, 1.0, 0.97)
    readonly property color surfaceSubtle: dark
        ? Qt.rgba(1.0, 1.0, 1.0, 0.032)
        : Qt.rgba(0.0, 0.0, 0.0, 0.032)

    readonly property color hairline: dark
        ? Qt.rgba(1.0, 1.0, 1.0, 0.085)
        : Qt.rgba(0.0, 0.0, 0.0, 0.08)
    readonly property color hairlineStrong: dark
        ? Qt.rgba(1.0, 1.0, 1.0, 0.15)
        : Qt.rgba(0.0, 0.0, 0.0, 0.13)
    readonly property color hairlineEffective: reduceTransparency
        ? (dark ? Qt.rgba(1.0, 1.0, 1.0, 0.14) : Qt.rgba(0.0, 0.0, 0.0, 0.16))
        : hairline

    // ==================================================================
    // Typografie-Farben (WCAG-AA in Hell und Dunkel)
    // ==================================================================
    readonly property color textPrimary: dark ? "#F4F6FA" : "#15181E"
    readonly property color textSecondary: dark ? "#9EA6B8" : "#525866"
    readonly property color textTertiary: dark ? "#737B8E" : "#7A818F"
    readonly property color text: textPrimary
    readonly property color subtext: textSecondary

    // ==================================================================
    // Akzente
    // ==================================================================
    readonly property color accent: dark ? "#0A84FF" : "#0066D6"
    readonly property color accentHover: dark ? "#3399FF" : "#0055B3"
    readonly property color accentSoft: dark ? rgba(10, 132, 255, 0.18) : rgba(0, 102, 214, 0.11)
    readonly property color accentText: "#FFFFFF"
    readonly property color ok: dark ? "#30D158" : "#137333"
    readonly property color warn: dark ? "#FFD60A" : "#8A5A00"
    readonly property color danger: dark ? "#FF453A" : "#C81E1E"
    readonly property color teal: dark ? "#64D2FF" : "#006A8A"
    readonly property color indigo: dark ? "#7D7AFF" : "#5E5CE6"
    readonly property color ambientBlue: rgba(56, 120, 255, 0.20)
    readonly property color ambientIndigo: rgba(99, 82, 255, 0.16)
    readonly property color ambientCyan: rgba(45, 212, 255, 0.10)

    // ==================================================================
    // Liquid Glass (echte 0..1 Farben — kein weißes Überstrahlen!)
    // ==================================================================
    readonly property color glassFillTop: reduceTransparency
        ? (dark ? "#161B26" : "#FFFFFF")
        : (dark ? rgba(30, 36, 50, 0.72) : rgba(255, 255, 255, 0.84))
    readonly property color glassFillBottom: reduceTransparency
        ? (dark ? "#11151E" : "#F5F7FA")
        : (dark ? rgba(16, 20, 30, 0.66) : rgba(248, 250, 253, 0.76))
    readonly property color glassSheetTop: reduceTransparency
        ? (dark ? "#1A202D" : "#FFFFFF")
        : (dark ? rgba(28, 33, 46, 0.94) : rgba(255, 255, 255, 0.96))
    readonly property color glassSheetBottom: reduceTransparency
        ? (dark ? "#131720" : "#F7F8FB")
        : (dark ? rgba(17, 21, 31, 0.92) : rgba(247, 249, 252, 0.93))
    readonly property color glassRim: reduceTransparency
        ? (dark ? Qt.rgba(1.0, 1.0, 1.0, 0.10) : Qt.rgba(0.0, 0.0, 0.0, 0.06))
        : (dark ? Qt.rgba(1.0, 1.0, 1.0, 0.22) : Qt.rgba(1.0, 1.0, 1.0, 0.92))
    readonly property color glassSpecular: glassRim
    readonly property color glassBorder: reduceTransparency
        ? (dark ? Qt.rgba(1.0, 1.0, 1.0, 0.16) : Qt.rgba(0.0, 0.0, 0.0, 0.12))
        : (dark ? Qt.rgba(1.0, 1.0, 1.0, 0.12) : Qt.rgba(0.0, 0.0, 0.0, 0.09))
    readonly property color glassEdge: glassBorder
    readonly property color glassGlow: rgba(10, 132, 255, 0.18)
    readonly property color glassTinted: dark ? rgba(26, 31, 44, 0.80) : rgba(255, 255, 255, 0.88)
    readonly property color glassSurface: dark ? rgba(20, 24, 34, 0.88) : rgba(255, 255, 255, 0.90)
    readonly property color glassSidebar: glassSurface
    readonly property color glass: surfaceGrouped

    readonly property color navLens: reduceTransparency
        ? (dark ? "#222B3D" : "#E1E6F0")
        : (dark ? rgba(10, 132, 255, 0.22) : rgba(0, 102, 214, 0.13))
    readonly property color navLensBorder: reduceTransparency
        ? Qt.transparent
        : (dark ? rgba(64, 156, 255, 0.38) : rgba(0, 102, 214, 0.26))
    readonly property color segLens: reduceTransparency
        ? (dark ? "#2B3242" : "#DCE0E8")
        : (dark ? Qt.rgba(1.0, 1.0, 1.0, 0.13) : Qt.rgba(1.0, 1.0, 1.0, 0.96))
    readonly property color segLensBorder: reduceTransparency
        ? Qt.transparent
        : (dark ? Qt.rgba(1.0, 1.0, 1.0, 0.16) : Qt.rgba(0.0, 0.0, 0.0, 0.08))

    // ==================================================================
    // Radien & Layout (schlank & harmonisch)
    // ==================================================================
    readonly property int radiusSidebar: 22
    readonly property int radiusNavItem: 13
    readonly property int radiusGroup: 18
    readonly property int radiusSheet: 24
    readonly property int radiusPill: 999
    readonly property int radius: 18
    readonly property int radiusSmall: 12
    readonly property int radiusLarge: 22
    readonly property int spacing: 12
    readonly property int sidebarWidth: 236
    readonly property int shellMargin: 12

    // ==================================================================
    // Motion (zentral, bouncy & butterweich).
    // Reduced Motion: 120 ms, keine Overshoots, Springs kritisch gedämpft.
    // ==================================================================
    readonly property int animMs: reduceMotion ? 120 : 280
    readonly property int animFastMs: reduceMotion ? 100 : 160
    readonly property int animSlowMs: reduceMotion ? 120 : 420
    readonly property int easingSpring: reduceMotion ? Easing.OutCubic : Easing.OutBack
    readonly property int easingSmooth: Easing.OutCubic
    readonly property int easingBouncy: reduceMotion ? Easing.OutCubic : Easing.OutBack
    readonly property int easingFade: Easing.OutCubic

    // Tactile Press-Feedback (Buttons, Karten, Zeilen)
    readonly property real springPress: 6.2
    readonly property real springPressDamping: reduceMotion ? 1.0 : 0.28
    readonly property real springEpsilon: 0.003
    // Gleitende Linsen (Sidebar, Segmented Controls, Filter-Chips)
    readonly property real springLens: 4.8
    readonly property real springLensDamping: reduceMotion ? 1.0 : 0.30
    // Sanftes Einfliegen (Views, Sheets, Toasts, Accordion)
    readonly property real springEnter: 4.2
    readonly property real springEnterDamping: reduceMotion ? 1.0 : 0.34
    // Spielerisches Pop-Feedback (Badges, Checkmarks, Icons)
    readonly property real springPop: 5.8
    readonly property real springPopDamping: reduceMotion ? 1.0 : 0.24

    // ==================================================================
    // Typografie
    // ==================================================================
    readonly property string fontFamily: "'Adwaita Sans', 'Inter', 'Noto Sans', sans-serif"
    readonly property string monoFamily: "'JetBrains Mono', monospace"
    readonly property real monoSize: 11.5 * fontScale
}
