import Foundation

/// One "build the sentence" exercise. Pure data: swap in any lesson and the board,
/// the tray and the feedback all follow.
struct Lesson: Identifiable, Hashable, Sendable {
    struct Decoy: Hashable, Sendable {
        /// The word or phrase printed on the sticker.
        let text: String
        /// The short "why" line shown in the hint pill when this decoy is dropped.
        let reason: String
    }

    let id: String
    /// Small label above the prompt, e.g. "Make it in French".
    let instruction: String
    /// The sentence the learner reads, e.g. "I'd like a coffee, please."
    let prompt: String
    /// The correct stickers, in sentence order. One tray slot is created per entry.
    let targets: [String]
    /// What each target means in English, in the same order, e.g. "would like" for
    /// "voudrais". The success receipt lists them like the lines of a bill. May be empty.
    let meanings: [String]
    /// Plausible wrong stickers, each with its explanation.
    let decoys: [Decoy]
    /// The finished sentence, with its punctuation, shown on the win sticker.
    let solution: String
    /// Drives sticker styles, tilts and positions so the board is reproducible.
    let seed: UInt64
    /// The café stickers that drop into the pile with the words, e.g. a café crème and a
    /// croissant for ordering a coffee.
    let decor: [CafeArt]

    init(
        id: String,
        instruction: String = "Make it in French",
        prompt: String,
        targets: [String],
        meanings: [String] = [],
        decoys: [Decoy],
        solution: String? = nil,
        seed: UInt64,
        decor: [CafeArt] = [.croissant, .cafeCreme, .macaron, .sugarCube]
    ) {
        precondition(!targets.isEmpty, "A lesson needs at least one target word.")
        precondition(meanings.isEmpty || meanings.count == targets.count, "One meaning per target word.")
        self.id = id
        self.instruction = instruction
        self.prompt = prompt
        self.targets = targets
        self.meanings = meanings
        self.decoys = decoys
        self.solution = solution ?? targets.joined(separator: " ") + "."
        self.seed = seed
        self.decor = decor
    }
}

// MARK: - Sample lessons

extension Lesson {
    static let coffee = Lesson(
        id: "coffee",
        prompt: "I'd like a coffee, please.",
        targets: ["Je", "voudrais", "un café", "s'il vous plaît"],
        meanings: ["I", "would like", "a coffee", "please"],
        decoys: [
            Decoy(text: "Tu", reason: "Tu means you. Here it's you speaking: je."),
            Decoy(text: "veux", reason: "Veux is a blunt I want. Voudrais is the polite I'd like."),
            Decoy(text: "une", reason: "Café takes un, not une."),
            Decoy(text: "thé", reason: "Thé is tea, not coffee."),
            Decoy(text: "merci", reason: "Merci is thank you. Please is s'il vous plaît."),
            Decoy(text: "le pain", reason: "Le pain is bread. You're ordering a coffee."),
            Decoy(text: "bonjour", reason: "Bonjour is hello, not part of this sentence."),
            Decoy(text: "je suis", reason: "Je suis means I am."),
        ],
        solution: "Je voudrais un café, s'il vous plaît.",
        seed: 0xC0FFEE,
        decor: [.cafeCreme, .croissant, .sugarCube, .macaron]
    )

    static let friend = Lesson(
        id: "friend",
        prompt: "My friend is very nice.",
        targets: ["Mon ami", "est", "très", "sympa"],
        meanings: ["my friend", "is", "very", "nice"],
        decoys: [
            Decoy(text: "sont", reason: "Sont is are, for more than one. One friend est."),
            Decoy(text: "trop", reason: "Trop means too much, not very."),
            Decoy(text: "beaucoup", reason: "Beaucoup means a lot. Use très before an adjective."),
            Decoy(text: "mon chat", reason: "Mon chat is my cat."),
            Decoy(text: "et", reason: "Et means and."),
            Decoy(text: "il", reason: "Il means he. Mon ami is already the subject."),
            Decoy(text: "méchant", reason: "Méchant means mean, the opposite of sympa."),
            Decoy(text: "suis", reason: "Suis goes with je: je suis."),
        ],
        solution: "Mon ami est très sympa.",
        seed: 0xA_1111,
        decor: [.macaron, .painAuChocolat, .croissant, .baguette]
    )

    static let samples: [Lesson] = [.coffee, .friend]
}
