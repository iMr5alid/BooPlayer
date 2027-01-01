import UIKit

/// The subtitle timing in this app's own look: the seconds in the middle and a
/// step to each side, half a second across and a tenth up and down. The
/// picture plays on behind it, so each step shows on the subtitles.
final class SubtitleOffsetViewController: UIViewController, RemotePlayerNavigable {
    /// The wording, made on the Dart side. The ones with a number in them
    /// carry "{value}" where it goes.
    struct Words {
        let title: String
        let note: String
        let seconds: String
        let step: String
    }

    private enum Side: CaseIterable {
        case up, left, right, down

        var step: TimeInterval {
            switch self {
            case .up: return 0.1
            case .down: return -0.1
            case .left: return -0.5
            case .right: return 0.5
            }
        }

        var symbol: String {
            switch self {
            case .up: return "chevron.up"
            case .down: return "chevron.down"
            case .left: return "chevron.left"
            case .right: return "chevron.right"
            }
        }

        var isAcross: Bool { self == .left || self == .right }
    }

    private static let holdToReset: TimeInterval = 0.6
    private static let holdToRepeat: TimeInterval = 0.45
    private static let repeatEvery: TimeInterval = 0.2

    var onClosed: (() -> Void)?
    private let words: Words
    private let accent: UIColor
    private var delay: TimeInterval
    private let applyDelay: (TimeInterval) -> TimeInterval
    private let valueLabel = UILabel()
    private let middle = FocusableView()
    private let shade = CAGradientLayer()
    private var marks: [Side: (arrow: UIImageView, label: UILabel)] = [:]
    private var holdTimer: Timer?

