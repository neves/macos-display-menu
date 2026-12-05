import AppKit
import Combine

@MainActor
final class DisplayMenuViewController: NSViewController {
    private let displayManager: DisplayManager
    private var openOnHover: Bool
    private var openAtLogin: Bool
    private let onToggleOpenOnHover: (Bool) -> Void
    private let onToggleOpenAtLogin: (Bool) -> Void
    private let onSelectPreset: (DisplayPreset) -> Void
    private let onQuit: () -> Void

    private var cancellables = Set<AnyCancellable>()

    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let headerIconView = NSImageView()
    private let presetsStack = NSStackView()
    private let errorLabel = NSTextField(labelWithString: "")
    private let hoverSwitch = NSSwitch()
    private let loginSwitch = NSSwitch()

    init(
        displayManager: DisplayManager,
        openOnHover: Bool,
        openAtLogin: Bool,
        onToggleOpenOnHover: @escaping (Bool) -> Void,
        onToggleOpenAtLogin: @escaping (Bool) -> Void,
        onSelectPreset: @escaping (DisplayPreset) -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.displayManager = displayManager
        self.openOnHover = openOnHover
        self.openAtLogin = openAtLogin
        self.onToggleOpenOnHover = onToggleOpenOnHover
        self.onToggleOpenAtLogin = onToggleOpenAtLogin
        self.onSelectPreset = onSelectPreset
        self.onQuit = onQuit
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 276, height: 280))
        view = root

        let mainStack = NSStackView()
        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 10
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(mainStack)

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: root.topAnchor, constant: 12),
            mainStack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            mainStack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            mainStack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -12)
        ])

        // Presets container (shown first)
        presetsStack.orientation = .vertical
        presetsStack.alignment = .leading
        presetsStack.spacing = 4
        presetsStack.translatesAutoresizingMaskIntoConstraints = false
        mainStack.addArrangedSubview(presetsStack)
        presetsStack.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true

        // Error label
        errorLabel.font = .systemFont(ofSize: 11)
        errorLabel.textColor = .systemRed
        errorLabel.maximumNumberOfLines = 0
        errorLabel.isHidden = true
        mainStack.addArrangedSubview(errorLabel)

        let topDivider = makeDivider()
        mainStack.addArrangedSubview(topDivider)
        topDivider.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true

        // Current display info
        let headerStack = NSStackView()
        headerStack.orientation = .horizontal
        headerStack.alignment = .centerY
        headerStack.spacing = 8

        headerIconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        headerIconView.contentTintColor = .secondaryLabelColor
        headerIconView.setContentHuggingPriority(.required, for: .horizontal)

        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail

        subtitleLabel.font = .systemFont(ofSize: 11)
        subtitleLabel.textColor = .secondaryLabelColor

        let headerTextStack = NSStackView(views: [titleLabel, subtitleLabel])
        headerTextStack.orientation = .vertical
        headerTextStack.alignment = .leading
        headerTextStack.spacing = 1

        headerStack.addArrangedSubview(headerIconView)
        headerStack.addArrangedSubview(headerTextStack)

        let headerContainer = NSView()
        headerContainer.translatesAutoresizingMaskIntoConstraints = false
        headerStack.translatesAutoresizingMaskIntoConstraints = false
        headerContainer.addSubview(headerStack)
        NSLayoutConstraint.activate([
            headerStack.topAnchor.constraint(equalTo: headerContainer.topAnchor),
            headerStack.bottomAnchor.constraint(equalTo: headerContainer.bottomAnchor),
            headerStack.leadingAnchor.constraint(equalTo: headerContainer.leadingAnchor, constant: 8),
            headerStack.trailingAnchor.constraint(lessThanOrEqualTo: headerContainer.trailingAnchor, constant: -8)
        ])
        mainStack.addArrangedSubview(headerContainer)
        headerContainer.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true

        let bottomDivider = makeDivider()
        mainStack.addArrangedSubview(bottomDivider)
        bottomDivider.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true

        // Toggles
        hoverSwitch.controlSize = .small
        hoverSwitch.focusRingType = .none
        hoverSwitch.state = openOnHover ? .on : .off
        hoverSwitch.target = self
        hoverSwitch.action = #selector(hoverSwitchChanged(_:))

        loginSwitch.controlSize = .small
        loginSwitch.focusRingType = .none
        loginSwitch.state = openAtLogin ? .on : .off
        loginSwitch.target = self
        loginSwitch.action = #selector(loginSwitchChanged(_:))

        let hoverRow = makeToggleRow(title: "Open on hover", control: hoverSwitch)
        let loginRow = makeToggleRow(title: "Open at login", control: loginSwitch)

        let togglesStack = NSStackView(views: [hoverRow, loginRow])
        togglesStack.orientation = .vertical
        togglesStack.alignment = .leading
        togglesStack.spacing = 6
        togglesStack.translatesAutoresizingMaskIntoConstraints = false
        mainStack.addArrangedSubview(togglesStack)
        togglesStack.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true
        hoverRow.widthAnchor.constraint(equalTo: togglesStack.widthAnchor).isActive = true
        loginRow.widthAnchor.constraint(equalTo: togglesStack.widthAnchor).isActive = true

        let quitDivider = makeDivider()
        mainStack.addArrangedSubview(quitDivider)
        quitDivider.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true

        // Quit (last item)
        let quitRow = ActionRowView(title: "Quit Display Menu") { [weak self] in
            self?.onQuit()
        }
        mainStack.addArrangedSubview(quitRow)
        quitRow.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        bindDisplayManager()
        reloadUI()
    }

    func setOpenOnHover(_ enabled: Bool) {
        openOnHover = enabled
        hoverSwitch.state = enabled ? .on : .off
    }

    func setOpenAtLogin(_ enabled: Bool) {
        openAtLogin = enabled
        loginSwitch.state = enabled ? .on : .off
    }

    private func bindDisplayManager() {
        displayManager.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.reloadUI()
                }
            }
            .store(in: &cancellables)
    }

    func reloadUI() {
        let symbolName = displayManager.isBuiltinDisplay ? "laptopcomputer" : "display"
        headerIconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        titleLabel.stringValue = displayManager.displayName

        if let current = displayManager.currentResolutionID?.replacingOccurrences(of: "x", with: " × ") {
            subtitleLabel.stringValue = "Current: \(current)"
            subtitleLabel.isHidden = false
        } else {
            subtitleLabel.isHidden = true
        }

        for arranged in presetsStack.arrangedSubviews {
            presetsStack.removeArrangedSubview(arranged)
            arranged.removeFromSuperview()
        }

        let presets = displayManager.presets
        if presets.isEmpty {
            let emptyLabel = NSTextField(labelWithString: "No scaled display sizes found.")
            emptyLabel.font = .systemFont(ofSize: 12)
            emptyLabel.textColor = .secondaryLabelColor
            presetsStack.addArrangedSubview(emptyLabel)
        } else {
            for preset in presets {
                let isSelected = preset.id == displayManager.currentResolutionID
                let row = PresetRowView(
                    preset: preset,
                    isSelected: isSelected
                ) { [weak self] chosen in
                    self?.onSelectPreset(chosen)
                }
                presetsStack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: presetsStack.widthAnchor).isActive = true
            }
        }

        if let error = displayManager.lastError, !error.isEmpty {
            errorLabel.stringValue = error
            errorLabel.isHidden = false
        } else {
            errorLabel.isHidden = true
        }

        view.layoutSubtreeIfNeeded()
        preferredContentSize = view.fittingSize
    }

    private func makeDivider() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        box.translatesAutoresizingMaskIntoConstraints = false
        return box
    }

    private func makeToggleRow(title: String, control: NSSwitch) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 12)
        label.textColor = .labelColor
        label.setContentHuggingPriority(.required, for: .horizontal)

        control.setContentHuggingPriority(.required, for: .horizontal)
        control.setContentCompressionResistancePriority(.required, for: .horizontal)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let row = NSStackView(views: [label, spacer, control])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false

        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: container.topAnchor, constant: 1),
            row.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -1),
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 8),
            row.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -8)
        ])
        return container
    }

    @objc private func hoverSwitchChanged(_ sender: NSSwitch) {
        let enabled = sender.state == .on
        openOnHover = enabled
        onToggleOpenOnHover(enabled)
    }

    @objc private func loginSwitchChanged(_ sender: NSSwitch) {
        let enabled = sender.state == .on
        openAtLogin = enabled
        onToggleOpenAtLogin(enabled)
    }

}

