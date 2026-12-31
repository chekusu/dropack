import SwiftUI

/// Placeholders for a region whose content is still loading. They reuse the
/// loaded view's own layout, so nothing moves when the content arrives.
///
/// Use them for lists, cards, detail pages and whole pages only. Buttons,
/// packaging/import progress, the camera and video keep their own indicators.
enum SkeletonStyle {
    static let fill = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(white: 1, alpha: 0.15) : UIColor(white: 0, alpha: 0.11) })
    static let sweepSeconds = 1.4
    static let revealSeconds = 0.25
}

private struct SkeletonMaskKey: EnvironmentKey { static let defaultValue = false }

private extension EnvironmentValues {
    /// True while a region is drawn a second time as the mask of its highlight.
    var isSkeletonMask: Bool {
        get { self[SkeletonMaskKey.self] }
        set { self[SkeletonMaskKey.self] = newValue }
    }
}

/// One solid placeholder, for a cover, a picture or a group read as one thing.
struct SkeletonBlock: View {
    var cornerRadius: CGFloat = 6
    @Environment(\.isSkeletonMask) private var isMask

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(isMask ? Color.black : SkeletonStyle.fill)
            .accessibilityHidden(true)
    }
}

/// One line of text at the surrounding font's real line height: about 0.6 of
/// the width for a title, 0.4 for secondary text or a paragraph's last line.
struct SkeletonLine: View {
    var fraction: CGFloat

    var body: some View {
        Text(verbatim: " ")
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay {
                GeometryReader { geometry in
                    SkeletonBlock(cornerRadius: min(6, geometry.size.height * 0.25))
                        .frame(width: geometry.size.width * fraction, height: geometry.size.height * 0.72)
                        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading)
                }
            }
            .accessibilityHidden(true)
    }
}

/// Text whose length can be estimated: as many lines as `sample` takes at the
/// surrounding font, the last one 0.4 of the width. The sample is never shown.
struct SkeletonParagraph: View {
    var sample: String

    var body: some View {
        Text(verbatim: sample)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .hidden()
            .overlay {
                // The most single lines that fit is the number of lines the sample has.
                ViewThatFits(in: .vertical) {
                    ForEach((1...6).reversed(), id: \.self) { count in
                        VStack(spacing: 0) {
                            ForEach(1...count, id: \.self) { line in
                                SkeletonLine(fraction: line == count ? 0.4 : 1).frame(maxHeight: .infinity)
                            }
                        }
                    }
                }
            }
            .accessibilityHidden(true)
    }
}

/// Swaps placeholders for the content in the same place with a short fade.
struct SkeletonReveal<Placeholder: View, Content: View>: View {
    var isLoading: Bool
    @ViewBuilder var placeholder: () -> Placeholder
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack(alignment: .topLeading) {
            if isLoading {
                placeholder().transition(.opacity)
            } else {
                content().transition(.opacity)
            }
        }
        .animation(.easeOut(duration: SkeletonStyle.revealSeconds), value: isLoading)
    }
}

extension View {
    /// Sweeps one highlight across every placeholder in this region together.
    /// Reduce Motion keeps the region still.
    func skeletonRegion(isActive: Bool = true) -> some View { modifier(SkeletonRegion(isActive: isActive)) }

    /// Marks content inside a region that is already known, such as a heading
    /// or a card background, so the highlight does not pass over it.
    func skeletonKnown() -> some View { modifier(SkeletonKnown()) }

    /// Reads a region of placeholders as one localized sentence and ignores taps.
    func skeletonAnnouncement(after title: String? = nil) -> some View {
        allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([title, L10n.tr("正在加载")].compactMap { $0 }.joined(separator: ", "))
    }
}

private struct SkeletonRegion: ViewModifier {
    var isActive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlay {
            if isActive, !reduceMotion {
                SkeletonSweep()
                    .mask(alignment: .topLeading) { content.environment(\.isSkeletonMask, true) }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

private struct SkeletonKnown: ViewModifier {
    @Environment(\.isSkeletonMask) private var isMask
    func body(content: Content) -> some View { content.opacity(isMask ? 0 : 1) }
}

private struct SkeletonSweep: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var direction
    @State private var moved = false

    var body: some View {
        GeometryReader { geometry in
            let band = max(120, geometry.size.width * 0.5)
            let travel = (geometry.size.width + band) / 2 * (direction == .rightToLeft ? -1 : 1)
            LinearGradient(colors: [.clear, .white.opacity(colorScheme == .dark ? 0.12 : 0.5), .clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: band, height: geometry.size.height)
                .offset(x: moved ? travel : -travel)
                .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .onAppear {
            withAnimation(.linear(duration: SkeletonStyle.sweepSeconds).repeatForever(autoreverses: false)) { moved = true }
        }
    }
}

#if DEBUG
/// `-dropack-hold-loading SECONDS` keeps first-load placeholders on screen so
/// their layout, VoiceOver text and Reduce Motion state can be checked.
/// Release builds never wait.
enum LoadingHold {
    static func wait() async {
        let seconds = UserDefaults.standard.double(forKey: "dropack-hold-loading")
        if seconds > 0 { try? await Task.sleep(for: .seconds(seconds)) }
    }
}
#endif
