import Foundation

/// How the talent screen looks: the same settings, names and numbers as the
/// website's prompter Settings sheet, so a look set from the web (or KeyWi
/// Bird) lands the same here.
public struct Look: Codable, Equatable {
    /// The nine website themes, in the website's order.
    public static let themes = ["warm", "cool", "white", "green", "koala", "panda", "flamingo", "outrangutan", "prepbear"]
    public static let sizeMin = 24.0
    public static let sizeMax = 120.0

    public enum Align: String, Codable, CaseIterable { case left, center, right }
    public enum Width: String, Codable, CaseIterable { case narrow, normal, wide }
    public enum ReadLine: String, Codable, CaseIterable { case center, high }

    public var theme = "cool"
    /// Text size in points on the 1920 wide canvas (the website's px).
    public var size = 52.0
    public var align = Align.center
    public var width = Width.normal
    public var readLine = ReadLine.center
    public var mirror = false
    /// The NEXT and HOLDING chips at the bottom.
    public var rowInfo = true

    public init() {}

    /// How wide the words are on the 1920 canvas: 680, 900 or 1240, never
    /// more than 92 percent of the screen (the website's widths).
    public var columnWidth: Double {
        let w: Double
        switch width {
        case .narrow: w = 680
        case .normal: w = 900
        case .wide: w = 1240
        }
        return min(w, 1920 * 0.92)
    }

    /// Where the read line sits, as a share of the screen's height.
    public var readLineShare: Double { readLine == .high ? 0.36 : 0.5 }

    /// The website's line height.
    public static let lineHeight = 1.55
    /// One line of words, in canvas points.
    public var linePitch: Double { size * Look.lineHeight }
}
