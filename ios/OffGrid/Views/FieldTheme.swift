import SwiftUI

extension Color {
    static let offgridBackground = Color(red: 4 / 255, green: 8 / 255, blue: 5 / 255)
    static let offgridSurface = Color(red: 13 / 255, green: 22 / 255, blue: 16 / 255)
    static let offgridSurface2 = Color(red: 20 / 255, green: 32 / 255, blue: 23 / 255)
    static let offgridAccent = Color(red: 186 / 255, green: 245 / 255, blue: 198 / 255)
    static let offgridAccentStrong = Color(red: 85 / 255, green: 211 / 255, blue: 119 / 255)
    static let offgridText = Color(red: 235 / 255, green: 247 / 255, blue: 238 / 255)
    static let offgridMuted = Color(red: 154 / 255, green: 176 / 255, blue: 160 / 255)
    static let offgridBorder = Color(red: 38 / 255, green: 70 / 255, blue: 46 / 255)
    static let offgridDanger = Color(red: 255 / 255, green: 132 / 255, blue: 132 / 255)
    static let offgridSuccess = Color(red: 155 / 255, green: 232 / 255, blue: 168 / 255)
}

struct FieldCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(Color.offgridSurface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

extension View {
    func fieldCard() -> some View {
        modifier(FieldCard())
    }

    func fieldInput() -> some View {
        self
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color.offgridSurface2)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.offgridBorder.opacity(0.7), lineWidth: 1)
            }
            .foregroundColor(Color.offgridText)
    }
}

struct FieldButtonStyle: ButtonStyle {
    let prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.callout, design: .rounded).weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(prominent ? Color.offgridAccent : Color.offgridSurface2)
            .foregroundColor(prominent ? Color.offgridBackground : Color.offgridText)
            .clipShape(Capsule())
            .overlay {
                Capsule()
                    .stroke(prominent ? Color.clear : Color.offgridBorder.opacity(0.75), lineWidth: 1)
            }
            .opacity(configuration.isPressed ? 0.78 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
    }
}
