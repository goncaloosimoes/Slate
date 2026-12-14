import SwiftUI
import SlateCore

public struct TagChip: View {
    public var name: String
    public var color: Color

    @Environment(\.slateTheme) private var theme

    public init(name: String, color: Color) {
        self.name = name
        self.color = color
    }

    public var body: some View {
        Text(name)
            .font(SlateFont.captionMedium)
            .lineLimit(1)
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .frame(height: 18)
            .background(
                Capsule(style: .continuous)
                    .fill(color.opacity(theme.isDark ? 0.14 : 0.1))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(color.opacity(theme.isDark ? 0.22 : 0.16), lineWidth: 1)
            )
    }
}

public struct PriorityIndicator: View {
    public var priority: TaskPriority
    public var showsLabel: Bool

    @Environment(\.slateTheme) private var theme

    public init(priority: TaskPriority, showsLabel: Bool = false) {
        self.priority = priority
        self.showsLabel = showsLabel
    }

    public var body: some View {
        HStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: 1.5) {
                ForEach(0..<3, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 0.75, style: .continuous)
                        .fill(index < level ? color : theme.palette.textDisabled.opacity(0.45))
                        .frame(width: 2.5, height: 4 + CGFloat(index) * 3)
                }
            }
            .frame(height: 10, alignment: .bottom)

            if showsLabel {
                Text(priority.displayName)
                    .font(SlateFont.caption)
                    .foregroundStyle(theme.palette.textSecondary)
            }
        }
        .accessibilityLabel("\(priority.displayName) priority")
    }

    private var level: Int {
        switch priority {
        case .none: 0
        case .low: 1
        case .medium: 2
        case .high: 3
        }
    }

    private var color: Color {
        switch priority {
        case .none: theme.palette.textTertiary
        case .low: theme.palette.info
        case .medium: theme.palette.warning
        case .high: theme.palette.danger
        }
    }
}

public struct StatusIndicator: View {
    public var status: TaskStatus
    public var showsLabel: Bool

    @Environment(\.slateTheme) private var theme

    public init(status: TaskStatus, showsLabel: Bool = false) {
        self.status = status
        self.showsLabel = showsLabel
    }

    public var body: some View {
        HStack(spacing: SlateSpacing.sm) {
            ZStack {
                Circle()
                    .strokeBorder(borderColor, lineWidth: 1.5)
                    .frame(width: 11, height: 11)
                if status == .done {
                    Circle().fill(theme.palette.success).frame(width: 11, height: 11)
                    Image(systemName: "checkmark")
                        .font(.system(size: 6, weight: .bold))
                        .foregroundStyle(theme.isDark ? theme.palette.background : .white)
                } else if status == .inProgress {
                    Circle().fill(theme.palette.warning).frame(width: 7, height: 7)
                }
            }
            if showsLabel {
                Text(status.displayName)
                    .font(SlateFont.caption)
                    .foregroundStyle(theme.palette.textSecondary)
            }
        }
        .accessibilityLabel(status.displayName)
    }

    private var borderColor: Color {
        switch status {
        case .todo: theme.palette.textDisabled
        case .inProgress: theme.palette.warning
        case .done: theme.palette.success
        }
    }
}

public struct ProjectProgressBar: View {
    public var progress: ProjectProgress

    @Environment(\.slateTheme) private var theme

    public init(progress: ProjectProgress) {
        self.progress = progress
    }

    public var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.palette.raised)
                Capsule()
                    .fill(theme.accent)
                    .frame(width: max(0, proxy.size.width * progress.fraction))
            }
        }
        .frame(height: 4)
        .accessibilityLabel("\(progress.completed) of \(progress.total) tasks complete")
    }
}
