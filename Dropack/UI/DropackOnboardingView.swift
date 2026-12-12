import SwiftUI

struct DropackOnboardingView: View {
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var page = 0
    @GestureState(resetTransaction: Transaction(animation: .smooth(duration: 0.38)))
    private var swipe: CGFloat = 0
    @AccessibilityFocusState private var readingTitle: Bool

    private var pages: [(title: String, body: String)] {
        [
            (L10n.tr("把回忆装进相册"), L10n.tr("从「照片」或「文件」挑选照片和视频，在设备上打包成一本相册。")),
            (L10n.tr("一次隔空投送"), L10n.tr("用隔空投送分享整本相册。对方可以在 Dropack 中打开它。")),
            (L10n.tr("先预览，再保存"), L10n.tr("打开收到的相册，预览照片和视频，再决定是否同步到「照片」。"))
        ]
    }

    private var lastPage: Bool { page == pages.count - 1 }
    private var ink: Color {
        scheme == .dark ? Color(red: 0.92, green: 0.99, blue: 0.93) : Color(red: 0.055, green: 0.23, blue: 0.19)
    }

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width > proxy.size.height * 1.24 && !typeSize.isAccessibilitySize
            ScrollView {
                VStack(spacing: 0) {
                    header
                    if wide {
                        HStack(spacing: 0) {
                            artwork(side: min(proxy.size.width * 0.46, proxy.size.height - 68))
                            VStack(spacing: 22) {
                                caption
                                controls
                            }
                            .frame(maxWidth: 450)
                        }
                        .frame(maxHeight: .infinity)
                    } else {
                        Spacer(minLength: 8)
                        let available = max(150, proxy.size.height - 345)
                        let fraction: CGFloat = typeSize.isAccessibilitySize ? 0.32 : 0.51
                        artwork(side: min(proxy.size.width, available, proxy.size.height * fraction, 500))
                        Spacer(minLength: 14)
                        caption
                        Spacer(minLength: 28)
                        controls
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, wide ? 8 : 18)
                .frame(maxWidth: 1020, minHeight: proxy.size.height)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .foregroundStyle(ink)
        .background {
            let dark = scheme == .dark
            LinearGradient(colors: dark
                ? [Color(red: 0.045, green: 0.17, blue: 0.15), Color(red: 0.046, green: 0.077, blue: 0.07)]
                : [Color(red: 0.88, green: 0.96, blue: 0.93), Color(red: 0.99, green: 0.98, blue: 0.95)],
                startPoint: .topLeading, endPoint: .bottom)
                .overlay {
                    RadialGradient(colors: [dark ? .mint.opacity(0.12) : Color(red: 1, green: 0.98, blue: 0.85), .clear],
                                   center: UnitPoint(x: 0.48, y: 0.35), startRadius: 0, endRadius: 310)
                }
                .ignoresSafeArea()
        }
        .sensoryFeedback(.selection, trigger: page)
        .onChange(of: page) { readingTitle = true }
    }

    private var header: some View {
        HStack(spacing: 16) {
            DropackBrandLogo(width: 110)
                .environment(\.layoutDirection, .leftToRight)
            Spacer(minLength: 0)
            Button(action: onFinish) {
                Text(L10n.tr("跳过"))
                    .font(.body.weight(.medium))
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(RelayTheme.accent)
            .accessibilityIdentifier("onboarding.skip")
            .opacity(lastPage ? 0 : 1)
            .disabled(lastPage)
            .accessibilityHidden(lastPage)
        }
        .padding(.horizontal, 24)
    }

    private func artwork(side: CGFloat) -> some View {
        let dimension = max(1, side)
        let forward: CGFloat = direction == .rightToLeft ? 1 : -1
        return OnboardingArtwork(progress: CGFloat(page) + (reduceMotion ? 0 : swipe))
            .frame(width: dimension, height: dimension)
            .contentShape(Rectangle())
            .accessibilityHidden(true)
            .simultaneousGesture(DragGesture(minimumDistance: 12)
                .updating($swipe) { value, delta, _ in
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    let fraction = forward * value.translation.width / (dimension * 0.75)
                    delta = min(lastPage ? 0 : 1, max(page == 0 ? 0 : -1, fraction))
                }
                .onEnded { value in
                    let distance = value.translation.width
                    guard abs(distance) > abs(value.translation.height),
                          abs(distance) > dimension * 0.2 || abs(value.predictedEndTranslation.width) > dimension * 0.35 else { return }
                    move(by: distance * forward > 0 ? 1 : -1)
                })
    }

    private var caption: some View {
        let content = pages
        return VStack(spacing: 24) {
            HStack(spacing: 7) {
                ForEach(content.indices, id: \.self) { index in
                    Capsule()
                        .fill(RelayTheme.accent.opacity(index == page ? 1 : 0.23))
                        .frame(width: page == index ? 23 : 7, height: 7)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.tr("第 %@ 页，共 %@ 页", String(page + 1), String(content.count)))
            .accessibilityAdjustableAction { adjustment in
                switch adjustment {
                case .increment: move(by: 1)
                case .decrement: move(by: -1)
                @unknown default: break
                }
            }

            // Size for the longest translation so turning a page keeps the button still.
            ZStack(alignment: .top) {
                ForEach(content.indices, id: \.self) { index in
                    VStack(spacing: 12) {
                        Text(content[index].title)
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                        Text(content[index].body)
                            .font(.body)
                            .lineSpacing(4)
                            .foregroundStyle(ink.opacity(0.77))
                            .frame(maxWidth: 335)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(index == page ? 1 : 0)
                    .accessibilityHidden(index != page)
                }
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(content[page].title)
            .accessibilityValue(content[page].body)
            .accessibilityFocused($readingTitle)
        }
        .frame(maxWidth: 480)
        .padding(.horizontal, 24)
    }

    private var controls: some View {
        HStack(spacing: 12) {
            if page > 0 {
                Button { move(by: -1) } label: {
                    Image(systemName: "chevron.backward")
                        .font(.headline.bold())
                        .frame(width: 58, height: 58)
                        .background(RelayTheme.paleAccent, in: Circle())
                        .contentShape(Circle())
                }
                .accessibilityLabel(L10n.tr("上一步"))
                .accessibilityIdentifier("onboarding.back")
                .transition(.opacity)
            }

            Button {
                if lastPage { onFinish() } else { move(by: 1) }
            } label: {
                Text(lastPage ? L10n.tr("开始使用") : L10n.tr("继续"))
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, typeSize.isAccessibilitySize ? 12 : 50)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .overlay(alignment: .trailing) {
                        if !typeSize.isAccessibilitySize {
                            Image(systemName: "arrow.forward")
                                .font(.headline)
                                .padding(.trailing, 20)
                                .accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(RelayTheme.onAccent)
                    .background(RelayTheme.accent.gradient, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(.white.opacity(0.16), lineWidth: 1) }
                    .shadow(color: .black.opacity(0.12), radius: 7, y: 5)
                    .contentShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            }
            .accessibilityIdentifier(lastPage ? "onboarding.finish" : "onboarding.next")
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 430)
        .padding(.horizontal, 24)
    }

    private func move(by step: Int) {
        guard pages.indices.contains(page + step) else { return }
        withAnimation(reduceMotion ? nil : .spring(duration: 0.68, bounce: 0.13)) {
            page += step
        }
    }
}

#Preview {
    DropackOnboardingView(onFinish: {})
}
