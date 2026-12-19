import Kit
import Store
import SwiftUI

extension SignInFailure {
    var words: String {
        switch self {
        case .wrongPassword: "Wrong password."
        case .noAccount: "No account uses this email."
        case .emailInUse: "This email already has an account."
        case .weakPassword: "Use at least 6 characters."
        case .badEmail: "That isn't an email address."
        case .offline: "No connection. Try again when you're online."
        case .tooManyTries: "Too many tries. Wait a few minutes and try again."
        case .keychain: "This phone couldn't save the sign-in. Try again."
        case .other: "Couldn't sign in. Try again."
        }
    }
}

extension UnlockResult {
    /// Nil for `.opened`.
    var words: String? {
        switch self {
        case .opened: nil
        case .wrongKey: "That recovery key is for a different journal."
        case .failed: "Couldn't open your journal. Try again."
        case .unreadable(let parse):
            switch parse {
            case .ok: nil
            case .badCharacter(let position, let character):
                "\u{201C}\(character)\u{201D} (\(Self.place(position))) isn't used in recovery keys."
            case .wrongLength(let count):
                "A recovery key has \(RecoveryKeyText.characters) characters. This has \(count)."
            case .typo(let position?): "C\(Self.place(position).dropFirst()) looks wrong."
            case .typo(nil): "This isn't a recovery key. Check it against your saved copy."
            }
        }
    }

    private static func place(_ position: Int) -> String {
        let size = RecoveryKeyText.groupSize
        return "character \((position - 1) % size + 1) of group \((position - 1) / size + 1)"
    }
}

/// A line under an answer saying what went wrong.
struct ProblemLine: View {
    let text: String?

    var body: some View {
        Group {
            if let text {
                Text(text).type(TypeScale.body, .danger).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Space.s)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .changes(on: text)
    }
}

/// `KitField`'s look, for a password.
struct PasswordField: View {
    let prompt: String
    @Binding var text: String
    let newPassword: Bool
    @Environment(\.look) private var look

    var body: some View {
        SecureField(prompt, text: $text)
            .textContentType(newPassword ? .newPassword : .password)
            .font(look.font(TypeScale.bodyL))
            .padding(.horizontal, Space.l)
            .frame(minHeight: Sizes.pillHeight)
            .background(look.palette.surface.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.input)))
            .overlay(
                RoundedRectangle(cornerRadius: look.corner(Radius.input))
                    .strokeBorder(look.palette.outline.color, lineWidth: 1))
    }
}
