import Foundation
import os

public enum LunarLogger {
    private static let subsystem = "com.lunar.browser"

    public static let browser = Logger(subsystem: subsystem, category: "browser")
    public static let metal = Logger(subsystem: subsystem, category: "metal")
    public static let video = Logger(subsystem: subsystem, category: "video")
    public static let theme = Logger(subsystem: subsystem, category: "theme")
    public static let ai = Logger(subsystem: subsystem, category: "ai")
    public static let privacy = Logger(subsystem: subsystem, category: "privacy")
    public static let network = Logger(subsystem: subsystem, category: "network")
    public static let general = Logger(subsystem: subsystem, category: "general")
}
