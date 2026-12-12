import SwiftUI

/// Keep the illustrated scene independent of the text layout and the user's library.
struct OnboardingArtwork: View {
    let progress: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var opened = false

    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width, proxy.size.height) / 390
            let paused = reduceMotion || scenePhase != .active
            PaperAnimation(progress: opened || reduceMotion ? progress : -1, paused: paused)
                .frame(width: 390, height: 390)
                .scaleEffect(scale)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .environment(\.layoutDirection, .leftToRight)
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(duration: 1.05, bounce: 0.16)) {
                opened = true
            }
        }
    }
}

/// A single continuous timeline for the opening flourish (-1), packing (0),
/// flight (1) and the recipient's preview (2). Dragging runs it in either direction.
private struct PaperAnimation: View, Animatable {
    var progress: CGFloat
    let paused: Bool
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { context in
            let time = paused ? 0 : context.date.timeIntervalSinceReferenceDate
            PaperScene(progress: progress, time: time)
                .transaction { $0.animation = nil }
        }
    }
}

private struct PaperScene: View {
    let progress: CGFloat
    let time: CGFloat

    private var launch: CGFloat { max(0, -progress) }
    private var flight: CGFloat { max(0, 1 - abs(progress - 1)) }
    private var preview: CGFloat { min(1, max(0, progress - 1)) }
    private var packed: CGFloat { max(launch, flight) }
    private var bob: CGFloat { 4 * sin(time * 1.26) }
    private var sway: CGFloat { sin(time * 0.88) }
    private var planeCenter: CGPoint {
        CGPoint(x: 322 - 91 * flight - 185 * launch + 4 * sway,
                y: 40 + 45 * flight + 19 * launch + 1.5 * bob)
    }

    var body: some View {
        ZStack {
            Ellipse()
                .fill(Color(red: 0.02, green: 0.24, blue: 0.16).opacity(0.19 - 0.06 * preview))
                .frame(width: 190 + bob * 2 - flight * 42, height: 17)
                .blur(radius: 11)
                .offset(y: 165 - 31 * preview)

            FlightTrail(destination: planeCenter, phase: time)
                .opacity(1 - launch)

            album
            airplane

            glint(22, x: 62, y: 83, color: .orange)
            glint(26, x: 338, y: 273, color: .orange)
            glint(11, x: 355, y: 251, color: .orange)
            glint(14, x: 49, y: 296, color: .mint)
        }
    }

    private var album: some View {
        let rotation: CGFloat = 4 * sway - 13 * sin(progress * CGFloat.pi)
        return ZStack {
            envelope("Back")
            printStack
            envelope("Flap")
                .rotation3DEffect(.degrees(-89 * (1 - packed)), axis: (1, 0, 0),
                                  anchor: UnitPoint(x: 0.5, y: 0.09), perspective: 0.45)
                .opacity(max(0, packed * 4 - 3))
            envelope("Front")
            checkmark
        }
        .rotation3DEffect(.degrees(Double(rotation)), axis: (0, 1, 0), perspective: 0.54)
        .offset(y: bob)
    }

    private var checkmark: some View {
        let scale: CGFloat = max(0.01, min(1, (preview - 0.55) * 2.4))
        let rotation: CGFloat = 85 * (1 - preview) + 5 * sway
        return Image("OnboardingCheck")
            .resizable()
            .frame(width: 80, height: 80)
            .shadow(color: .black.opacity(0.18), radius: 6, y: 6)
            .scaleEffect(scale)
            .opacity(preview)
            .rotation3DEffect(.degrees(Double(rotation)), axis: (0, 1, 0))
            .offset(x: 84, y: 85)
    }

    private var airplane: some View {
        let turn: CGFloat = sin(CGFloat.pi * flight)
        let bank: CGFloat = 0.59 + 0.12 * sway + 0.24 * turn
        let heading: CGFloat = -32 + 3 * sway - 14 * turn
        return PaperPlane(bank: bank)
            .frame(width: 124, height: 124)
            .scaleEffect(0.61 + 1.21 * flight)
            .rotationEffect(.degrees(Double(heading)))
            .shadow(color: .black.opacity(0.14), radius: 5 + 6 * flight, y: 6 + 8 * flight)
            .position(planeCenter)
            .opacity(1 - launch)
    }

    private func envelope(_ layer: String) -> some View {
        Image("Onboarding" + layer)
            .resizable()
            .frame(width: 280, height: 180)
            .shadow(color: .black.opacity(0.13), radius: 3, y: 3)
            .shadow(color: Color(red: 0, green: 0.23, blue: 0.17).opacity(0.14), radius: 9, x: 3, y: 9)
            .scaleEffect(1 - 0.11 * flight - 0.34 * preview)
            .rotationEffect(.degrees(-5 - 8 * flight + sway))
            .offset(x: -18 * flight, y: 61 + 9 * flight + 90 * preview)
            .opacity(max(0, 1 - 1.8 * preview))
    }