    init(
        words: Words, delay: TimeInterval, accent: UIColor,
        applyDelay: @escaping (TimeInterval) -> TimeInterval
    ) {
        self.words = words
        self.delay = delay
        self.accent = accent
        self.applyDelay = applyDelay
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        // Darkest behind the words, and clear where the subtitles are.
        shade.colors = [0.8, 0.65, 0.15, 0].map { UIColor(white: 0, alpha: $0).cgColor }
        shade.locations = [0, 0.62, 0.82, 1]
        view.layer.insertSublayer(shade, at: 0)

        let title = UILabel()
        title.text = words.title
        title.font = .systemFont(ofSize: 42, weight: .bold)
        title.textColor = .white
        title.textAlignment = .center

        let note = UILabel()
        note.text = words.note
        note.font = .systemFont(ofSize: 27)
        note.textColor = UIColor(white: 1, alpha: 0.7)
        note.textAlignment = .center
        note.numberOfLines = 0
        note.widthAnchor.constraint(lessThanOrEqualToConstant: 860).isActive = true

        valueLabel.font = .monospacedDigitSystemFont(ofSize: 76, weight: .heavy)
        valueLabel.textAlignment = .center
        valueLabel.translatesAutoresizingMaskIntoConstraints = false
        middle.addSubview(valueLabel)
        NSLayoutConstraint.activate([
            middle.widthAnchor.constraint(equalToConstant: 380),
            middle.heightAnchor.constraint(equalToConstant: 150),
            valueLabel.centerXAnchor.constraint(equalTo: middle.centerXAnchor),
            valueLabel.centerYAnchor.constraint(equalTo: middle.centerYAnchor),
        ])

        // Time runs to the right in every language, as it does on the seek bar.
        let across = UIStackView(arrangedSubviews: [mark(.left), middle, mark(.right)])
        across.semanticContentAttribute = .forceLeftToRight
        across.alignment = .center
        across.spacing = 20

        let stack = UIStackView(arrangedSubviews: [title, note, mark(.up), across, mark(.down)])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 8
        stack.setCustomSpacing(36, after: note)
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -90),
        ])

        for direction: UISwipeGestureRecognizer.Direction in [.left, .right, .up, .down] {
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(swiped(_:)))
            swipe.direction = direction
            view.addGestureRecognizer(swipe)
        }
        showDelay()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        shade.frame = view.bounds
    }

    override var preferredFocusEnvironments: [UIFocusEnvironment] { [middle] }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        endHold()
        onClosed?()
        onClosed = nil
    }

    private func mark(_ side: Side) -> UIView {
        let arrow = UIImageView(
            image: UIImage(
                systemName: side.symbol,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 44, weight: .semibold)))
        arrow.tintColor = .white
        let label = UILabel()
        label.text = words.step.replacingOccurrences(
            of: "{value}",
            with: Self.signed(
                String(Int((abs(side.step) * 1000).rounded())), negative: side.step < 0, zero: false))
        label.font = .systemFont(ofSize: 27, weight: .semibold)
        label.textColor = UIColor(white: 1, alpha: 0.75)
        marks[side] = (arrow, label)
        let outward = side == .up || side == .left
        let stack = UIStackView(arrangedSubviews: outward ? [arrow, label] : [label, arrow])
        stack.semanticContentAttribute = .forceLeftToRight
        stack.axis = side.isAcross ? .horizontal : .vertical
        stack.alignment = .center
        stack.spacing = side.isAcross ? 16 : 6
        return stack
    }

    /// A number with its sign in front, in one piece in both directions.
    private static func signed(_ digits: String, negative: Bool, zero: Bool) -> String {
        "\u{2066}" + (zero ? "" : negative ? "\u{2212}" : "+") + digits + "\u{2069}"
    }

    private func showDelay() {
        let hundredths = Int((delay * 100).rounded())
        valueLabel.text = words.seconds.replacingOccurrences(
            of: "{value}",
            with: Self.signed(
                String(format: "%.2f", Double(abs(hundredths)) / 100), negative: hundredths < 0,
                zero: hundredths == 0))
        valueLabel.textColor = hundredths == 0 ? .white : accent
    }

    private func take(_ side: Side) {
        delay = applyDelay(delay + side.step)
        showDelay()
        guard let mark = marks[side] else { return }
        mark.arrow.tintColor = accent
        mark.label.textColor = accent
        UIView.transition(with: mark.arrow, duration: 0.35, options: [.transitionCrossDissolve, .allowUserInteraction]) {
            mark.arrow.tintColor = .white
        }
        UIView.transition(with: mark.label, duration: 0.35, options: [.transitionCrossDissolve, .allowUserInteraction]) {
            mark.label.textColor = UIColor(white: 1, alpha: 0.75)
        }
    }

    private func reset() {
        delay = applyDelay(0)
        showDelay()
    }

    private func endHold() {
        holdTimer?.invalidate()
        holdTimer = nil
    }

    @objc private func swiped(_ gesture: UISwipeGestureRecognizer) {
        switch gesture.direction {
        case .left: take(.left)
        case .right: take(.right)
        case .up: take(.up)
        case .down: take(.down)
        default: break
        }
    }

    private static func side(of press: UIPress) -> Side? {
        switch press.type {
        case .upArrow: return .up
        case .downArrow: return .down
        case .leftArrow: return .left
        case .rightArrow: return .right
        default: return nil
        }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard let press = presses.first else { return }
        if press.type == .menu {
            dismiss(animated: true)
            return
        }
        if let side = Self.side(of: press) {
            endHold()
            take(side)
            holdTimer = Timer.scheduledTimer(withTimeInterval: Self.holdToRepeat, repeats: false) { [weak self] _ in
                self?.holdTimer = Timer.scheduledTimer(withTimeInterval: Self.repeatEvery, repeats: true) {
                    [weak self] _ in self?.take(side)
                }
            }
            return
        }
        if press.type == .select {
            endHold()
            holdTimer = Timer.scheduledTimer(withTimeInterval: Self.holdToReset, repeats: false) {
                [weak self] _ in self?.reset()
            }
            return
        }
        super.pressesBegan(presses, with: event)
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        endHold()
        guard let press = presses.first, press.type != .select, Self.side(of: press) == nil else { return }
        super.pressesEnded(presses, with: event)
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        endHold()
        super.pressesCancelled(presses, with: event)
    }

    /// The phone's remote page only sends whole taps, so there the middle
    /// button resets at once.
    func handleRemoteNavigation(_ command: String) {
        switch command {
        case "back": dismiss(animated: true)
        case "select": reset()
        case "moveup": take(.up)
        case "movedown": take(.down)
        case "moveleft": take(.left)
        case "moveright": take(.right)
        default: break
        }
    }

    /// Presses only arrive while something on the page holds the focus.
    private final class FocusableView: UIView {
        override var canBecomeFocused: Bool { true }
    }
}
