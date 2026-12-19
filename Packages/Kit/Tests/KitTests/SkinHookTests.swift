import Foundation
import SwiftUI
import Testing

@testable import Kit

/// A skin that fills every M4b hook with something plain and visible, so the seams show in a still.
private struct ProbeSkin: Skin {
    var ambientRates: AmbientRates { AmbientRates(chrome: 2) }

    func pressSpan(_ part: SkinPart, look: Look) -> TimeInterval { 0.4 }

    func press(_ part: SkinPart, phase: SkinPressPhase, look: Look) -> AnyView? {
        let p = min(1, phase.sinceDown / 0.4)
        return AnyView(Canvas { context, size in
            for i in 0..<12 {
                let a = Double(i) / 12 * 2 * .pi
                let r = (0.5 + p) * size.height
                let c = CGPoint(x: size.width / 2 + cos(a) * r * 1.4, y: size.height / 2 + sin(a) * r * 0.6)
                context.fill(Path(ellipseIn: CGRect(x: c.x - 2, y: c.y - 2, width: 4, height: 4)),
                    with: .color(look.dimFlashingLights ? .gray : .pink))
            }
        })
    }

    func pressWrap(_ part: SkinPart, phase: SkinPressPhase, look: Look, content: AnyView) -> AnyView {
        AnyView(content.offset(x: phase.held ? 3 : 0).colorInvert())
    }

    func headingGlow(_ style: TypeStyle, look: Look) -> [SkinShadow] {
        [SkinShadow(.red.opacity(0.8), radius: 0, x: -1.5), SkinShadow(.blue.opacity(0.8), radius: 0, x: 1.5),
         SkinShadow(.green.opacity(0.6), radius: 6)]
    }

    func chartLook(look: Look) -> ChartLook {
        ChartLook(join: .straight, point: .square, line: .green, grid: .green.opacity(0.5), gridDash: [1, 3],
            axisInk: .green)
    }

    func card(_ card: SkinCard, look: Look, t: TimeInterval) -> AnyView? {
        AnyView(Rectangle().strokeBorder(card == .pane ? Color.green : .orange, style: StrokeStyle(lineWidth: 2, dash: [6, 3])))
    }

    func transitionSpan(_ transition: SkinTransition, look: Look) -> TimeInterval { 0.3 }

    func transition(_ transition: SkinTransition, look: Look, progress: Double) -> AnyView? {
        AnyView(GeometryReader { geo in
            Rectangle().fill(.cyan).frame(height: 3).offset(y: geo.size.height * progress)
        })
    }

    func moment(_ moment: SkinMoment, look: Look, progress: Double, anchors: SkinAnchors) -> AnyView? {
        guard moment == .entrySaved, let from = anchors[.logButton], let to = anchors[.dialRing] else { return nil }
        return AnyView(Canvas { context, _ in
            var beam = Path()
            beam.move(to: CGPoint(x: from.midX, y: from.midY))
            beam.addLine(to: CGPoint(x: to.midX, y: to.maxY))
            context.stroke(beam, with: .color(.pink), lineWidth: 3)
            context.stroke(Path(ellipseIn: to.insetBy(dx: -4, dy: -4)), with: .color(.pink.opacity(progress)), lineWidth: 4)
        })
    }
}

private let probe = Theme(
    id: "probe", name: "Probe", palettes: Theme.paper.palettes, train: Theme.paper.train, square: true, terminalFace: false)

