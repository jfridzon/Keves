import SwiftUI

/// Maps any legacy `keves.*` symbol identifiers to native SF Symbols so every icon
/// shares Apple's exact stroke weight, optical sizing and design language.
enum CustomSymbol: String, CaseIterable, Identifiable, Sendable {
    case sunriseRays = "keves.sunrise.rays"
    case prayerBook = "keves.prayerbook"
    case openBookLight = "keves.openbook.light"
    case dailyPage = "keves.dailypage"
    case readingGlasses = "keves.reading.glasses"
    case phoneAway = "keves.phone.away"
    case eyeShield = "keves.eye.shield"
    case speechShield = "keves.speech.shield"
    case handsGrace = "keves.hands.grace"
    case breadMeal = "keves.bread.meal"
    case cupGrace = "keves.cup.grace"
    case studyLamp = "keves.study.lamp"
    case retainer = "keves.retainer"
    case sleepPillow = "keves.sleep.moon"
    case waterBottle = "keves.water.bottle"
    case kettlebell = "keves.kettlebell"
    case lotus = "keves.lotus"
    case journalPen = "keves.journal.pen"
    case codeTerminal = "keves.code.terminal"
    case focusTarget = "keves.focus.target"
    case coinCharity = "keves.coin.charity"

    var id: String { rawValue }

    var sfFallback: String {
        switch self {
        case .sunriseRays: "sunrise"
        case .prayerBook: "book.closed"
        case .openBookLight: "character.book.closed.he"
        case .dailyPage: "text.book.closed"
        case .readingGlasses: "books.vertical"
        case .phoneAway: "iphone.slash"
        case .eyeShield: "eye.slash"
        case .speechShield: "mouth"
        case .handsGrace: "hands.and.sparkles"
        case .breadMeal: "fork.knife"
        case .cupGrace: "cup.and.saucer"
        case .studyLamp: "lamp.desk"
        case .retainer: "sparkles"
        case .sleepPillow: "moon.zzz"
        case .waterBottle: "drop"
        case .kettlebell: "dumbbell"
        case .lotus: "figure.mind.and.body"
        case .journalPen: "pencil.line"
        case .codeTerminal: "chevron.left.forwardslash.chevron.right"
        case .focusTarget: "target"
        case .coinCharity: "dollarsign.circle"
        }
    }

    static func sfSymbolName(for symbol: String) -> String {
        CustomSymbol(rawValue: symbol)?.sfFallback ?? symbol
    }
}

/// Renders a native SF Symbol at a given point size and weight.
struct SymbolGlyph: View {
    let symbol: String
    var size: CGFloat = 15
    var weight: Font.Weight = .medium

    var body: some View {
        Image(systemName: CustomSymbol.sfSymbolName(for: symbol))
            .font(.system(size: size, weight: weight))
    }
}
