/// The coach's photos in the app guide.
enum PhotosGuide {
    static let routes: [Route] = [.photos, .bodyPhotos]

    static func entry(_ route: Route) -> GuideEntry? {
        switch route {
        case .photos:
            GuideEntry(
                title: "Photos you've sent",
                asks: ["photos", "my photos", "photos i sent", "photos i've sent", "old photos", "delete a photo", "send a photo"],
                body: "The camera beside Coach's message box sends up to six photos. Each is kept sealed in your journal: tap one to share or delete it. All of them: Training › Training settings › About you › Photos you've sent.",
                target: .route(route))
        case .bodyPhotos:
            GuideEntry(
                title: "You, over time", asks: ["progress photos", "body photos", "compare photos", "before and after"],
                body: "Training › Progress › You, over time: two of the photos of you your coach has, side by side. Tap a day, then a photo below, to change that side.",
                target: .route(route))
        default: nil
        }
    }
}