@MainActor private func still(
    _ name: String, _ size: CGSize, reduceMotion: Bool = false, dimFlashing: Bool = false, @ViewBuilder _ view: () -> some View
) {
    guard let dir = ProcessInfo.processInfo.environment["RENDER_DIR"] else { return }
    let look = Look(theme: probe, brightness: .light, reduceMotion: reduceMotion, dimFlashingLights: dimFlashing)
    let renderer = ImageRenderer(content: view().frame(width: size.width, height: size.height)
        .background(Color.white).environment(\.look, look))
    renderer.scale = 2
    guard let image = renderer.cgImage else { return }
    let url = URL(fileURLWithPath: dir).appending(path: "\(name).png")
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

@MainActor @Suite(.serialized) struct SkinHookTests {
    init() { Skins.register(ProbeSkin(), for: probe) }

    @Test func defaultsDrawNothingNew() {
        let paper = PaperSkin()
        let look = Look()
        #expect(paper.pressSpan(.primaryButton, look: look) == 0)
        #expect(paper.press(.primaryButton, phase: SkinPressPhase(sinceDown: 0), look: look) == nil)
        #expect(paper.headingGlow(TypeScale.displayXL, look: look).isEmpty)
        #expect(paper.chartLook(look: look) == ChartLook.standard(look))
        #expect(paper.card(.pane, look: look, t: 0) == nil)
        #expect(paper.transitionSpan(.placeSwitched, look: look) == 0)
        #expect(ChartLook.terminal(look).gridDash == [1, 3])
        #expect(paper.moment(.entrySaved, look: look, progress: 0.5, anchors: SkinAnchors()) == nil)
        #expect(AmbientRates.still.chrome == 0)
        #expect(!look.dimFlashingLights)
    }

    @Test func onlyDisplayStepsGlow() {
        #expect(Typed.headings.contains(TypeScale.displayXL))
        #expect(!Typed.headings.contains(TypeScale.body))
    }

    @Test func pressPhaseHeldUntilRelease() {
        #expect(SkinPressPhase(sinceDown: 0.1).held)
        #expect(!SkinPressPhase(sinceDown: 0.3, sinceUp: 0.1).held)
    }

    @Test func stills() {
        let wide = CGSize(width: 320, height: 120)
        still("press-effect", wide) {
            PrimaryButton("Save") {}.padding(Space.xl).environment(\.skinPressPhase, SkinPressPhase(sinceDown: 0.12))
        }
        still("press-reduce-motion", wide, reduceMotion: true) {
            PrimaryButton("Save") {}.padding(Space.xl).environment(\.skinPressPhase, SkinPressPhase(sinceDown: 0.12))
        }
        still("press-dim-flashing", wide, dimFlashing: true) {
            PrimaryButton("Save") {}.padding(Space.xl).environment(\.skinPressPhase, SkinPressPhase(sinceDown: 0.12))
        }
        still("heading-glow", wide) { Text("Today").type(TypeScale.displayXL).padding(Space.xl) }
        still("pane-card", CGSize(width: 320, height: 160)) {
            VStack(spacing: Space.s) {
                Pane { Text("A pane").type(TypeScale.body) }
                Text("A Need").type(TypeScale.body).padding(Space.l).frame(maxWidth: .infinity).skinCard(.needCard)
            }
            .padding(Space.m)
        }
        still("transition-frame", CGSize(width: 320, height: 200)) {
            Text("A page").type(TypeScale.body).frame(maxWidth: .infinity, maxHeight: .infinity)
                .skinTransitionFrame(.placeSwitched, progress: 0.4)
        }
        still("moment-anchors", CGSize(width: 320, height: 420)) {
            VStack {
                DayDial(beads: [], diameter: 220)
                Spacer()
                LogButton {}
            }
            .padding(Space.l)
            .skinMoment(.entrySaved, progress: 0.7)
        }
        still("chart-look", CGSize(width: 320, height: 160)) {
            let chart = Look(theme: probe).chartLook
            Canvas { context, size in
                var grid = Path()
                for y in stride(from: 20.0, to: size.height, by: 30) {
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(grid, with: .color(chart.grid), style: chart.gridStroke)
                let pts = [0.2, 0.6, 0.4, 0.8, 0.5].enumerated().map {
                    CGPoint(x: 30 + Double($0.offset) * 60, y: size.height * (1 - $0.element))
                }
                var line = Path()
                line.addLines(pts)
                context.stroke(line, with: .color(chart.line), lineWidth: chart.lineWidth)
                for p in pts {
                    let r = CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)
                    context.fill(chart.point == .square ? Path(r) : Path(ellipseIn: r), with: .color(chart.line))
                }
            }
        }
    }
}
