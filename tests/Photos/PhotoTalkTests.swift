import Actions
import CoachPhone
import Engine
import Store
import XCTest

@testable import Penchant

/// What of a photo leaves the phone and what is kept: sealed before a message names it, sent once a message, never on every
/// message, and gone from the coach's reach when deleted.
@MainActor final class PhotoTalkTests: XCTestCase {
    private func open(_ transport: any CoachTransport, areas: Set<CoachArea> = Set(CoachArea.allCases), reach: any Reaching = FixedReach()) async
        -> (JournalModel, ConversationModel)
    {
        let journal = await PreviewJournal.model()
        let conversation = ConversationModel(journal: journal, settings: SettingsModel(uid: journal.uid, defaults: nil), navigator: Navigator())
        conversation.coach = CoachCenter(journal: journal, transport: transport, reach: reach, consent: DeviceConsentStore(uid: journal.uid, defaults: nil))
        conversation.coach?.consent.save(areas)
        return (journal, conversation)
    }

    private func photo(_ name: String) throws -> CoachPhoto { try XCTUnwrap(PhotoRenders.label(name, .systemOrange).pngData().flatMap(CoachPhoto.init)) }

    private func settled(_ journal: JournalModel, _ count: Int) async {
        for _ in 0..<100 where journal.coachState.album.count != count { try? await Task.sleep(for: .milliseconds(20)) }
    }

    func testAMessagesPhotosAreKeptAndSentAndTheAlbumOnlyWhenItIsSpokenOf() async throws {
        let script = ScriptedCoachTransport()
        let (journal, conversation) = await open(script)
        conversation.attached = [try photo("ONE"), try photo("TWO")]
        let docs = conversation.attached.map(\.id)
        await conversation.send("")
        XCTAssertEqual(conversation.messages.first?.photos, docs)
        XCTAssertTrue(conversation.attached.isEmpty)
        let sent = try XCTUnwrap(script.requests.first)
        XCTAssertEqual(sent.parts["foodPhotos"]?.array?.compactMap { $0["id"]?.string }, ["f1", "f2"])
        XCTAssertEqual(sent.parts["album"]?.array?.count, 2)
        for doc in docs { let read = await journal.photos.read(doc); XCTAssertNotNil(read.bytes) }

        await conversation.send("what should I eat tonight?")
        let next = try XCTUnwrap(script.requests.last)
        XCTAssertNil(next.parts["album"])
        XCTAssertNil(next.parts["foodPhotos"])
        await settled(journal, 2)
        await conversation.send("what did that label say?")
        XCTAssertEqual(script.requests.last?.parts["album"]?.array?.count, 2)
    }

    /// One from iCloud can take seconds to be read.
    func testSendTappedAgainWhileAPhotoIsReadIsOneMessage() async throws {
        let (_, conversation) = await open(ScriptedCoachTransport())
        let bytes = try XCTUnwrap(PhotoRenders.label("ONE", .systemOrange).pngData())
        conversation.attach([
            {
                try? await Task.sleep(for: .milliseconds(200))
                return bytes
            }
        ])
        async let first: Void = conversation.send("lunch")
        async let second: Void = conversation.send("lunch")
        _ = await (first, second)
        XCTAssertEqual(conversation.messages.filter { $0.from == .person }.map(\.photos.count), [1])
    }

