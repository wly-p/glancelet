// What each look is called. These are also the keys of the translations.

extension ClockLook {
    public var title: String {
        switch self {
        case .numbers: "Numbers"
        case .flip: "Flip cards"
        case .eyes: "Eyes"
        case .sky: "Sun and moon"
        }
    }
}

extension SystemLook {
    public var title: String {
        switch self {
        case .numbers: "Numbers"
        case .rings: "Rings"
        case .blocks: "Blocks"
        case .graph: "Graph"
        case .face: "Face"
        case .water: "Water"
        case .tanks: "Three tanks"
        }
    }
}

extension ClaudeLook {
    public func title(for part: ClaudePart) -> String {
        switch self {
        case .eyes: "Eyes"
        case .bigEyes: "Big eyes"
        case .words: "Large words"
        case .cat: "Cat"
        case .score: "Scoreboard"
        case .icons: part == .status ? "Icon and time" : "Rings"
        }
    }
}
