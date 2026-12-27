import UIKit

final class KeyboardViewController: UIInputViewController {
    private var data: [String: Any] = [:]
    private var isEmoji = false
    private var emojiCategory = 0
    private var symbolPage = 0
    private var recentEmojis: [String] = UserDefaults.standard.stringArray(forKey: "recentEmojis") ?? []
    private var root = UIStackView()
    private var emojiGridStack = UIStackView()
    private var emojiSearchField: UITextField?

    private let emojiGroups: [[String]] = [
        ["😀","😃","😄","😁","😆","😅","😂","🤣","🥲","😊","😇","🙂","🙃","😉","😍","🥰","😘","😋","😎","🤩","🥳","😭","😡","🤔","🤗","🙏","👏","👍","👎","❤️","💔","🔥","✨","🎉","🌹","🌞"],
        ["👋","🤚","🖐️","✋","👌","🤌","✌️","🤞","🤟","🤘","🤙","👈","👉","👆","👇","✊","👊","👏","🙌","🤝","💪"],
        ["🐶","🐱","🐭","🐹","🐰","🦊","🐻","🐼","🐨","🐯","🦁","🐮","🐷","🐸","🐵","🦄","🐔","🦅","🦉","🦋","🐢","🐬"],
        ["🍏","🍎","🍐","🍊","🍋","🍌","🍉","🍇","🍓","🫐","🍒","🍑","🥭","🍍","🥥","🥝","🍅","🥑","🥦","🥕","🌽","🍞","🧀","🍕","🍔","🍟"],
        ["⚽","🏀","🏈","⚾","🎾","🏐","🏉","🥏","🎱","🏓","🏸","🥅","⛳","🏹","🎣","🥊","🥋","🎽","🛹","⛸️","🎿","🏆","🥇","🎮"],
        ["🚗","🚕","🚙","🚌","🚎","🏎️","🚓","🚑","🚒","🚚","🚲","🛴","✈️","🚀","🚁","🚂","🚆","🚢","⛵","🏝️","🏖️","🌋","🗽","🗼"],
        ["⌚","📱","💻","⌨️","🖥️","🖨️","📷","📹","🎧","🎤","📺","🔋","💡","🔦","📚","✏️","🖊️","📎","🔒","🔑","💰","🎁","📦","🧸"],
        ["❤️","🧡","💛","💚","💙","💜","🖤","🤍","🤎","💔","❣️","💕","💞","💓","💗","💖","💘","💝","💟","☮️","✝️","☯️","♻️","⚠️"],
        ["🇺🇸","🇬🇧","🇩🇪","🇫🇷","🇮🇹","🇪🇸","🇨🇦","🇦🇺","🇯🇵","🇮🇶","🇸🇾","🇹🇷","🇦🇲","🇬🇷","🇸🇪","🇳🇴","🇳🇱","🇧🇷","🇮🇳","🇺🇳"]
    ]

    // Standard US number-row shifted symbols, assigned by physical key position.
    private let topRowSecondary = ["1 !", "2 @", "3 #", "4 $", "5 %", "6 ^", "7 &", "8 *", "9 (", "0 )", "- _"]

