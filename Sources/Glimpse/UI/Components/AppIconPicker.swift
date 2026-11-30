import SwiftUI

struct AppIconPicker: View {
    @Binding var selection: AppIconStyle
    var size: CGFloat = 60

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppIconStyle.allCases) { style in
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { selection = style }
                } label: {
                    VStack(spacing: 6) {
                        AppIconImage(size: size, style: style)
                            .scaleEffect(selection == style ? 1.06 : 1)
                            .overlay {
                                RoundedRectangle(cornerRadius: size * 0.18 + 3, style: .continuous)
                                    .strokeBorder(Color.brand, lineWidth: 2)
                                    .padding(size * 0.098 - 3)
                                    .opacity(selection == style ? 1 : 0)
                            }
                        Text(style.title)
                            .font(.system(size: 11.5, weight: selection == style ? .medium : .regular))
                            .foregroundStyle(selection == style ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(style.title)
            }
        }
    }
}
