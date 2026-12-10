//
//  SharedViews.swift
//  skillManger
//
//  Created by Codex on 2026/7/14.
//

import SwiftUI

enum SkillManagerTheme {
    static let primary = Color(red: 20 / 255, green: 33 / 255, blue: 61 / 255) // #14213D
    static let secondary = Color(red: 244 / 255, green: 237 / 255, blue: 224 / 255) // #F4EDE0
    static let accent = Color(red: 255 / 255, green: 107 / 255, blue: 91 / 255) // #FF6B5B
    static let accentSoft = accent.opacity(0.12)
    static let canvas = secondary
    static let surface = Color(red: 249 / 255, green: 245 / 255, blue: 238 / 255)
    static let elevatedSurface = Color(red: 253 / 255, green: 251 / 255, blue: 247 / 255)
    static let subtleBorder = primary.opacity(0.10)
    static let quietFill = primary.opacity(0.055)
    static let selectionFill = accent.opacity(0.16)

    static let panelRadius: CGFloat = 8
    static let controlRadius: CGFloat = 7

    static var responsiveSpring: Animation {
        .spring(response: 0.32, dampingFraction: 0.86)
    }
}

private struct PanelSurfaceModifier: ViewModifier {
    let emphasized: Bool

    func body(content: Content) -> some View {
        content
            .background(
                emphasized ? SkillManagerTheme.elevatedSurface : SkillManagerTheme.surface,
                in: RoundedRectangle(cornerRadius: SkillManagerTheme.panelRadius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: SkillManagerTheme.panelRadius, style: .continuous)
                    .stroke(SkillManagerTheme.subtleBorder, lineWidth: 1)
            }
    }
}

extension View {
    func panelSurface(emphasized: Bool = false) -> some View {
        modifier(PanelSurfaceModifier(emphasized: emphasized))
    }
}

struct PanelSectionTitle: View {
    let title: String
    let systemImage: String
    var detail: String?

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(SkillManagerTheme.accent)
                .frame(width: 20, height: 20)

            Text(title)
                .font(.headline)

            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct SourceBadge: View {
    @Environment(\.locale) private var locale
    let sourceType: SkillSourceType

    var body: some View {
        Text(L10n.string(sourceType.localizationKey, locale: locale))
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(sourceColor)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(sourceColor.opacity(0.11), in: Capsule())
            .accessibilityLabel(L10n.format("Source: %@", locale: locale, L10n.string(sourceType.localizationKey, locale: locale)))
    }

    private var sourceColor: Color {
        switch sourceType {
        case .local: SkillManagerTheme.accent
        case .system: Color.orange
        case .plugin: Color.indigo
        case .project: Color.blue
        }
    }
}

struct HealthBadge: View {
    @Environment(\.locale) private var locale
    let status: SkillHealthStatus

    var body: some View {
        Label(L10n.string(status.localizationKey, locale: locale), systemImage: status == .healthy ? "checkmark.circle" : "exclamationmark.triangle")
            .font(.caption2.weight(.medium))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(status == .healthy ? Color.secondary : Color.orange)
            .accessibilityLabel(L10n.format("Health: %@", locale: locale, L10n.string(status.localizationKey, locale: locale)))
    }
}

struct OriginBadge: View {
    @Environment(\.locale) private var locale
    let origin: SkillOrigin
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: origin.systemImage)
            Text(compact ? origin.compactTitle(locale: locale) : origin.title(locale: locale))
        }
            .font(.caption2.weight(.medium))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(originColor)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(originColor.opacity(0.09), in: Capsule())
            .help(origin.title(locale: locale))
            .accessibilityLabel(origin.title(locale: locale))
    }

    private var originColor: Color {
        switch origin {
        case .system: .orange
        case .thirdPartyInstalled: .indigo
        case .selfCreated: SkillManagerTheme.accent
        }
    }
}

struct SkillGroupBadge: View {
    let group: String

    var body: some View {
        Label(group, systemImage: "square.stack.3d.up")
            .font(.caption2.weight(.medium))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(SkillManagerTheme.quietFill, in: Capsule())
            .help(group)
            .accessibilityLabel(group)
    }
}

struct CategoryBadge: View {
    @Environment(\.locale) private var locale
    let category: SkillCategory
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: category.systemImage)
            Text(compact ? category.compactTitle(locale: locale) : category.title(locale: locale))
        }
            .font(.caption2.weight(.medium))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(SkillManagerTheme.quietFill, in: Capsule())
            .help(category.title(locale: locale))
            .accessibilityLabel(category.title(locale: locale))
    }
}

struct EmptyStateView: View {
    let title: String
    let message: String
    let systemImage: String

    var body: some View {
        ContentUnavailableView(title, systemImage: systemImage, description: Text(message))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(.secondary)
    }
}

struct SkillRowView: View {
    let skill: Skill
    let isFavorite: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(skill.name)
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .lineLimit(1)
                if isFavorite {
                    Image(systemName: "star.fill")
                        .foregroundStyle(.yellow)
                        .accessibilityLabel(String(localized: "Favorite"))
                }
                Spacer(minLength: 8)
            }

            Text(skill.description)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            HStack(spacing: 6) {
                HealthBadge(status: skill.healthStatus)
                OriginBadge(origin: skill.origin, compact: true)
                if let group = skill.group {
                    SkillGroupBadge(group: group)
                }
                CategoryBadge(category: skill.category, compact: true)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
