import SwiftUI

extension Color {
    /// True black, so the OLED screen is off around the numbers.
    static let ground = Color.black
    static let card = Color.white.opacity(0.06)
    static let ink = Color.white
    static let muted = Color.white.opacity(0.55)
    /// Bars and links, in the chosen palette.
    static var sales: Color { Palette.current.accent }
}

/// The colour sets to choose from in the settings. Kept in the App Group, so the widgets follow.
/// Views that show `Color.sales` read `Palette.key` with `@AppStorage`, so they redraw when it changes.
enum Palette: String, CaseIterable, Identifiable {
    case gray, colorful, blue, red, green

    static let key = "palette"
    static var store: UserDefaults? { UserDefaults(suiteName: AppGroup.id) }
    static var current: Palette { store?.string(forKey: key).flatMap(Palette.init) ?? .gray }

    var id: Self { self }

    var title: String {
        switch self {
        case .gray: String(localized: "Grayscale")
        case .colorful: String(localized: "Colorful")
        case .blue: String(localized: "Pastel blue")
        case .red: String(localized: "Pastel red")
        case .green: String(localized: "Pastel green")
        }
    }

    /// For charts with a single series.
    var accent: Color {
        switch self {
        case .gray: Color(white: 0.86)
        case .colorful: Color(red: 0.38, green: 0.66, blue: 1.00)
        case .blue: Color(hue: 0.58, saturation: 0.38, brightness: 0.95)
        case .red: Color(hue: 0.99, saturation: 0.38, brightness: 0.95)
        case .green: Color(hue: 0.36, saturation: 0.38, brightness: 0.92)
        }
    }

    /// For split charts: one colour per group.
    func series(_ count: Int) -> [Color] {
        let count = max(count, 1)
        switch self {
        case .gray:
            // Silver to grey, so the largest group stands out.
            return (0..<count).map { Color(white: 0.92 - 0.6 * Double($0) / Double(max(count - 1, 1))) }
        case .colorful:
            let colors = [
                Color(red: 0.98, green: 0.42, blue: 0.40), Color(red: 1.00, green: 0.70, blue: 0.28),
                Color(red: 0.98, green: 0.86, blue: 0.35), Color(red: 0.55, green: 0.85, blue: 0.42),
                Color(red: 0.30, green: 0.80, blue: 0.75), Color(red: 0.38, green: 0.66, blue: 1.00),
                Color(red: 0.58, green: 0.50, blue: 0.98), Color(red: 0.85, green: 0.48, blue: 0.92),
                Color(red: 1.00, green: 0.55, blue: 0.75), Color(red: 0.70, green: 0.62, blue: 0.50),
            ]
            return (0..<count).map { colors[$0 % colors.count] }
        case .blue, .red, .green:
            let hue = self == .blue ? 0.58 : self == .red ? 0.99 : 0.36
            // Neighbours alternate between lighter and deeper tones, so they stay apart.
            let tones = [(0.28, 0.98), (0.52, 0.86), (0.38, 0.93), (0.60, 0.78), (0.33, 0.88), (0.46, 0.96)]
            return (0..<count).map { Color(hue: hue, saturation: tones[$0 % tones.count].0, brightness: tones[$0 % tones.count].1) }
        }
    }
}

extension View {
    /// A panel on Liquid Glass, like the tiles of our other tools.
    func card() -> some View {
        padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }

    /// The page's background: a dark graphite gradient, so the glass has something to refract.
    func backdrop() -> some View {
        background {
            LinearGradient(colors: [Color(white: 0.15), Color(white: 0.04)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
    }
}

/// App Store Connect's version states in plain words, with a colour.
/// `rank` orders by urgency: rejected first, being prepared last.
struct VersionState {
    let title: LocalizedStringKey
    let color: Color
    let rank: Int

    init(_ state: String) {
        switch state {
        case "REJECTED", "METADATA_REJECTED", "INVALID_BINARY": (title, color, rank) = ("Rejected", .red, 0)
        case "IN_REVIEW": (title, color, rank) = ("In review", .orange, 1)
        case "WAITING_FOR_REVIEW": (title, color, rank) = ("Waiting for review", .orange, 2)
        case "PROCESSING_FOR_DISTRIBUTION": (title, color, rank) = ("Processing", .orange, 3)
        case "PENDING_DEVELOPER_RELEASE", "PENDING_APPLE_RELEASE": (title, color, rank) = ("Approved, not released", .green, 4)
        case "READY_FOR_DISTRIBUTION": (title, color, rank) = ("In the store", .green, 5)
        case "PREPARE_FOR_SUBMISSION": (title, color, rank) = ("Being prepared", .gray, 6)
        case "DEVELOPER_REJECTED": (title, color, rank) = ("Withdrawn", .gray, 7)
        case "REPLACED_WITH_NEW_VERSION", "DEVELOPER_REMOVED_FROM_SALE", "REMOVED_FROM_SALE": (title, color, rank) = ("Not in the store", .gray, 8)
        default: (title, color, rank) = (LocalizedStringKey(state.replacingOccurrences(of: "_", with: " ").capitalized), .gray, 9)
        }
    }
}

struct StatePill: View {
    let version: StoreApp.Version

    var body: some View {
        let state = VersionState(version.state)
        HStack(spacing: 5) {
            Circle().fill(state.color).frame(width: 7, height: 7)
            Text(version.string).monospacedDigit()
            Text(state.title)
        }
        .lineLimit(1)
        .font(.caption.weight(.medium))
        .foregroundStyle(Color.ink)
        .padding(.horizontal, 9).padding(.vertical, 4)
        .background(state.color.opacity(0.18), in: .capsule)
        .fixedSize()
    }
}

struct AppIcon: View {
    let app: StoreApp
    let url: URL?
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let url {
                AsyncImage(url: url) { image in image.resizable() } placeholder: { Color.card }
            } else {
                Text(app.name.prefix(1).uppercased()).font(.system(size: size * 0.45, weight: .semibold))
                    .foregroundStyle(Color.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.card)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.225, style: .continuous))
    }
}
