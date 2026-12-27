/// What a timed move is called and how it is done, by its menu id: the frozen app's `lib/train/timed_menu.dart`.
public struct TimedMove: Sendable {
    public let name: String
    public let cue: String
    public let howTo: [String]
}

public func timedMove(_ id: String) -> TimedMove? { timedMoves[id] }

private let timedMoves: [String: TimedMove] = [
    "walk": TimedMove(
        name: "Walk", cue: "Easy walking, or march on the spot.",
        howTo: [
            "Walk at an easy pace: round the room, the house or the block.",
            "Stand tall and let your arms swing from the shoulder.",
            "Easy enough to talk in full sentences the whole way.",
        ]),
    "brisk-walk": TimedMove(
        name: "Brisk walk", cue: "Quick short steps, arms swinging.",
        howTo: [
            "Walk as if you are late: quick, short steps rather than long ones.",
            "Bend your arms and swing them from the shoulder, standing tall.",
            "Breathing harder, but still able to talk in sentences.",
        ]),
    "run": TimedMove(
        name: "Run", cue: "Relaxed shoulders, short quiet strides.",
        howTo: [
            "Run tall with relaxed shoulders and hands.",
            "Take short, quick, quiet strides that land under your hips, not out in front.",
            "Start slower than feels necessary; it is easy to go out too fast.",
        ]),
    "cycle": TimedMove(
        name: "Cycle", cue: "Spin smoothly in an easy gear.",
        howTo: [
            "Set the saddle so your knee stays slightly bent at the bottom of the stroke.",
            "Choose a gear that lets you spin smoothly, around 80 to 90 turns a minute.",
            "Change gear to change the effort rather than grinding a heavy one.",
        ]),
    "row-erg": TimedMove(
        name: "Rowing machine", cue: "Legs, then body, then arms.",
        howTo: [
            "Push with your legs first, then lean back a little, then pull the handle to your lower ribs.",
            "On the way back reverse it: arms, body, then bend your knees.",
            "Most of the power is your legs; don’t yank with your arms.",
        ]),
    "elliptical": TimedMove(
        name: "Elliptical", cue: "Stand tall, heels down.",
        howTo: [
            "Stand tall with your whole foot on the pedals, heels down.",
            "Push and pull through the handles in time with your legs.",
            "Raise the resistance rather than leaning on the handles.",
        ]),
    "stairs": TimedMove(
        name: "Stairs", cue: "Whole foot on each step.",
        howTo: [
            "Climb at a steady pace, your whole foot on each step.",
            "Stand tall, a light hand on the rail.",
            "Walk back down easily.",
        ]),
    "swim": TimedMove(
        name: "Swim", cue: "Long strokes; breathe every two or three.",
        howTo: [
            "Swim front crawl, or any stroke you know, at an easy, steady pace.",
            "Reach long and pull under your body; keep the kick light.",
            "Breathe out under water so you only breathe in when you turn your head.",
            "Rest at the wall whenever you need to.",
        ]),
    "skipping": TimedMove(
        name: "Skipping", cue: "Small hops; turn the rope from your wrists.",
        howTo: [
            "Hold the handles at hip height, elbows close to your sides.",
            "Turn the rope with your wrists, not big arm circles.",
            "Hop just high enough to clear it and land softly on the balls of your feet.",
            "Step out and walk for a few breaths whenever you trip or tire.",
        ]),
    "jumping-jacks": TimedMove(
        name: "Jumping jacks", cue: "Light feet, arms all the way up.",
        howTo: [
            "Jump your feet out wide as your arms sweep overhead.",
            "Jump back together as your arms come down.",
            "Land softly on the balls of your feet with your knees soft.",
            "Step the feet out instead of jumping to make it gentler.",
        ]),
    "high-knees": TimedMove(
        name: "High knees", cue: "Quick feet, knees to hip height.",
        howTo: [
            "Run on the spot on the balls of your feet.",
            "Drive each knee up to hip height and pump your arms.",
            "Stay tall: don’t lean back to get the knees up.",
        ]),
    "mountain-climbers": TimedMove(
        name: "Mountain climbers", cue: "Hips level, drive the knees.",
        howTo: [
            "Start in a high plank, hands under your shoulders.",
            "Drive one knee towards your chest, then switch legs quickly.",
            "Keep your hips level with your shoulders, not up in the air.",
            "Hands on a step or a sofa makes it easier.",
        ]),
    "burpees": TimedMove(
        name: "Burpees", cue: "Land soft, keep moving.",
        howTo: [
            "Squat and put your hands on the floor in front of your feet.",
            "Jump or step your feet back to a plank, then bring them back in.",
            "Stand and jump, reaching up; land softly and go again.",
            "Keep a steady rhythm you can hold rather than racing and stopping.",
        ]),
    "breathe": TimedMove(
        name: "Breathe", cue: "In through your nose for four, out slowly for six.",
        howTo: [
            "Sit or stand tall with your shoulders loose.",
            "Breathe in through your nose for four counts, letting your belly rise.",
            "Breathe out slowly for six counts.",
            "Keep it gentle: a calm breath, not a big forced one.",
        ]),
    "mobility": TimedMove(
        name: "Mobility", cue: "Roll your shoulders and neck, circle your arms, reach overhead.",
        howTo: [
            "Roll your shoulders and gently turn your head side to side.",
            "Circle your arms, small then big, both ways.",
            "Reach overhead and lean to each side.",
            "Move slowly and stay within what feels easy.",
        ]),
    "stretch": TimedMove(
        name: "Stretch", cue: "Hold each stretch 20–30 seconds, without bouncing.",
        howTo: [
            "Hold a calf, thigh and hip stretch for 20 to 30 seconds each side.",
            "Ease into each one until you feel a mild pull, never a sharp one.",
            "Breathe slowly and keep still: bouncing makes the muscle tighten.",
        ]),
    "warm-up": TimedMove(
        name: "Warm-up", cue: "March, circle your arms and hips, then a few light reps.",
        howTo: [
            "March on the spot or step side to side to get warm.",
            "Circle your arms and your hips, and swing each leg.",
            "Finish with a few light reps of the first exercise.",
        ]),
    "march": TimedMove(
        name: "March on the spot", cue: "Knees up, arms swinging.",
        howTo: [
            "Stand tall and lift one knee towards hip height.",
            "Swing the opposite arm forward, elbow bent.",
            "Switch legs in a steady rhythm, a little quicker as you warm up.",
        ]),
    "arm-circles": TimedMove(
        name: "Arm circles", cue: "Big, slow circles; reverse halfway.",
        howTo: [
            "Stand tall with your arms long and loose.",
            "Circle both arms forward, up, back and down.",
            "Start small and grow the circles; keep your ribs down rather than arching.",
            "Reverse the direction halfway.",
        ]),
    "shoulder-rolls": TimedMove(
        name: "Shoulder rolls", cue: "Up, back and down; reverse halfway.",
        howTo: [
            "Stand tall with your arms loose by your sides.",
            "Lift your shoulders towards your ears, roll them back, then down.",
            "Make the circle slow and full; don’t let your head poke forward.",
            "Reverse the direction halfway.",
        ]),
    "leg-swings": TimedMove(
        name: "Leg swings", cue: "Swing from the hip; switch legs halfway.",
        howTo: [
            "Stand side-on to a wall or chair and rest a hand on it.",
            "Swing the outside leg forward and back like a pendulum, knee soft.",
            "Let the swing grow, but keep your body tall rather than rocking with it.",
            "Switch legs halfway.",
        ]),
    "hip-circles": TimedMove(
        name: "Hip circles", cue: "Draw a circle with your hips; reverse halfway.",
        howTo: [
            "Stand with your feet wide and your hands on your hips.",
            "Circle your hips slowly, keeping your shoulders over your feet.",
            "Make the circle as big as is comfortable; switch direction halfway.",
        ]),
    "torso-twist": TimedMove(
        name: "Torso twist", cue: "Turn from the middle; hips face forward.",
        howTo: [
            "Stand with your feet wide and your arms out in front.",
            "Turn your chest to one side, then the other, in a smooth rhythm.",
            "Keep your hips facing forward: the turn comes from your middle back.",
        ]),
    "side-bend": TimedMove(
        name: "Side bend", cue: "Reach up and over; switch sides.",
        howTo: [
            "Stand tall with your feet wide.",
            "Reach one arm overhead and lean the other way, sliding the other hand down your leg.",
            "Lean straight to the side, not forward; hold a breath, then switch.",
        ]),
    "ankle-bounces": TimedMove(
        name: "Ankle bounces", cue: "Small, springy hops.",
        howTo: [
            "Stand on the balls of your feet with your knees soft.",
            "Bounce lightly off the floor, using your ankles more than your knees.",
            "Stay quiet and rhythmic; heel raises in place are a gentler option.",
        ]),
    "inchworm": TimedMove(
        name: "Inchworm", cue: "Walk the hands out to a plank, and back.",
        howTo: [
            "From standing, fold forward and put your hands on the floor, bending your knees as much as you need.",
            "Walk your hands out to a plank, body straight.",
            "Walk them back to your feet and roll up to standing.",
        ]),
    "worlds-greatest-stretch": TimedMove(
        name: "World’s greatest stretch", cue: "Lunge low, reach to the sky; switch sides.",
        howTo: [
            "Step into a long lunge and put both hands on the floor inside your front foot.",
            "Turn your chest and reach the inside arm to the ceiling, eyes following it.",
            "Keep the back leg long and the front heel down.",
            "Return, then switch sides.",
        ]),
    "cat-cow": TimedMove(
        name: "Cat-cow", cue: "Round up, then let the back dip, with your breath.",
        howTo: [
            "On hands and knees, hands under your shoulders and knees under your hips.",
            "Breathing out, round your back up and tuck your head.",
            "Breathing in, let your belly drop, lift your chest and look forward.",
            "Move slowly through your whole back, not just your neck.",
        ]),
    "childs-pose": TimedMove(
        name: "Child’s pose", cue: "Sit back, arms long, breathe.",
        howTo: [
            "Kneel, knees a little apart, and sit back towards your heels.",
            "Fold forward with your arms stretched out on the floor, forehead down.",
            "Breathe slowly into your back; a cushion under your hips helps if they don’t reach.",
        ]),
    "down-dog": TimedMove(
        name: "Downward dog", cue: "Hips high, heels towards the floor.",
        howTo: [
            "From hands and knees, lift your hips up and back into an upside-down V.",
            "Press the floor away and let your heels sink.",
            "Bend one knee, then the other, to loosen your calves.",
            "Bend both knees rather than rounding your back.",
        ]),
    "hip-flexor-stretch": TimedMove(
        name: "Kneeling hip-flexor stretch", cue: "Squeeze the back glute, hips forward; switch sides.",
        howTo: [
            "Kneel on one knee, the other foot forward, a cushion under the knee.",
            "Tuck your hips under and ease them forward until the front of the back hip stretches.",
            "Reach the arm on that side overhead; don’t arch your lower back.",
            "Switch sides halfway.",
        ]),
    "hamstring-stretch": TimedMove(
        name: "Hamstring stretch", cue: "Flat back, hinge at the hips; switch sides.",
        howTo: [
            "Put one heel forward with the toes up and the leg straight; bend the back knee.",
            "Hinge forward from the hips, back flat, until the back of the front leg stretches.",
            "Reaching for your toes by rounding your back stretches the wrong thing.",
            "Switch sides halfway.",
        ]),
    "open-book": TimedMove(
        name: "Open book", cue: "Lying on your side, open the top arm over; switch sides.",
        howTo: [
            "Lie on your side, knees bent in front of you, arms straight out together.",
            "Sweep the top arm up and over to the floor behind you, eyes following it.",
            "Keep your knees together and down: the turn is in your upper back.",
            "Return, then switch sides halfway.",
        ]),
]

extension Block {
    /// The how-to lines for what is on screen: the move's, the block's own, or its menu move's.
    public func howTo(move: String?) -> [String] {
        if let move { return timedMove(move)?.howTo ?? [] }
        return howTo.isEmpty ? variant.flatMap { timedMove($0)?.howTo } ?? [] : howTo
    }
}
