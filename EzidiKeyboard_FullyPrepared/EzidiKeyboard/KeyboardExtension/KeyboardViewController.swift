import UIKit

final class KeyboardViewController: UIInputViewController {
    private var data: [String: Any] = [:]
    private var isEmoji = false
    private var emojiCategory = 0
    private var symbolPage = 0
    private var root = UIStackView()
    private var pendingLetter: DispatchWorkItem?
    private var pendingLetterCharacter: String?
    private var pendingLetterIndex: (row: Int, column: Int)?

    private let emojiGroups: [[String]] = [
        ["😀","😃","😄","😁","😆","😅","😂","🤣","🥲","😊","😇","🙂","🙃","😉","😍","🥰","😘","😋","😎","🤩","🥳","😭","😡","🤔","🤗","🙏","👏","👍","👎","❤️","💔","🔥","✨","🎉","🌹","🌞"],
        ["👋","🤚","🖐️","✋","👌","🤌","✌️","🤞","🤟","🤘","🤙","👈","👉","👆","👇","✊","👊","👏","🙌","🤝","💪"],
        ["🐶","🐱","🐭","🐹","🐰","🦊","🐻","🐼","🐨","🐯","🦁","🐮","🐷","🐸","🐵","🦄","🐔","🦅","🦉","🦋","🐢","🐬"],
        ["🍏","🍎","🍐","🍊","🍋","🍌","🍉","🍇","🍓","🫐","🍒","🍑","🥭","🍍","🥥","🥝","🍅","🥑","🥦","🥕","🌽","🍞","🧀","🍕","🍔","🍟"]
    ]

    // Standard US number-row shifted symbols, assigned by physical key position.
    private let topRowSecondary = ["1 !", "2 @", "3 #", "4 $", "5 %", "6 ^", "7 &", "8 *", "9 (", "0 )", "- _"]

    override func viewDidLoad() {
        super.viewDidLoad()
        loadLayout()
        build()
    }

    override func viewWillDisappear(_ animated: Bool) {
        flushPendingLetter()
        super.viewWillDisappear(animated)
    }

