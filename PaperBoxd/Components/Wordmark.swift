import SwiftUI

/// The Paperboxd mark (public/paperboxd.svg on the web, as a template vector
/// image set) plus "Paperboxd" in Geist 600 at −0.035 em. Replaces Snell.
struct Wordmark: View {
    /// Point size of the name; the mark scales with it.
    var size: CGFloat = 22
    var showsName = true
    var color: Color = .ink

    var body: some View {
        HStack(spacing: size * 0.32) {
            Image("PaperboxdMark")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(height: size * 0.92)
            if showsName {
                Text("Paperboxd")
                    .font(.geist(size, .semibold))
                    .tracking(-0.035 * size)
            }
        }
        .foregroundStyle(color)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Paperboxd")
    }
}
