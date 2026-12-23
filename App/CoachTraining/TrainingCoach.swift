import Foundation

/// Which words are about training, so a talk turn carries the plan and the last sessions.
enum TrainingCoach {
    static let trainingWords: Set<String> = [
        "train", "training", "session", "sessions", "workout", "workouts", "plan", "week", "lift", "lifting", "squat",
        "squats", "run", "running", "walk", "walking", "cardio", "strength", "reps", "sets", "weights", "dumbbell",
        "dumbbells", "kettlebell", "skip", "skipped", "rest", "sore", "stretch", "mobility", "exercise", "gym",
    ]

    static func aboutTraining(_ text: String) -> Bool {
        text.lowercased().split { !$0.isLetter }.contains { trainingWords.contains(String($0)) }
    }
}