    override func viewDidLoad() {
        super.viewDidLoad()
        loadLayout()
        build()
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
        ]))

        for (rowIndex, row) in rows.enumerated() {
            let keys = row.enumerated().map { columnIndex, character in
                letterButton(character, row: rowIndex, column: columnIndex)
            }
            root.addArrangedSubview(makeRow(keys))
        }

        let punctuation = button("!?.") { [weak self] in self?.textDocumentProxy.insertText(",") }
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
        // Insert immediately. Delayed double-tap detection swallowed letters when
        // no verified shifted mapping existed in the recovered layout.
        textDocumentProxy.insertText(character)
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
            action()
        }, for: .touchUpInside)
        return key
    }

    @objc private func letterHold(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        showChoices(data["alternatePool"] as? [String] ?? [])
    }

    @objc private func punctuationHold(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        showChoices((data["punctuation"] as? [String] ?? []) + marks)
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
        panel.axis = .vertical
        panel.spacing = 4
        panel.distribution = .fillEqually
        panel.backgroundColor = .secondarySystemBackground
        panel.layer.cornerRadius = 10
        panel.layer.shadowColor = UIColor.black.cgColor
        panel.layer.shadowOpacity = 0.18
        panel.layer.shadowRadius = 8
        panel.layer.shadowOffset = CGSize(width: 0, height: 3)
        panel.isLayoutMarginsRelativeArrangement = true
        panel.layoutMargins = UIEdgeInsets(top: 4, left: 4, bottom: 4, right: 4)
        for start in stride(from: 0, to: choices.count, by: 7) {
            let end = min(start + 7, choices.count)
            let row = makeRow(Array(choices[start..<end]).map { choice in
                button(choice) { [weak self, weak panel] in
                    self?.textDocumentProxy.insertText(choice)
                    panel?.removeFromSuperview()
                }
            })
            panel.addArrangedSubview(row)
        }
        panel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(panel)
        view.bringSubviewToFront(panel)
        let rowCount = (choices.count + 6) / 7
        NSLayoutConstraint.activate([
            panel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            panel.topAnchor.constraint(equalTo: root.topAnchor, constant: 2),
            panel.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -8),
            panel.heightAnchor.constraint(equalToConstant: CGFloat(rowCount * 42 + 8))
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

    private func insertEmoji(_ emoji: String) {
        textDocumentProxy.insertText(emoji)
        recentEmojis.removeAll { $0 == emoji }
        recentEmojis.insert(emoji, at: 0)
        recentEmojis = Array(recentEmojis.prefix(30))
        UserDefaults.standard.set(recentEmojis, forKey: "recentEmojis")
    }

    @objc private func emojiHold(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began,
              let key = gesture.view as? UIButton,
              let emoji = key.accessibilityLabel else { return }
        let skinToneBases = ["👋", "👍", "👎", "👏", "🙏", "💪", "🤝", "✋", "👌", "✌️", "🤞", "🤟", "🤘", "🤙", "👈", "👉", "👆", "👇", "✊", "👊"]
        guard skinToneBases.contains(emoji) else { return }
        showChoices([emoji, emoji + "🏻", emoji + "🏼", emoji + "🏽", emoji + "🏾", emoji + "🏿"])
    }

    private func emojiBoard() {
        let search = UITextField()
        search.placeholder = "Search Emoji"
        search.font = .systemFont(ofSize: 15)
        search.autocorrectionType = .no
        search.autocapitalizationType = .none
        search.returnKeyType = .search
        search.clearButtonMode = .whileEditing
        search.backgroundColor = .secondarySystemBackground
        search.layer.cornerRadius = 8
        search.borderStyle = .roundedRect
        search.addTarget(self, action: #selector(emojiSearchChanged(_:)), for: .editingChanged)
        emojiSearchField = search
        root.addArrangedSubview(search)

        root.addArrangedSubview(makeRow([
            button("ABC") { [weak self] in self?.isEmoji = false; self?.build() },
            button("◷") { [weak self] in self?.emojiSearchField?.text = ""; self?.emojiCategory = 0; self?.populateEmojiGrid() },
            button("☺") { [weak self] in self?.emojiSearchField?.text = ""; self?.emojiCategory = 1; self?.populateEmojiGrid() },
            button("🐾") { [weak self] in self?.emojiSearchField?.text = ""; self?.emojiCategory = 2; self?.populateEmojiGrid() },
            button("🍎") { [weak self] in self?.emojiSearchField?.text = ""; self?.emojiCategory = 3; self?.populateEmojiGrid() },
            button("⚽") { [weak self] in self?.emojiSearchField?.text = ""; self?.emojiCategory = 4; self?.populateEmojiGrid() },
            button("🚗") { [weak self] in self?.emojiSearchField?.text = ""; self?.emojiCategory = 5; self?.populateEmojiGrid() },
            button("💡") { [weak self] in self?.emojiSearchField?.text = ""; self?.emojiCategory = 6; self?.populateEmojiGrid() },
            button("♡") { [weak self] in self?.emojiSearchField?.text = ""; self?.emojiCategory = 7; self?.populateEmojiGrid() },
            button("⚑") { [weak self] in self?.emojiSearchField?.text = ""; self?.emojiCategory = 8; self?.populateEmojiGrid() }
        ]))

        emojiGridStack = UIStackView()
        emojiGridStack.axis = .vertical
        emojiGridStack.spacing = 4
        emojiGridStack.distribution = .fillEqually
        root.addArrangedSubview(emojiGridStack)
        populateEmojiGrid()

        root.addArrangedSubview(makeRow([
            button("🌐") { [weak self] in self?.advanceToNextInputMode() },
            button("space") { [weak self] in self?.textDocumentProxy.insertText(" ") },
            button("⌫") { [weak self] in self?.textDocumentProxy.deleteBackward() },
            button("return") { [weak self] in self?.textDocumentProxy.insertText("\n") }
        ]))
    }

    @objc private func emojiSearchChanged(_ sender: UITextField) {
        populateEmojiGrid()
    }

    private func populateEmojiGrid() {
        emojiGridStack.arrangedSubviews.forEach { row in
            emojiGridStack.removeArrangedSubview(row)
            row.removeFromSuperview()
        }

        let query = (emojiSearchField?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let selected: [String]
        if !query.isEmpty {
            let all = Array(Set(emojiGroups.flatMap { $0 }))
            selected = all.filter { emoji in
                emoji.localizedCaseInsensitiveContains(query) ||
                emojiSearchTerms[emoji, default: ""].localizedCaseInsensitiveContains(query)
            }.sorted()
        } else if emojiCategory == 0 && !recentEmojis.isEmpty {
            selected = recentEmojis
        } else {
            selected = emojiGroups[min(max(0, emojiCategory == 0 ? 0 : emojiCategory - 1), emojiGroups.count - 1)]
        }

        for row in 0..<4 {
            let start = row * 9
            let end = min(start + 9, selected.count)
            var keys: [UIView] = []
            if start < end {
                keys.append(contentsOf: selected[start..<end].map { emoji in
                    let key = button(emoji) { [weak self] in self?.insertEmoji(emoji) }
                    key.accessibilityLabel = emoji
                    let hold = UILongPressGestureRecognizer(target: self, action: #selector(emojiHold(_:)))
                    key.addGestureRecognizer(hold)
                    return key
                })
            }
            while keys.count < 9 {
                let blank = button("", action: {})
                blank.isEnabled = false
                keys.append(blank)
            }
            emojiGridStack.addArrangedSubview(makeRow(keys))
        }
    }

    private var emojiSearchTerms: [String: String] {
        [
            "😀":"grinning face smile happy", "😃":"smile happy", "😄":"smile happy", "😁":"grin",
            "😆":"laugh", "😅":"sweat smile", "😂":"joy laugh tears", "🤣":"rofl laugh",
            "🥲":"smile tear", "😊":"blush smile", "😉":"wink", "😍":"heart eyes love",
            "🥰":"smiling hearts love", "😘":"kiss", "😋":"yum", "😎":"sunglasses cool",
            "🤩":"star struck excited", "🥳":"party celebrate", "😭":"cry sad tears",
            "😡":"angry mad", "🤔":"think thinking", "🙏":"pray please thanks hands",
            "👏":"clap applause", "👍":"thumbs up like yes", "👎":"thumbs down dislike no",
            "❤️":"heart love red", "💔":"broken heart", "🔥":"fire hot", "✨":"sparkles",
            "🎉":"party popper celebration", "🌹":"rose flower", "🐶":"dog puppy", "🐱":"cat",
            "🐭":"mouse", "🐰":"rabbit bunny", "🦊":"fox", "🐻":"bear", "🐼":"panda",
            "🐨":"koala", "🐯":"tiger", "🦁":"lion", "🐮":"cow", "🐷":"pig",
            "🐸":"frog", "🐵":"monkey", "🦄":"unicorn", "🐔":"chicken", "🦅":"eagle",
            "🦉":"owl", "🦋":"butterfly", "🐢":"turtle", "🐬":"dolphin",
            "🍎":"apple fruit", "🍊":"orange fruit", "🍋":"lemon", "🍌":"banana",
            "🍉":"watermelon", "🍇":"grapes", "🍓":"strawberry", "🍒":"cherry",
            "🍑":"peach", "🍍":"pineapple", "🥑":"avocado", "🥕":"carrot",
            "🍕":"pizza", "🍔":"burger hamburger", "🍟":"fries", "⚽":"soccer football",
            "🏀":"basketball", "🎾":"tennis", "🏆":"trophy winner", "🎮":"video game",
            "🚗":"car automobile", "🚕":"taxi", "🚌":"bus", "🚲":"bicycle bike",
            "✈️":"airplane plane", "🚀":"rocket space", "🚂":"train", "🚢":"ship boat",
            "📱":"phone mobile", "💻":"laptop computer", "⌨️":"keyboard", "📷":"camera",
            "🎧":"headphones", "💡":"light bulb idea", "📚":"books", "✏️":"pencil",
            "🔒":"lock", "🔑":"key", "🎁":"gift present",
            "🇺🇸":"flag united states america", "🇬🇧":"flag united kingdom britain",
            "🇩🇪":"flag germany", "🇫🇷":"flag france", "🇮🇹":"flag italy",
            "🇪🇸":"flag spain", "🇨🇦":"flag canada", "🇦🇺":"flag australia",
            "🇯🇵":"flag japan", "🇮🇶":"flag iraq", "🇸🇾":"flag syria",
            "🇹🇷":"flag turkey", "🇦🇲":"flag armenia"
        ]
    }
}
