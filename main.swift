import AppKit

var promptText: String? = nil
var listLines: Int? = nil
var isAtBottom = false
var caseInsensitive = false
var monitorIndex: Int? = nil

let args = CommandLine.arguments

if args.contains("-v") {
    print("true-dmenu 0.1")
    exit(0)
}
if let pIndex = args.firstIndex(of: "-p"), pIndex + 1 < args.count {
    promptText = args[pIndex + 1]
}
if let lIndex = args.firstIndex(of: "-l"), lIndex + 1 < args.count,
   let lines = Int(args[lIndex + 1])
{
    listLines = lines
}
if args.contains("-b") {
    isAtBottom = true
}
if args.contains("-i") {
    caseInsensitive = true
}
if let mIndex = args.firstIndex(of: "-m"), mIndex + 1 < args.count,
   let m = Int(args[mIndex + 1])
{
    monitorIndex = m
}

class BorderlessWindow: NSWindow {
    override var canBecomeKey: Bool { return true }
    override var canBecomeMain: Bool { return true }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)

let screens = NSScreen.screens
var activeScreen = NSScreen.main ?? screens.first!

if let mIndex = monitorIndex, mIndex >= 0, mIndex < screens.count {
    activeScreen = screens[mIndex]
}

let screenFrame = activeScreen.frame
let dynamicMenuBarHeight = screenFrame.maxY - activeScreen.visibleFrame.maxY
let windowHeight: CGFloat = dynamicMenuBarHeight

let initialY = isAtBottom ? screenFrame.minY : screenFrame.maxY - windowHeight

let window = BorderlessWindow(
    contentRect: NSRect(
        x: screenFrame.minX,
        y: initialY,
        width: screenFrame.width,
        height: windowHeight
    ),
    styleMask: [.borderless],
    backing: .buffered,
    defer: false
)

window.level = .statusBar
window.isOpaque = false
window.backgroundColor = .clear

let visualEffectView = NSVisualEffectView()
visualEffectView.material = .popover
visualEffectView.blendingMode = .behindWindow
visualEffectView.state = .active
window.contentView = visualEffectView

var notchRect: NSRect? = nil
if #available(macOS 12.0, *) {
    if let leftArea = activeScreen.auxiliaryTopLeftArea, let rightArea = activeScreen.auxiliaryTopRightArea {
        let notchX = leftArea.width - 12
        let notchWidth = screenFrame.width - leftArea.width - rightArea.width + 24
        notchRect = NSRect(x: notchX, y: 0, width: notchWidth, height: windowHeight)
    }
}

class MenuLayoutView: NSView {
    var spacing: CGFloat = 8
    var notch: NSRect?
    var listLines: Int?

    var topRowHeight: CGFloat = 0
    var listItemHeight: CGFloat = 0

    override func layout() {
        super.layout()
        var currentX: CGFloat = 16
        var listY: CGFloat = bounds.height - topRowHeight - listItemHeight

        for view in subviews {
            let isInput = view is NSTextField && !(view.className.contains("NSBox"))

            if listLines != nil, !isInput {
                view.frame = NSRect(
                    x: 16, y: listY, width: bounds.width - 32, height: listItemHeight)
                listY -= listItemHeight
            } else {
                let width = isInput ? 250 : view.fittingSize.width
                let height = isInput ? 22 : view.fittingSize.height

                if let notch = notch {
                    let expectedMaxX = currentX + width
                    if expectedMaxX > notch.minX && currentX < notch.maxX {
                        currentX = notch.maxX + spacing
                    }
                }

                let viewY = bounds.height - topRowHeight + (topRowHeight - height) / 2
                view.frame = NSRect(x: currentX, y: viewY, width: width, height: height)
                currentX += width + spacing
            }
        }
    }
}

let containerView = MenuLayoutView()
containerView.notch = notchRect
containerView.listLines = listLines
containerView.topRowHeight = dynamicMenuBarHeight
containerView.listItemHeight = 24
containerView.translatesAutoresizingMaskIntoConstraints = false
visualEffectView.addSubview(containerView)

NSLayoutConstraint.activate([
    containerView.leadingAnchor.constraint(equalTo: visualEffectView.leadingAnchor),
    containerView.trailingAnchor.constraint(equalTo: visualEffectView.trailingAnchor),
    containerView.topAnchor.constraint(equalTo: visualEffectView.topAnchor),
    containerView.bottomAnchor.constraint(equalTo: visualEffectView.bottomAnchor),
])

let textField = NSTextField()
textField.isBordered = false
textField.backgroundColor = .clear
textField.focusRingType = .none

if let text = promptText {
    let placeholderAttributes: [NSAttributedString.Key: Any] = [
        .foregroundColor: NSColor.secondaryLabelColor,
        .font: NSFont.systemFont(ofSize: 14),
    ]
    textField.placeholderAttributedString = NSAttributedString(
        string: text,
        attributes: placeholderAttributes
    )
}

textField.font = .systemFont(ofSize: 14)
textField.textColor = .labelColor
containerView.addSubview(textField)

var pipedOptions = ""
if isatty(STDIN_FILENO) == 0 {
    let inputData = FileHandle.standardInput.readDataToEndOfFile()
    if let string = String(data: inputData, encoding: .utf8) {
        pipedOptions = string.trimmingCharacters(in: .newlines)
    }
}
let optionsArray = pipedOptions.split(whereSeparator: \.isNewline).map(String.init)

class MenuState: NSObject, NSTextFieldDelegate {
    var allOptions: [String] = []
    var filteredOptions: [String] = []

