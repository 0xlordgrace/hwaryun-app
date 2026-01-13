import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Design System for Hwaryun Financial Dashboard

/// Financial-specific semantic colors
enum FinancialColor {
    /// Positive change / gains
    static let gain = Color.green
    /// Negative change / losses
    static let loss = Color.red
    /// Neutral / unchanged
    static let neutral = Color.secondary

    /// Accent color for CTAs and highlights
    static let accent = Color.accentColor

    /// Card backgrounds with subtle tint
    #if os(iOS)
    static let cardBackground = Color(UIColor.systemBackground)
    static let cardBackgroundSecondary = Color(UIColor.secondarySystemBackground)
    static let cardBackgroundTertiary = Color(UIColor.tertiarySystemBackground)
    #else
    static let cardBackground = Color(nsColor: .windowBackgroundColor)
    static let cardBackgroundSecondary = Color(nsColor: .controlBackgroundColor)
    static let cardBackgroundTertiary = Color(nsColor: .textBackgroundColor)
    #endif
}

/// Typography scale following Apple HIG
enum Typography {
    /// Large display numbers (account balance) - 48pt
    static let displayLarge = Font.system(size: 48, weight: .bold, design: .rounded)
    /// Medium display numbers - 34pt
    static let displayMedium = Font.system(size: 34, weight: .semibold, design: .rounded)
    /// Small display numbers - 28pt
    static let displaySmall = Font.system(size: 28, weight: .semibold, design: .rounded)

    /// Section headers - 22pt
    static let sectionHeader = Font.system(size: 22, weight: .semibold)
    /// Card titles - 17pt
    static let cardTitle = Font.system(size: 17, weight: .semibold)
    /// Body text - 17pt
    static let body = Font.system(size: 17, weight: .regular)
    /// Secondary text - 15pt
    static let secondary = Font.system(size: 15, weight: .regular)
    /// Caption text - 13pt
    static let caption = Font.system(size: 13, weight: .regular)
    /// Small caption - 11pt
    static let captionSmall = Font.system(size: 11, weight: .regular)

    /// Monospaced digits for changing numbers
    static let priceDisplay = Font.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit()
    static let priceLarge = Font.system(size: 24, weight: .bold, design: .rounded).monospacedDigit()
    static let priceSmall = Font.system(size: 15, weight: .medium, design: .rounded).monospacedDigit()
}

/// Shadow depth levels for visual hierarchy
enum ShadowDepth {
    /// Subtle shadow for cards at rest
    static let level1 = ShadowStyle(color: .black.opacity(0.06), radius: 3, y: 1)
    /// Medium shadow for elevated cards
    static let level2 = ShadowStyle(color: .black.opacity(0.1), radius: 8, y: 4)
    /// Strong shadow for modals and popovers
    static let level3 = ShadowStyle(color: .black.opacity(0.15), radius: 16, y: 8)

    struct ShadowStyle {
        let color: Color
        let radius: CGFloat
        let y: CGFloat
    }
}

/// Corner radius standards
enum CornerRadius {
    /// Small elements (badges, tags) - 6pt
    static let small: CGFloat = 6
    /// Medium elements (buttons, small cards) - 10pt
    static let medium: CGFloat = 10
    /// Large elements (cards) - 16pt
    static let large: CGFloat = 16
    /// Extra large (sheets, modals) - 24pt
    static let extraLarge: CGFloat = 24
}

/// Spacing scale
enum Spacing {
    static let xxxs: CGFloat = 2
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let xxxl: CGFloat = 48
}

/// Animation presets
enum AnimationPreset {
    /// Quick feedback (button taps) - 0.15s
    static let quick = Animation.easeOut(duration: 0.15)
    /// Standard transitions - 0.3s
    static let standard = Animation.easeInOut(duration: 0.3)
    /// Smooth transitions - 0.4s
    static let smooth = Animation.easeInOut(duration: 0.4)
    /// Slow reveals - 0.6s
    static let slow = Animation.easeOut(duration: 0.6)

    /// Spring animation for delightful feedback
    static let spring = Animation.spring(response: 0.3, dampingFraction: 0.7)
    /// Bouncy spring for playful interactions
    static let bouncy = Animation.spring(response: 0.4, dampingFraction: 0.6)
    /// Gentle spring for subtle movements
    static let gentle = Animation.spring(response: 0.5, dampingFraction: 0.8)
}

// MARK: - View Modifiers

/// Card style modifier with Liquid Glass aesthetic
struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = CornerRadius.large
    var shadowLevel: ShadowDepth.ShadowStyle = ShadowDepth.level1

    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
            .shadow(color: shadowLevel.color, radius: shadowLevel.radius, y: shadowLevel.y)
    }
}

/// Solid card style for high contrast needs
struct SolidCardModifier: ViewModifier {
    var cornerRadius: CGFloat = CornerRadius.large
    var shadowLevel: ShadowDepth.ShadowStyle = ShadowDepth.level1

    func body(content: Content) -> some View {
        content
            .background(FinancialColor.cardBackgroundSecondary, in: RoundedRectangle(cornerRadius: cornerRadius))
            .shadow(color: shadowLevel.color, radius: shadowLevel.radius, y: shadowLevel.y)
    }
}

/// Price change indicator style
struct PriceChangeModifier: ViewModifier {
    let isPositive: Bool

    func body(content: Content) -> some View {
        content
            .foregroundStyle(isPositive ? FinancialColor.gain : FinancialColor.loss)
    }
}

// MARK: - View Extensions

extension View {
    /// Apply glass card styling
    func glassCard(cornerRadius: CGFloat = CornerRadius.large, shadow: ShadowDepth.ShadowStyle = ShadowDepth.level1) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, shadowLevel: shadow))
    }

    /// Apply solid card styling
    func solidCard(cornerRadius: CGFloat = CornerRadius.large, shadow: ShadowDepth.ShadowStyle = ShadowDepth.level1) -> some View {
        modifier(SolidCardModifier(cornerRadius: cornerRadius, shadowLevel: shadow))
    }

    /// Apply price change color
    func priceChangeStyle(isPositive: Bool) -> some View {
        modifier(PriceChangeModifier(isPositive: isPositive))
    }

    /// Standard card padding
    func cardPadding() -> some View {
        padding(Spacing.md)
    }
}

// MARK: - Haptic Feedback

enum HapticFeedback {
    /// Trigger selection feedback (light tap)
    static func selection() {
        #if os(iOS)
        let generator = UISelectionFeedbackGenerator()
        generator.selectionChanged()
        #endif
    }

    /// Trigger light impact feedback
    static func lightImpact() {
        #if os(iOS)
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        #endif
    }

    /// Trigger medium impact feedback
    static func mediumImpact() {
        #if os(iOS)
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        #endif
    }

    /// Trigger heavy impact feedback
    static func heavyImpact() {
        #if os(iOS)
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        generator.impactOccurred()
        #endif
    }

    /// Trigger success notification feedback
    static func success() {
        #if os(iOS)
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        #endif
    }

    /// Trigger warning notification feedback
    static func warning() {
        #if os(iOS)
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.warning)
        #endif
    }

    /// Trigger error notification feedback
    static func error() {
        #if os(iOS)
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.error)
        #endif
    }
}
