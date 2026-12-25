import Actions
import CoachPhone
import Kit
import Store
import SwiftUI

/// The coach's photos as pages, with made-up pictures drawn here.
enum PhotoRenders {
    @MainActor static var cases: [RenderCase] { [("", nil), ("-neon", .neon), ("-terminal", .terminal)].flatMap(looks) }

    @MainActor private static func looks(_ suffix: String, _ theme: Theme?) -> [RenderCase] {
        func kept<V: View>(_ name: String, seed: PreviewJournal.Seed = .threeHabits, @ViewBuilder view: @escaping @MainActor (JournalModel) -> V) -> RenderCase {
            RenderCase(name + suffix, seed: seed, theme: theme, prepare: { await album($0) }, view: view)
        }
        return [
            kept("photos-composer") { _ in
                Attaching { Threaded([.person("How do I look?"), .coach(.text("Send me one from the front."))]) { CoachShell() } }
            },
            kept("photos-thread") { _ in
                Threaded([
                    ThreadLine(from: .person, blocks: [CoachBlock(.text("Which of these has more protein?"))], photos: ["r1", "r2", "lost"]),
                    .claude("The granola, 9.6 g against 7.1 g per 100.", read: ReadLine(areas: [.food])),
                    ThreadLine(from: .person, blocks: [], photos: ["r3"]),
                    .claude("Your waist is narrower than in October. The light and the pose are the same, so that is a fair comparison.", read: ReadLine(areas: [.training])),
                ]) { CoachShell() }
            },
            kept("photos-all", seed: .switchBuild) { _ in PhotosScreen() },
            kept("photos-body", seed: .switchBuild) { _ in BodyPhotosScreen() },
            kept("photos-page") { _ in PhotoFlow(doc: "r1", among: ["r1", "r2", "r3"]) },
            kept("photos-delete") { _ in PhotoFlow(doc: "r3", among: ["r3"], deleting: true) },
            kept("photos-progress", seed: .switchBuild) { _ in ProgressScreen() },
        ]
    }

    /// Labels, kit and a figure across three months; `lost` is in no album and no store.
    @MainActor static func album(_ journal: JournalModel) async {
        let now = journal.clock()
        let all: [(doc: String, days: Double, kind: String, note: String, picture: UIImage)] = [
            ("r0", 63, "body", "Front, relaxed", figure(0.40)), ("r4", 40, "label", "Orange drink, back label", label("ORANGE", .systemTeal)),
            ("r5", 34, "body", "Front, relaxed", figure(0.36)), ("r6", 33, "kit", "16 kg kettlebell", label("16 KG", .darkGray)),
            ("r1", 4, "label", "Hilltop Oat & Honey Granola, back label, 9.6 g protein per 100 g", label("GRANOLA", .systemOrange)),
            ("r2", 4, "label", "Bran twigs, back label", label("TWIGS", .systemBrown)), ("r3", 0, "body", "Front, relaxed, morning light", figure(0.33)),
        ]
        for one in all {
            guard let photo = one.picture.pngData().flatMap(CoachPhoto.init) else { continue }
            var ctx = journal.context(via: .coach)
            ctx.now = now.addingTimeInterval(-one.days * 86400)
            _ = try? await journal.runner.run(PhotoAdd.self, .init(photos: [.init(doc: one.doc, jpeg: photo.jpeg)]), ctx: ctx)
            _ = try? await journal.runner.run(PhotoList.self, .init(docs: [one.doc], at: ctx.now), ctx: ctx)
            let id = try? await journal.runner.journal.coachState()?.state.photo(doc: one.doc)?.id
            _ = try? await journal.runner.run(PhotoNote.self, .init(photo: id ?? "", kind: one.kind, note: one.note), ctx: ctx)
            await journal.photos.read(one.doc)
        }
        await journal.photos.read("lost")
        for _ in 0..<40 where journal.coachState.album.count < all.count || journal.coachState.album.last?.note == nil {
            try? await Task.sleep(for: .milliseconds(25))
        }
    }

    @MainActor static func label(_ name: String, _ ink: UIColor) -> UIImage {
        let size = CGSize(width: 600, height: 800)
        return UIGraphicsImageRenderer(size: size).image { c in
            ink.setFill()
            c.fill(CGRect(origin: .zero, size: size))
            (name as NSString).draw(at: CGPoint(x: 60, y: 80), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 90), .foregroundColor: UIColor.white])
            for i in 0..<8 { UIColor.white.setFill(); c.fill(CGRect(x: 60, y: 260 + i * 60, width: 480 - i * 20, height: 28)) }
        }
    }

    /// A plain figure, `waist` of the width across.
    @MainActor static func figure(_ waist: CGFloat) -> UIImage {
        let size = CGSize(width: 600, height: 800)
        return UIGraphicsImageRenderer(size: size).image { c in
            UIColor(white: 0.82, alpha: 1).setFill()
            c.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.45, green: 0.52, blue: 0.62, alpha: 1).setFill()
            c.cgContext.fillEllipse(in: CGRect(x: 245, y: 60, width: 110, height: 130))
            let half = waist * 300, body = UIBezierPath()
            body.move(to: CGPoint(x: 160, y: 210))
            body.addLine(to: CGPoint(x: 440, y: 210))
            body.addQuadCurve(to: CGPoint(x: 300 + half + 20, y: 520), controlPoint: CGPoint(x: 300 + half - 10, y: 400))
            body.addLine(to: CGPoint(x: 300 + half, y: 800))
            body.addLine(to: CGPoint(x: 300 - half, y: 800))
            body.addLine(to: CGPoint(x: 300 - half - 20, y: 520))
            body.addQuadCurve(to: CGPoint(x: 160, y: 210), controlPoint: CGPoint(x: 300 - half + 10, y: 400))
            body.fill()
        }
    }
}

/// `content` with four photos waiting in the composer.
private struct Attaching<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        content.onAppear {
            guard conversation.attached.isEmpty else { return }
            let pictures = [PhotoRenders.figure(0.36), PhotoRenders.label("GRANOLA", .systemOrange), PhotoRenders.label("TWIGS", .systemBrown), PhotoRenders.figure(0.33)]
            conversation.attached = pictures.compactMap { $0.pngData().flatMap(CoachPhoto.init) }
        }
    }
}