    var selectedIndex = 0
    var visibleStartIndex = 0
    var listLines: Int?

    weak var container: MenuLayoutView?

    func setup(with options: [String], listLines: Int?, container: MenuLayoutView) {
        self.allOptions = options
        self.filteredOptions = options
        self.listLines = listLines
        self.container = container
        renderOptions()
    }

    func controlTextDidChange(_ obj: Notification) {
        guard let textField = obj.object as? NSTextField else { return }
        let rawQuery = textField.stringValue

        if rawQuery.isEmpty {
            filteredOptions = allOptions
        } else {
            if caseInsensitive {
                let lowerQuery = rawQuery.lowercased()
                filteredOptions = allOptions.filter { $0.lowercased().contains(lowerQuery) }
            } else {
                filteredOptions = allOptions.filter { $0.contains(rawQuery) }
            }
        }

        selectedIndex = 0
        visibleStartIndex = 0
        renderOptions()
    }

    func moveSelection(by offset: Int) {
        guard !filteredOptions.isEmpty else { return }

        selectedIndex += offset

        if selectedIndex < 0 {
            selectedIndex = 0
        } else if selectedIndex >= filteredOptions.count {
            selectedIndex = filteredOptions.count - 1
        }

        if let maxLines = listLines {
            if selectedIndex < visibleStartIndex {
                visibleStartIndex = selectedIndex
            } else if selectedIndex >= visibleStartIndex + maxLines {
                visibleStartIndex = selectedIndex - maxLines + 1
            }
        }

        renderOptions()
    }

    private func renderOptions() {
        guard let container = container else { return }

        for view in container.subviews {
            if view is NSBox {
                view.removeFromSuperview()
            }
        }

        var itemsToRender: [(Int, String)] = []
        if let maxLines = listLines, !filteredOptions.isEmpty {
            let end = min(visibleStartIndex + maxLines, filteredOptions.count)
            for i in visibleStartIndex..<end {
                itemsToRender.append((i, filteredOptions[i]))
            }
        } else {
            for (i, opt) in filteredOptions.enumerated() {
                itemsToRender.append((i, opt))
            }
        }

        for (originalIndex, optionText) in itemsToRender {
            let optionView = createOptionView(
                text: optionText, isSelected: originalIndex == selectedIndex)
            container.addSubview(optionView)
        }

        if let maxLines = listLines, let window = container.window {
            let itemsToShow = min(maxLines, filteredOptions.count)
            let bottomPadding: CGFloat = itemsToShow > 0 ? 8 : 0
            let newHeight =
                container.topRowHeight + (CGFloat(itemsToShow) * container.listItemHeight)
                + bottomPadding

            if window.frame.height != newHeight {
                let screenRect = window.screen?.frame ?? NSScreen.main!.frame
                let newY = isAtBottom ? screenRect.minY : screenRect.maxY - newHeight
                
                let newRect = NSRect(
                    x: window.frame.minX,
                    y: newY,
                    width: window.frame.width,
                    height: newHeight
                )
                window.setFrame(newRect, display: true)
            }
        }

        container.needsLayout = true
    }

    private func createOptionView(text: String, isSelected: Bool) -> NSView {
        let box = NSBox()
        box.boxType = .custom
        box.borderWidth = 0
        box.cornerRadius = 4
        box.fillColor = isSelected ? NSColor.controlAccentColor : NSColor.clear

        let label = NSTextField(labelWithString: text)
        label.isBordered = false
        label.isEditable = false
        label.isSelectable = false
        label.backgroundColor = .clear
        label.font = .systemFont(ofSize: 14, weight: isSelected ? .medium : .regular)
        label.textColor = isSelected ? .white : .labelColor
        label.translatesAutoresizingMaskIntoConstraints = false

        box.addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -8),
            label.centerYAnchor.constraint(equalTo: box.centerYAnchor),
            box.heightAnchor.constraint(greaterThanOrEqualTo: label.heightAnchor, constant: 6),
        ])

        return box
    }
}

let menuState = MenuState()
textField.delegate = menuState
menuState.setup(with: optionsArray, listLines: listLines, container: containerView)

NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
    let isControl = event.modifierFlags.contains(.control)

    if event.keyCode == 53 {  // Escape
        app.terminate(nil)
        return nil
    } else if event.keyCode == 36 {  // Enter
        if !menuState.filteredOptions.isEmpty {
            print(menuState.filteredOptions[menuState.selectedIndex])
        } else {
            print(textField.stringValue)
        }
        app.terminate(nil)
        return nil
    } else if (isControl && event.keyCode == 45) || event.keyCode == 125 {
        // Ctrl+N OR Down Arrow -> Next item
        menuState.moveSelection(by: 1)
        return nil
    } else if (isControl && event.keyCode == 35) || event.keyCode == 126 {
        // Ctrl+P OR Up Arrow -> Previous item
        menuState.moveSelection(by: -1)
        return nil
    } else if event.keyCode == 124 {  // Right Arrow
        if let editor = window.firstResponder as? NSTextView,
            editor.selectedRange().location == editor.string.count
        {
            menuState.moveSelection(by: 1)
            return nil
        }
    } else if event.keyCode == 123 {  // Left Arrow
        if let editor = window.firstResponder as? NSTextView,
            editor.selectedRange().location == 0
        {
            menuState.moveSelection(by: -1)
            return nil
        }
    }

    return event
}

window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(textField)

app.activate(ignoringOtherApps: true)
app.run()