    private func loadLayout() {
        guard let url = Bundle.main.url(forResource: "default-layout", withExtension: "json"),
              let bytes = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any] else { return }
        data = object
    }

    private var rows: [[String]] { data["baseRows"] as? [[String]] ?? [] }
    private var shiftedRows: [[String]] { data["shiftedRows"] as? [[String]] ?? [] }
    private var marks: [String] { data["marks"] as? [String] ?? ["𐺫", "𐺬", "𐺭"] }

    private func build() {
        view.subviews.forEach { $0.removeFromSuperview() }
        root = UIStackView()
        root.axis = .vertical
        root.spacing = 6
        root.distribution = .fillEqually
        root.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 4),
            root.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -4),
            root.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            root.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -6)
        ])

        if isEmoji {
            emojiBoard()
        } else if symbolPage > 0 {
            symbolsBoard()
        } else {
            letterBoard()
        }
    }

    private func letterBoard() {
        root.addArrangedSubview(makeRow([
            button("123") { [weak self] in self?.symbolPage = 1; self?.build() },
            button("🌐") { [weak self] in self?.advanceToNextInputMode() },
            button("😊") { [weak self] in self?.isEmoji = true; self?.build() },
            button("◌") { [weak self] in self?.showChoices(self?.marks ?? []) }
        ]))

        for (rowIndex, row) in rows.enumerated() {
            let keys = row.enumerated().map { columnIndex, character in
                letterButton(character, row: rowIndex, column: columnIndex)
            }
            root.addArrangedSubview(makeRow(keys))
        }

        let punctuation = button("!?.,") { [weak self] in self?.textDocumentProxy.insertText(",") }
        let punctuationHold = UILongPressGestureRecognizer(target: self, action: #selector(punctuationHold(_:)))
        punctuation.addGestureRecognizer(punctuationHold)

        let space = button("space") { [weak self] in
            guard let self else { return }
            if (self.textDocumentProxy.documentContextBeforeInput ?? "").hasSuffix(",") {
                self.textDocumentProxy.deleteBackward()
                self.textDocumentProxy.insertText(". ")
            } else {
                self.textDocumentProxy.insertText(" ")
            }
        }
        let delete = button("⌫") { [weak self] in self?.textDocumentProxy.deleteBackward() }
        let deleteHold = UILongPressGestureRecognizer(target: self, action: #selector(deleteHold(_:)))
        delete.addGestureRecognizer(deleteHold)

        root.addArrangedSubview(makeRow([
            button("123") { [weak self] in self?.symbolPage = 1; self?.build() },
            button("😊") { [weak self] in self?.isEmoji = true; self?.build() },
            punctuation,
            button("◌") { [weak self] in self?.showChoices(self?.marks ?? []) },
            space,
            delete,
            button("return") { [weak self] in self?.textDocumentProxy.insertText("\n") }
        ]))
    }

    private func letterButton(_ character: String, row: Int, column: Int) -> UIButton {
        let secondary = row == 0 && column < topRowSecondary.count ? topRowSecondary[column] : nil
        let key = button(character, secondary: secondary, flushPending: false) { [weak self] in
            self?.handleLetterTap(character, row: row, column: column)
        }
        key.accessibilityLabel = character
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(letterHold(_:)))
        key.addGestureRecognizer(hold)
        return key
    }

    private func handleLetterTap(_ character: String, row: Int, column: Int) {
        if pendingLetterCharacter == character,
           pendingLetterIndex?.row == row,
           pendingLetterIndex?.column == column,
           pendingLetter != nil {
            pendingLetter?.cancel()
            pendingLetter = nil
            pendingLetterCharacter = nil
            pendingLetterIndex = nil
            // Use only an explicitly supplied mapping. Empty entries stay unassigned.
            if row < shiftedRows.count, column < shiftedRows[row].count {
                let shifted = shiftedRows[row][column]
                if !shifted.isEmpty { textDocumentProxy.insertText(shifted) }
            }
            return
        }

        flushPendingLetter()
        pendingLetterCharacter = character
        pendingLetterIndex = (row, column)
        let work = DispatchWorkItem { [weak self] in
            guard let self, let pending = self.pendingLetterCharacter else { return }
            self.textDocumentProxy.insertText(pending)
            self.pendingLetter = nil
            self.pendingLetterCharacter = nil
            self.pendingLetterIndex = nil
        }
        pendingLetter = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: work)
    }

    private func flushPendingLetter() {
        guard let character = pendingLetterCharacter else { return }
        pendingLetter?.cancel()
        textDocumentProxy.insertText(character)
        pendingLetter = nil
        pendingLetterCharacter = nil
        pendingLetterIndex = nil
    }

    private func makeRow(_ items: [UIView]) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: items)
        stack.axis = .horizontal
        stack.spacing = 4
        stack.distribution = .fillEqually
        return stack
    }

    private func button(_ title: String, secondary: String? = nil, flushPending: Bool = true, action: @escaping () -> Void) -> UIButton {
        let key = UIButton(type: .system)
        key.setTitle(title, for: .normal)
        key.titleLabel?.font = .systemFont(ofSize: 20)
        key.setTitleColor(.label, for: .normal)
        key.backgroundColor = .white
        key.layer.cornerRadius = 5
        if let secondary {
            let label = UILabel()
            label.text = secondary
            label.font = .systemFont(ofSize: 8, weight: .medium)
            label.textColor = .secondaryLabel
            label.translatesAutoresizingMaskIntoConstraints = false
            key.addSubview(label)
            NSLayoutConstraint.activate([
                label.topAnchor.constraint(equalTo: key.topAnchor, constant: 2),
                label.trailingAnchor.constraint(equalTo: key.trailingAnchor, constant: -3)
            ])
        }
        key.addAction(UIAction { [weak self] _ in
            if flushPending { self?.flushPendingLetter() }
            action()
        }, for: .touchUpInside)
        return key
    }

    @objc private func letterHold(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        pendingLetter?.cancel()
        pendingLetter = nil
        pendingLetterCharacter = nil
        pendingLetterIndex = nil
        showChoices(data["alternatePool"] as? [String] ?? [])
    }

    @objc private func punctuationHold(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        showChoices(data["punctuation"] as? [String] ?? [])
    }

    @objc private func deleteHold(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        for _ in 0..<12 { textDocumentProxy.deleteBackward() }
    }

    private func showChoices(_ choices: [String]) {
        view.subviews.filter { $0.accessibilityIdentifier == "choicePanel" }.forEach { $0.removeFromSuperview() }
        guard !choices.isEmpty else { return }
        let panel = UIStackView()
        panel.accessibilityIdentifier = "choicePanel"
        panel.axis = .horizontal
        panel.spacing = 4
        panel.distribution = .fillEqually
        panel.backgroundColor = .secondarySystemBackground
        for choice in choices {
            let key = button(choice) { [weak self, weak panel] in
                self?.textDocumentProxy.insertText(choice)
                panel?.removeFromSuperview()
            }
            panel.addArrangedSubview(key)
        }
        panel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panel)
        NSLayoutConstraint.activate([
            panel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            panel.bottomAnchor.constraint(equalTo: root.topAnchor, constant: -3),
            panel.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -8),
            panel.heightAnchor.constraint(equalToConstant: 42)
        ])
    }

    private func symbolsBoard() {
        let pages: [[[String]]] = [
            [["1","2","3","4","5","6","7","8","9","0"],
             ["@","#","$","%","&","-","+","(",")","/"],
             ["*","\"","'",":",";","!","?","=","_"],
             ["ABC","#+=","🌐","😊","space","⌫","return"]],
            [["~","`","|","•","√","π","÷","×","¶","∆"],
             ["£","¢","€","¥","^","°","=","{","}","\\"],
             ["%","©","®","™","✓","[","]","<",">"],
             ["ABC","123","🌐","😊","space","⌫","return"]]
        ]
        let page = pages[min(max(symbolPage - 1, 0), pages.count - 1)]
        for line in page {
            root.addArrangedSubview(makeRow(line.map { item in
                button(item) { [weak self] in
                    guard let self else { return }
                    switch item {
                    case "ABC": self.symbolPage = 0; self.build()
                    case "123": self.symbolPage = 1; self.build()
                    case "#+=": self.symbolPage = 2; self.build()
                    case "🌐": self.advanceToNextInputMode()
                    case "😊": self.isEmoji = true; self.build()
                    case "space": self.textDocumentProxy.insertText(" ")
                    case "⌫": self.textDocumentProxy.deleteBackward()
                    case "return": self.textDocumentProxy.insertText("\n")
                    default: self.textDocumentProxy.insertText(item)
                    }
                }
            }))
        }
    }

    private func emojiBoard() {
        root.addArrangedSubview(makeRow([
            button("ABC") { [weak self] in self?.isEmoji = false; self?.build() },
            button("◷") { [weak self] in self?.emojiCategory = 0; self?.build() },
            button("☺") { [weak self] in self?.emojiCategory = 0; self?.build() },
            button("✋") { [weak self] in self?.emojiCategory = 1; self?.build() },
            button("🐾") { [weak self] in self?.emojiCategory = 2; self?.build() },
            button("🍎") { [weak self] in self?.emojiCategory = 3; self?.build() }
        ]))

        let selected = emojiGroups[min(max(0, emojiCategory), emojiGroups.count - 1)]
        for row in 0..<4 {
            let start = row * 9
            let end = min(start + 9, selected.count)
            var keys: [UIView] = []
            if start < end {
                keys.append(contentsOf: selected[start..<end].map { emoji in
                    button(emoji) { [weak self] in self?.textDocumentProxy.insertText(emoji) }
                })
            }
            while keys.count < 9 {
                let blank = button("", action: {})
                blank.isEnabled = false
                keys.append(blank)
            }
            root.addArrangedSubview(makeRow(keys))
        }

        root.addArrangedSubview(makeRow([
            button("🌐") { [weak self] in self?.advanceToNextInputMode() },
            button("space") { [weak self] in self?.textDocumentProxy.insertText(" ") },
            button("⌫") { [weak self] in self?.textDocumentProxy.deleteBackward() },
            button("return") { [weak self] in self?.textDocumentProxy.insertText("\n") }
        ]))
    }
}
