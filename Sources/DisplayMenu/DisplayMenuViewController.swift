import AppKit
import Combine

@MainActor
final class DisplayMenuViewController: NSViewController {
    private let displayManager: DisplayManager
    private var openOnHover: Bool
    private let onToggleOpenOnHover: (Bool) -> Void
    private let onSelectPreset: (DisplayPreset) -> Void
    private let onQuit: () -> Void

    private var cancellables = Set<AnyCancellable>()

    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let headerIconView = NSImageView()
    private let presetsStack = NSStackView()
    private let errorLabel = NSTextField(labelWithString: "")
    private let hoverCheckbox = NSButton(checkboxWithTitle: "Open on hover", target: nil, action: nil)

    init(
        displayManager: DisplayManager,
        openOnHover: Bool,
        onToggleOpenOnHover: @escaping (Bool) -> Void,
        onSelectPreset: @escaping (DisplayPreset) -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.displayManager = displayManager
        self.openOnHover = openOnHover
        self.onToggleOpenOnHover = onToggleOpenOnHover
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

        // Header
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
        mainStack.addArrangedSubview(headerStack)

        let topDivider = makeDivider()
        mainStack.addArrangedSubview(topDivider)
        topDivider.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true

        // Presets container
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

        let bottomDivider = makeDivider()
        mainStack.addArrangedSubview(bottomDivider)
        bottomDivider.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true

        // Footer
        let footerStack = NSStackView()
        footerStack.orientation = .horizontal
        footerStack.alignment = .centerY
        footerStack.distribution = .fill
        footerStack.translatesAutoresizingMaskIntoConstraints = false

        hoverCheckbox.font = .systemFont(ofSize: 11)
        hoverCheckbox.state = openOnHover ? .on : .off
        hoverCheckbox.target = self
        hoverCheckbox.action = #selector(hoverCheckboxChanged(_:))

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let quitButton = NSButton(title: "Quit", target: self, action: #selector(quitClicked))
        quitButton.isBordered = false
        quitButton.font = .systemFont(ofSize: 11, weight: .medium)
        quitButton.contentTintColor = .secondaryLabelColor

        footerStack.addArrangedSubview(hoverCheckbox)
        footerStack.addArrangedSubview(spacer)
        footerStack.addArrangedSubview(quitButton)
        mainStack.addArrangedSubview(footerStack)
        footerStack.widthAnchor.constraint(equalTo: mainStack.widthAnchor).isActive = true
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        bindDisplayManager()
        reloadUI()
    }

    func setOpenOnHover(_ enabled: Bool) {
        openOnHover = enabled
        hoverCheckbox.state = enabled ? .on : .off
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
            for (index, preset) in presets.enumerated() {
                let isSelected = preset.id == displayManager.currentResolutionID
                let row = PresetRowView(
                    preset: preset,
                    index: index,
                    total: presets.count,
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

    @objc private func hoverCheckboxChanged(_ sender: NSButton) {
        let enabled = sender.state == .on
        openOnHover = enabled
        onToggleOpenOnHover(enabled)
    }

    @objc private func quitClicked() {
        onQuit()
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
        index: Int,
        total: Int,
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

        setupContent(index: index, total: total)
        updateBackground()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupContent(index: Int, total: Int) {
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

        // Size badge ("A" scaling from larger to smaller)
        let badge = NSView()
        badge.wantsLayer = true
        badge.layer?.cornerRadius = 5
        badge.layer?.backgroundColor = (
            isSelected
                ? NSColor.controlAccentColor.withAlphaComponent(0.20)
                : NSColor.secondaryLabelColor.withAlphaComponent(0.12)
        ).cgColor
        badge.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 28),
            badge.heightAnchor.constraint(equalToConstant: 24)
        ])

        let maxSize: CGFloat = 15
        let minSize: CGFloat = 9
        let step = total > 1 ? CGFloat(index) / CGFloat(total - 1) : 0.5
        let fontSize = minSize + step * (maxSize - minSize)

        let glyphLabel = NSTextField(labelWithString: "A")
        glyphLabel.font = .systemFont(ofSize: fontSize, weight: .semibold)
        glyphLabel.textColor = isSelected ? .controlAccentColor : .labelColor
        glyphLabel.translatesAutoresizingMaskIntoConstraints = false
        badge.addSubview(glyphLabel)
        NSLayoutConstraint.activate([
            glyphLabel.centerXAnchor.constraint(equalTo: badge.centerXAnchor),
            glyphLabel.centerYAnchor.constraint(equalTo: badge.centerYAnchor)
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

        rowStack.addArrangedSubview(badge)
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
