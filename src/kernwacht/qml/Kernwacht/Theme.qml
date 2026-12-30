pragma Singleton
import QtQuick

// Design-System „Kernwacht 5.0“: ruhiger, klassischer Apple Dark Mode
// (macOS-Stil) mit sauberer Tiefenstaffelung, klaren Hairlines und präzisem
// System-Blau. Hellmodus folgt exakt demselben Prinzip.
// WICHTIG: Qt.rgba() erwartet Floats 0.0..1.0 (niemals 0..255!).
QtObject {
    id: root

    // "dark" (Standard) | "light" | "system"
    property string mode: "dark"
    property bool reduceTransparency: false
    property bool reduceMotion: false
    // Textskalierung: 1.0 = Standard, 1.12 = Groß, 1.25 = Extra groß.
    property real fontScale: 1.0

    readonly property bool dark: mode === "dark"
        || (mode === "system" && Qt.styleHints.colorScheme === Qt.Dark)

    // Hilfsfunktion: 0..255 RGB → gültiges Qt-Color-Objekt (nie weiß geklemmt)
    function rgba(r, g, b, a) {
        return Qt.rgba(r / 255.0, g / 255.0, b / 255.0, a)
    }

    // ==================================================================
    // Oberflächen (klassischer macOS Dark Mode / Light Mode)
    // ==================================================================
    readonly property color darkBg: "#1C1C1E"
    readonly property color lightBg: "#F5F5F7"
    readonly property color bg: dark ? darkBg : lightBg

    readonly property color sidebarBg: dark ? "#161618" : "#ECECEE"
    readonly property color sidebarBorder: dark
        ? Qt.rgba(1.0, 1.0, 1.0, 0.07)
        : Qt.rgba(0.0, 0.0, 0.0, 0.09)

    // Karten / Inset Grouped Sections
    readonly property color surfaceGrouped: dark ? "#252527" : "#FFFFFF"
    readonly property color surfaceHover: dark ? "#2E2E31" : "#F0F0F2"
    readonly property color surfaceElevated: dark ? "#2C2C2E" : "#FFFFFF"
    readonly property color surfaceSubtle: dark
        ? Qt.rgba(1.0, 1.0, 1.0, 0.04)
        : Qt.rgba(0.0, 0.0, 0.0, 0.03)
    readonly property color surfaceControl: dark ? "#323235" : "#E8E8ED"
    readonly property color surfaceTrack: dark ? "#3A3A3D" : "#D6D6DC"

    readonly property color hairline: dark
        ? Qt.rgba(1.0, 1.0, 1.0, 0.08)
        : Qt.rgba(0.0, 0.0, 0.0, 0.08)
    readonly property color hairlineStrong: dark
        ? Qt.rgba(1.0, 1.0, 1.0, 0.14)
        : Qt.rgba(0.0, 0.0, 0.0, 0.14)
    readonly property color hairlineEffective: reduceTransparency
        ? (dark ? Qt.rgba(1.0, 1.0, 1.0, 0.16) : Qt.rgba(0.0, 0.0, 0.0, 0.18))
        : hairline

    // ==================================================================
    // Typografie-Farben (WCAG-AA in Hell und Dunkel)
    // ==================================================================
    readonly property color textPrimary: dark ? "#F5F5F7" : "#1D1D1F"
    readonly property color textSecondary: dark ? "#A1A1A6" : "#5F5F66"
    readonly property color textTertiary: dark ? "#7C7C82" : "#808086"
    readonly property color text: textPrimary
    readonly property color subtext: textSecondary

    // ==================================================================
    // Apple-Systemfarben
    // ==================================================================
    readonly property color accent: dark ? "#0A84FF" : "#007AFF"
    readonly property color accentHover: dark ? "#3399FF" : "#0066D6"
    readonly property color accentSoft: dark ? rgba(10, 132, 255, 0.18) : rgba(0, 122, 255, 0.11)
    readonly property color accentText: "#FFFFFF"
    readonly property color ok: dark ? "#30D158" : "#1F883D"
    readonly property color warn: dark ? "#FF9F0A" : "#9A5B00"
    readonly property color danger: dark ? "#FF453A" : "#D1242F"
    readonly property color teal: dark ? "#64D2FF" : "#0071A4"
    readonly property color indigo: dark ? "#5E5CE6" : "#5856D6"

    // Ambient-Farben (dezent, für Kompatibilität)
    readonly property color ambientBlue: rgba(10, 132, 255, 0.06)
    readonly property color ambientIndigo: rgba(94, 92, 230, 0.04)
    readonly property color ambientCyan: rgba(100, 210, 255, 0.04)

    // ==================================================================
    // Ruhige Frosted-/Sheet-Flächen (echte 0..1 Farben)
    // ==================================================================
    readonly property color glassFillTop: reduceTransparency
        ? (dark ? "#252527" : "#FFFFFF")
        : (dark ? "#252527" : "#FFFFFF")
    readonly property color glassFillBottom: reduceTransparency
        ? (dark ? "#222224" : "#FAFAFC")
        : (dark ? "#222224" : "#FAFAFC")
    readonly property color glassSheetTop: reduceTransparency
        ? (dark ? "#242426" : "#FFFFFF")
        : (dark ? rgba(36, 36, 38, 0.98) : rgba(255, 255, 255, 0.98))
    readonly property color glassSheetBottom: reduceTransparency
        ? (dark ? "#202022" : "#F8F8FA")
        : (dark ? rgba(32, 32, 34, 0.98) : rgba(250, 250, 252, 0.98))
    readonly property color glassRim: reduceTransparency
        ? (dark ? Qt.rgba(1.0, 1.0, 1.0, 0.06) : Qt.rgba(0.0, 0.0, 0.0, 0.04))
        : (dark ? Qt.rgba(1.0, 1.0, 1.0, 0.08) : Qt.rgba(1.0, 1.0, 1.0, 0.85))
    readonly property color glassSpecular: glassRim
    readonly property color glassBorder: reduceTransparency
        ? (dark ? Qt.rgba(1.0, 1.0, 1.0, 0.14) : Qt.rgba(0.0, 0.0, 0.0, 0.14))
        : (dark ? Qt.rgba(1.0, 1.0, 1.0, 0.09) : Qt.rgba(0.0, 0.0, 0.0, 0.09))
    readonly property color glassEdge: glassBorder
    readonly property color glassGlow: rgba(10, 132, 255, 0.14)
    readonly property color glassTinted: dark ? "#252527" : "#FFFFFF"
    readonly property color glassSurface: sidebarBg
    readonly property color glassSidebar: sidebarBg
    readonly property color glass: surfaceGrouped

    // Aktive Sidebar- & Segmented-Auswahl (dezent macOS)
    readonly property color navLens: reduceTransparency
        ? (dark ? "#2F2F33" : "#DCDCDE")
        : (dark ? rgba(10, 132, 255, 0.20) : rgba(0, 122, 255, 0.13))
    readonly property color navLensBorder: reduceTransparency
        ? "transparent"
        : (dark ? rgba(10, 132, 255, 0.30) : rgba(0, 122, 255, 0.22))
    readonly property color segLens: reduceTransparency
        ? (dark ? "#444448" : "#FFFFFF")
        : (dark ? "#48484C" : "#FFFFFF")
    readonly property color segLensBorder: reduceTransparency
        ? "transparent"
        : (dark ? Qt.rgba(1.0, 1.0, 1.0, 0.12) : Qt.rgba(0.0, 0.0, 0.0, 0.09))

    // ==================================================================
    // Radien & Layout (präzise macOS-Proportionen)
    // ==================================================================
    readonly property int radiusSidebar: 0
    readonly property int radiusNavItem: 8
    readonly property int radiusGroup: 12
    readonly property int radiusSheet: 14
    readonly property int radiusPill: 999
    readonly property int radius: 12
    readonly property int radiusSmall: 8
    readonly property int radiusLarge: 14
    readonly property int spacing: 12
    readonly property int sidebarWidth: 232
    readonly property int shellMargin: 0

    // ==================================================================
    // Motion (ruhig, präzise, Apple-like).
    // Reduced Motion: 100 ms, keine Overshoots, Springs kritisch gedämpft.
    // ==================================================================
    readonly property int animMs: reduceMotion ? 100 : 220
    readonly property int animFastMs: reduceMotion ? 80 : 140
    readonly property int animSlowMs: reduceMotion ? 100 : 320
    readonly property int easingSpring: reduceMotion ? Easing.OutCubic : Easing.OutCubic
    readonly property int easingSmooth: Easing.OutCubic
    readonly property int easingBouncy: reduceMotion ? Easing.OutCubic : Easing.OutBack
    readonly property int easingFade: Easing.OutCubic

    // Taktile, dezente Springs (kein Gummi-Effekt)
    readonly property real springPress: 7.5
    readonly property real springPressDamping: reduceMotion ? 1.0 : 0.62
    readonly property real springEpsilon: 0.004
    readonly property real springLens: 6.2
    readonly property real springLensDamping: reduceMotion ? 1.0 : 0.68
    readonly property real springEnter: 5.5
    readonly property real springEnterDamping: reduceMotion ? 1.0 : 0.76
    readonly property real springPop: 6.8
    readonly property real springPopDamping: reduceMotion ? 1.0 : 0.56

    // ==================================================================
    // Typografie
    // ==================================================================
    readonly property string fontFamily: "'Adwaita Sans', 'Inter', 'Noto Sans', sans-serif"
    readonly property string monoFamily: "'JetBrains Mono', monospace"
    readonly property real monoSize: 11.5 * fontScale
}
