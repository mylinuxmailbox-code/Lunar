import Shared
import SwiftUI

/// First-class animation engine for Lunar.
/// Uses deliberate, non-bouncy easing curves, gates nonessential motion in Eco mode,
/// and strictly honors macOS Reduce Motion.
public enum LunarAnimationEngine {
    public enum Duration {
        public static let micro: Double = 0.12
        public static let standard: Double = 0.18
        public static let panel: Double = 0.22
        public static let onboardingStep: Double = 0.26
    }

    /// Crisp deceleration curve (zero overshoot/bounce).
    public static let crispOut = Animation.timingCurve(0.22, 1.0, 0.36, 1.0, duration: Duration.standard)
    public static let microEase = Animation.timingCurve(0.25, 0.1, 0.25, 1.0, duration: Duration.micro)
    public static let panelEase = Animation.timingCurve(0.20, 0.95, 0.32, 1.0, duration: Duration.panel)
    public static let stepEase = Animation.timingCurve(0.22, 1.0, 0.36, 1.0, duration: Duration.onboardingStep)

    public static func allowsAnimation(reduceMotion: Bool, operatingMode: OperatingMode) -> Bool {
        !reduceMotion && operatingMode != .eco
    }

    public static func transition(reduceMotion: Bool, operatingMode: OperatingMode) -> Animation? {
        allowsAnimation(reduceMotion: reduceMotion, operatingMode: operatingMode) ? crispOut : nil
    }

    public static func micro(reduceMotion: Bool, operatingMode: OperatingMode) -> Animation? {
        allowsAnimation(reduceMotion: reduceMotion, operatingMode: operatingMode) ? microEase : nil
    }

    public static func panel(reduceMotion: Bool, operatingMode: OperatingMode) -> Animation? {
        allowsAnimation(reduceMotion: reduceMotion, operatingMode: operatingMode) ? panelEase : nil
    }

    public static func onboarding(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : stepEase
    }
}