    func testTheCoachIsShownAnOldPhotoOnlyUnderItsAreaAndNotOneDeleted() async throws {
        let (journal, conversation) = await open(ScriptedCoachTransport())
        await PhotoRenders.album(journal)
        let album = journal.coachState.album
        let label = try XCTUnwrap(album.first { $0.doc == "r1" }).id, body = try XCTUnwrap(album.first { $0.doc == "r3" }).id
        let call = ToolCall(id: "s", tool: "see_photos", input: .object(["photos": .array([label, body, "f99"].map(WireValue.string))]))
        func ids(_ r: ToolResult, _ key: String) -> [String] { (r.output[key]?.array ?? []).compactMap { $0["id"]?.string ?? $0.string } }

        let all = await PhotoParts.see(call, areas: [.training, .food], journal: journal)
        XCTAssertEqual(ids(all, "photos"), [label, body])
        XCTAssertEqual(ids(all, "gone"), ["f99"])
        XCTAssertEqual(all.areas, [.food, .training])
        let some = await PhotoParts.see(call, areas: [.training], journal: journal)
        XCTAssertEqual(ids(some, "photos"), [body])
        let part = await PhotoParts.listed(journal)?.sendable(under: [.training])
        XCTAssertFalse("\(part.debugDescription)".contains("Granola"))

        await journal.run(PhotoDelete.self, .init(photo: body), confirmed: true)
        journal.photos.deleted("r3")
        let after = await PhotoParts.see(call, areas: [.training, .food], journal: journal)
        XCTAssertEqual(ids(after, "gone"), [body, "f99"])
        _ = conversation
    }

    func testALargePhotoOfTheOlderAppIsMadeSmallEnoughToSend() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let noisy = UIGraphicsImageRenderer(size: CGSize(width: 1500, height: 2000), format: format).image { c in
            for i in 0..<30_000 {
                UIColor(hue: CGFloat(i % 97) / 97, saturation: 1, brightness: CGFloat(i % 13) / 13, alpha: 1).setFill()
                c.fill(CGRect(x: i * 37 % 1500, y: i * 91 % 2000, width: 14, height: 14))
            }
        }
        let old = try XCTUnwrap(noisy.jpegData(compressionQuality: 0.7))
        XCTAssertGreaterThan(old.count, CoachPhoto.mostBytes)
        let now = await CoachPhoto.sendable(old)
        XCTAssertLessThanOrEqual(try XCTUnwrap(now).count, CoachPhoto.mostBytes)
    }

    func testAMessageWithPhotosComesBackAfterARelaunchAndFromTheWait() throws {
        let message = CoachMessage(id: "m", from: .person, at: Date(timeIntervalSince1970: 1_797_000_000), blocks: [], photos: ["a", "b"])
        let back = try XCTUnwrap(ThreadCoding.message(ThreadCoding.envelope(message), id: "m", at: message.at))
        XCTAssertEqual(back.photos, ["a", "b"])
        XCTAssertTrue(back.blocks.isEmpty)
        XCTAssertEqual(ThreadCoding.envelope(message).text, "2 photos.")
        let old = #"[{"id":"m1","text":"hello","since":786000000}]"#
        XCTAssertNil(try JSONDecoder().decode([KeptMessage].self, from: Data(old.utf8)).first?.photos)
    }

    /// The coach gives no figures for a food it names as saved: the meal takes the food's own, kept or about to be.
    func testASavedFoodsFiguresReachTheMeal() async throws {
        let (journal, _) = await open(ScriptedCoachTransport())
        let twigs = FoodSave.Input(name: "Bran Twigs", figures: .init(unit: "g", basis: 40, nutrients: ["kcal": 110, "proteinG": 4]), serving: 40)
        let had = [MealItemInput(name: "Bran twigs", amount: 80, unit: "g"), MealItemInput(name: "Bran Twigs", amount: 1, unit: "serving"),
            MealItemInput(name: "Bran Twigs", amount: 1, unit: "pack"), MealItemInput(name: "Toast", amount: 1, unit: "serving")]
        XCTAssertEqual(journal.filled(had, saving: [twigs]).map { $0.nutrients?["kcal"] }, [220, 110, nil, nil])
        await journal.run(FoodSave.self, twigs, confirmed: true)
        for _ in 0..<100 where journal.coachState.foods.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(journal.filled(had, saving: []).map { $0.nutrients?["proteinG"] }, [8, 4, nil, nil])
    }
}