@MainActor
private final class ActionRowView: NSView {
    private let onClick: () -> Void
    private var isHovered = false {
        didSet { updateBackground() }
    }
    private var trackingArea: NSTrackingArea?

    init(title: String, onClick: @escaping () -> Void) {
        self.onClick = onClick
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 7

        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = .secondaryLabelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8)
        ])

        updateBackground()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if bounds.contains(point) {
            onClick()
        }
    }

    private func updateBackground() {
        layer?.backgroundColor = isHovered
            ? NSColor.labelColor.withAlphaComponent(0.08).cgColor
            : NSColor.clear.cgColor
    }
}

@MainActor
private final class PresetRowView: NSView {
    private let preset: DisplayPreset
    private let isSelected: Bool
    private let onClick: (DisplayPreset) -> Void

    private var isHovered = false {
        didSet { updateBackground() }
    }
    private var trackingArea: NSTrackingArea?

    init(
        preset: DisplayPreset,
        isSelected: Bool,
        onClick: @escaping (DisplayPreset) -> Void
    ) {
        self.preset = preset
        self.isSelected = isSelected
        self.onClick = onClick
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 7

        setupContent()
        updateBackground()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupContent() {
        let rowStack = NSStackView()
        rowStack.orientation = .horizontal
        rowStack.alignment = .centerY
        rowStack.spacing = 10
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(rowStack)

        NSLayoutConstraint.activate([
            rowStack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            rowStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
            rowStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            rowStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8)
        ])

        let titleLabel = NSTextField(labelWithString: preset.resolutionText)
        titleLabel.font = .monospacedDigitSystemFont(ofSize: 13, weight: isSelected ? .semibold : .medium)
        titleLabel.textColor = .labelColor

        let subtitleLabel = NSTextField(labelWithString: preset.subtitle)
        subtitleLabel.font = .systemFont(ofSize: 10.5)
        subtitleLabel.textColor = .secondaryLabelColor

        let textStack = NSStackView(views: [titleLabel, subtitleLabel])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        rowStack.addArrangedSubview(textStack)
        rowStack.addArrangedSubview(spacer)

        if isSelected {
            let check = NSImageView()
            check.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: "Selected")
            check.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 11, weight: .bold)
            check.contentTintColor = .controlAccentColor
            rowStack.addArrangedSubview(check)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if bounds.contains(point) {
            onClick(preset)
        }
    }

    private func updateBackground() {
        if isSelected {
            layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.14).cgColor
        } else if isHovered {
            layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
        }
    }
}
