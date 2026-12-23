import SwiftUI

/// Monochrome hierarchical SF Symbol button used inside Liquid Glass chrome capsules and panels.
/// Zero borders, zero shadows, zero colored fills, zero nested `.glassEffect()`.
public struct ChromeIconButton: View {
    let systemName: String
    var isDisabled: Bool = false
    var isActive: Bool = false
    let helpText: String
    let action: () -> Void

    public init(
        systemName: String,
        isDisabled: Bool = false,
        isActive: Bool = false,
        helpText: String,
        action: @escaping () -> Void
    ) {
        self.systemName = systemName
        self.isDisabled = isDisabled
        self.isActive = isActive
        self.helpText = helpText
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12.5, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(isActive ? Color.primary : Color.primary.opacity(0.82))
                .frame(width: 28, height: 28)
                .background(
                    Group {
                        if isActive {
                            Capsule()
                                .fill(Color.primary.opacity(0.10))
                        }
                    }
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.30 : 1.0)
        .help(helpText)
    }
}