    private var printStack: some View {
        let spread = 1 - packed
        return ZStack {
            printCard("Balloon", width: 147, x: -78 * spread, y: -22 + 76 * packed,
                      angle: -21 * spread - 6 * packed, tilt: 13)
            printCard("Beacon", width: 146, x: 78 * spread, y: -27 + 81 * packed,
                      angle: 17 * spread - 6 * packed, tilt: -13)
            printCard("Fuji", width: 171 + 44 * preview, x: 0,
                      y: -43 + 101 * packed + 39 * preview + sway * 2,
                      angle: 5 - 11 * packed, tilt: 2)
        }
        .scaleEffect(1 - 0.32 * packed)
        .offset(x: -18 * flight)
        .opacity(min(1, (1 - packed) * 3))
    }

    private func printCard(_ name: String, width: CGFloat, x: CGFloat, y: CGFloat, angle: CGFloat, tilt: CGFloat) -> some View {
        Image("Onboarding" + name)
            .resizable()
            .scaledToFit()
            .frame(width: width)
            .shadow(color: .black.opacity(0.12), radius: 2, y: 2)
            .shadow(color: .black.opacity(0.13), radius: 8, x: 3, y: 9)
            .rotation3DEffect(.degrees(tilt + 3 * sway), axis: (0, 1, 0), perspective: 0.35)
            .rotation3DEffect(.degrees(-5 + 23 * packed), axis: (1, 0, 0), perspective: 0.38)
            .rotationEffect(.degrees(angle + sway * tilt / 6))
            .offset(x: x, y: y + bob * tilt / 14)
    }

    private func glint(_ side: CGFloat, x: CGFloat, y: CGFloat, color: Color) -> some View {
        Path { path in
            let center = CGPoint(x: side / 2, y: side / 2)
            path.move(to: CGPoint(x: center.x, y: 0))
            for end in [CGPoint(x: side, y: center.y), CGPoint(x: center.x, y: side),
                        CGPoint(x: 0, y: center.y), CGPoint(x: center.x, y: 0)] {
                path.addQuadCurve(to: end, control: center)
            }
        }
        .fill(color.gradient)
        .frame(width: side, height: side)
        .scaleEffect(0.88 + 0.19 * sin(time * 2 + x))
        .rotationEffect(.degrees(sway * 12))
        .position(x: x, y: y)
        .opacity(0.85 * (1 - launch))
    }
}

private struct FlightTrail: View {
    let destination: CGPoint
    let phase: CGFloat

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: -6, y: 202))
            path.addCurve(to: CGPoint(x: 126, y: 59), control1: CGPoint(x: 55, y: 175), control2: CGPoint(x: 47, y: 27))
            path.addCurve(to: CGPoint(x: 106, y: 48), control1: CGPoint(x: 177, y: 92), control2: CGPoint(x: 52, y: 116))
            path.addCurve(to: destination, control1: CGPoint(x: 139, y: 6),
                          control2: CGPoint(x: destination.x - 80, y: destination.y + 50))
        }
        .stroke(Color(red: 0.29, green: 0.61, blue: 0.52).opacity(0.62),
                style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 7],
                                   dashPhase: -(phase * 8).truncatingRemainder(dividingBy: 11)))
    }
}

/// Rotate the folded sheet around its spine, then project the four faces in
/// back-to-front order. The bank angle stays within the visible side of the keel.
private struct PaperPlane: View {
    let bank: CGFloat

    var body: some View {
        Canvas { context, size in
            func project(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> CGPoint {
                let depth = y * sin(bank) + z * cos(bank)
                let scale = 400 / (400 - depth)
                return CGPoint(x: size.width / 2 + (x * 0.88 + depth * 0.48) * scale,
                               y: size.height / 2 + (y * cos(bank) - z * sin(bank)) * scale)
            }
            let nose = project(58, 0, 0)
            let far = project(-41, -48, 4)
            let ridge = project(-26, -3, 0)
            let keel = project(-39, 0, -34)
            let fold = project(-26, 4, 0)
            let near = project(-41, 48, 4)

            func face(_ start: CGPoint, _ end: CGPoint, _ light: Color, _ shade: Color) {
                var triangle = Path()
                triangle.move(to: nose)
                triangle.addLine(to: start)
                triangle.addLine(to: end)
                triangle.closeSubpath()
                context.fill(triangle, with: .linearGradient(Gradient(colors: [light, shade]),
                                                             startPoint: start, endPoint: end))
            }
            face(far, ridge, Color(red: 0.68, green: 0.92, blue: 0.75), Color(red: 0.15, green: 0.59, blue: 0.46))
            face(ridge, keel, Color(red: 0.01, green: 0.27, blue: 0.23), Color(red: 0.06, green: 0.42, blue: 0.32))
            face(keel, fold, Color(red: 0.09, green: 0.42, blue: 0.33), Color(red: 0.3, green: 0.67, blue: 0.52))
            face(fold, near, Color(red: 0.86, green: 0.98, blue: 0.81), Color(red: 0.3, green: 0.77, blue: 0.59))
        }
    }
}
