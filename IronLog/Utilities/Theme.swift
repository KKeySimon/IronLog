import SwiftUI

/// Setgraph-inspired editorial palette: Warm Archival Paper in Light Mode, Matte Carbon Ink in Dark Mode.
/// Zero gradients, zero rainbow dots, hairline 1pt dividers, and monospaced numeric alignment.
enum Theme {
    static let canvas = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.067, green: 0.067, blue: 0.063, alpha: 1.0) // #111110
            : UIColor(red: 0.980, green: 0.976, blue: 0.965, alpha: 1.0) // #FAF9F6
    })

    static let surface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.106, green: 0.106, blue: 0.100, alpha: 1.0) // #1B1B19
            : UIColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 1.0) // #FFFFFF
    })

    static let subtleFill = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.153, green: 0.153, blue: 0.145, alpha: 1.0) // #272725
            : UIColor(red: 0.929, green: 0.925, blue: 0.910, alpha: 1.0) // #EDECE8
    })

    static let border = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.180, green: 0.180, blue: 0.172, alpha: 1.0) // #2E2E2C
            : UIColor(red: 0.894, green: 0.890, blue: 0.875, alpha: 1.0) // #E4E3DF
    })

    static let ink = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.949, green: 0.941, blue: 0.925, alpha: 1.0) // #F2F0EC
            : UIColor(red: 0.086, green: 0.086, blue: 0.082, alpha: 1.0) // #161615
    })

    static let inkInverted = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.067, green: 0.067, blue: 0.063, alpha: 1.0)
            : UIColor(red: 0.980, green: 0.976, blue: 0.965, alpha: 1.0)
    })

    static let muted = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.545, green: 0.541, blue: 0.518, alpha: 1.0) // #8B8A84
            : UIColor(red: 0.443, green: 0.439, blue: 0.416, alpha: 1.0) // #71706A
    })

    static let loggedToday = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.204, green: 0.827, blue: 0.451, alpha: 1.0)
            : UIColor(red: 0.086, green: 0.639, blue: 0.290, alpha: 1.0)
    })
}

enum AppearancePreference: String, CaseIterable, Identifiable {
    case system = "System"
    case light = "Paper"
    case dark = "Ink"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
