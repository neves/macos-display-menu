import AppKit
import CoreGraphics
import Foundation

struct DisplayPreset: Identifiable, Hashable {
    let id: String
    let width: Int
    let height: Int
    let pixelWidth: Int
    let pixelHeight: Int
    let refreshRate: Double
    let isHiDPI: Bool
    let isDefault: Bool
    let subtitle: String
    let mode: CGDisplayMode

    var resolutionText: String {
        "\(width) × \(height)"
    }

    static func == (lhs: DisplayPreset, rhs: DisplayPreset) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

@MainActor
final class DisplayManager: ObservableObject {
    @Published private(set) var displayName: String = "Display"
    @Published private(set) var isBuiltinDisplay: Bool = true
    @Published private(set) var presets: [DisplayPreset] = []
    @Published private(set) var currentResolutionID: String?
    @Published var lastError: String?

    private var targetDisplayID: CGDirectDisplayID = CGMainDisplayID()
    private var reconfigurationRegistered = false

    init() {
        refresh()
        registerReconfigurationCallback()
    }

    deinit {
        if reconfigurationRegistered {
            let pointer = Unmanaged.passUnretained(self).toOpaque()
            CGDisplayRemoveReconfigurationCallback(displayReconfigurationCallback, pointer)
        }
    }

    func refresh() {
        targetDisplayID = resolveTargetDisplayID()
        isBuiltinDisplay = CGDisplayIsBuiltin(targetDisplayID) != 0
        displayName = resolveDisplayName(for: targetDisplayID)

        let currentMode = CGDisplayCopyDisplayMode(targetDisplayID)
        if let currentMode {
            currentResolutionID = "\(currentMode.width)x\(currentMode.height)"
        } else {
            currentResolutionID = nil
        }

        presets = loadFiveBuiltInPresets(
            for: targetDisplayID,
            currentRefreshRate: currentMode?.refreshRate ?? 0
        )
    }

    @discardableResult
    func selectPreset(_ preset: DisplayPreset) -> Bool {
        lastError = nil
        var config: CGDisplayConfigRef?
        let beginStatus = CGBeginDisplayConfiguration(&config)
        guard beginStatus == .success, let config else {
            lastError = "Unable to begin display configuration (\(beginStatus.rawValue))."
            return false
        }

        let configureStatus = CGConfigureDisplayWithDisplayMode(config, targetDisplayID, preset.mode, nil)
        guard configureStatus == .success else {
            CGCancelDisplayConfiguration(config)
            lastError = "Unable to apply \(preset.resolutionText) (\(configureStatus.rawValue))."
            return false
        }

        let completeStatus = CGCompleteDisplayConfiguration(config, .permanently)
        guard completeStatus == .success else {
            lastError = "Failed to commit display configuration (\(completeStatus.rawValue))."
            return false
        }

        currentResolutionID = preset.id
        refresh()
        return true
    }

    private func resolveTargetDisplayID() -> CGDirectDisplayID {
        var displayCount: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &displayCount) == .success, displayCount > 0 else {
            return CGMainDisplayID()
        }

        var displays = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        guard CGGetActiveDisplayList(displayCount, &displays, &displayCount) == .success else {
            return CGMainDisplayID()
        }

        if let builtin = displays.first(where: { CGDisplayIsBuiltin($0) != 0 }) {
            return builtin
        }
        return CGMainDisplayID()
    }

    private func resolveDisplayName(for displayID: CGDirectDisplayID) -> String {
        for screen in NSScreen.screens {
            if let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
               screenNumber == displayID {
                return screen.localizedName
            }
        }
        return CGDisplayIsBuiltin(displayID) != 0 ? "Built-in Display" : "Main Display"
    }

    private func loadFiveBuiltInPresets(for displayID: CGDirectDisplayID, currentRefreshRate: Double) -> [DisplayPreset] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes as String: kCFBooleanTrue] as CFDictionary
        let allModes = (CGDisplayCopyAllDisplayModes(displayID, options) as? [CGDisplayMode])
            ?? (CGDisplayCopyAllDisplayModes(displayID, nil) as? [CGDisplayMode])
            ?? []

        let neverShowFlag: UInt32 = 0x00000080   // kDisplayModeNeverShowFlag
        let stretchedFlag: UInt32 = 0x00000800   // kDisplayModeStretchedFlag
        let defaultFlag: UInt32 = 0x00000004     // kDisplayModeDefaultFlag
        let alwaysShowFlag: UInt32 = 0x00000008  // kDisplayModeAlwaysShowFlag

        let baseModes = allModes.filter {
            $0.isUsableForDesktopGUI()
                && ($0.ioFlags & neverShowFlag) == 0
                && ($0.ioFlags & stretchedFlag) == 0
        }

        let hiDPIModes = baseModes.filter { $0.pixelWidth == $0.width * 2 }
        var candidateModes = hiDPIModes.isEmpty
            ? baseModes.filter { $0.pixelWidth > $0.width }
            : hiDPIModes
        if candidateModes.isEmpty {
            candidateModes = baseModes
        }

        // Identify the true Default mode (via kDisplayModeDefaultFlag, or native 2x panel pixel width)
        let native1xPixelWidth = allModes
            .filter { $0.pixelWidth == $0.width }
            .map(\.pixelWidth)
            .max() ?? 0
        let defaultMode = candidateModes.first(where: { ($0.ioFlags & defaultFlag) != 0 })
            ?? candidateModes.first(where: { native1xPixelWidth > 0 && $0.width == native1xPixelWidth / 2 })
            ?? candidateModes.max(by: { $0.pixelWidth < $1.pixelWidth })

        // Keep only modes matching the native/default aspect ratio (eliminates legacy 16:10 letterboxed modes)
        if let ref = defaultMode, ref.height > 0 {
            let targetAspect = Double(ref.width) / Double(ref.height)
            let aspectMatched = candidateModes.filter { mode in
                guard mode.height > 0 else { return false }
                let aspect = Double(mode.width) / Double(mode.height)
                return abs(aspect - targetAspect) / targetAspect <= 0.015
            }
            if aspectMatched.count >= 2 {
                candidateModes = aspectMatched
            }

            // Bound to System Settings' built-in Retina scaling range (~0.65x to ~1.22x of default width)
            let minPresetWidth = max(960, Int(Double(ref.width) * 0.65))
            let maxPresetWidth = Int(Double(ref.width) * 1.22)
            let rangeFiltered = candidateModes.filter { $0.width >= minPresetWidth && $0.width <= maxPresetWidth }
            if rangeFiltered.count >= 5 {
                candidateModes = rangeFiltered
            }
        }

        var bestBySize: [String: CGDisplayMode] = [:]
        for mode in candidateModes {
            let key = "\(mode.width)x\(mode.height)"
            if let existing = bestBySize[key] {
                if isMode(mode, preferredOver: existing, targetRefreshRate: currentRefreshRate) {
                    bestBySize[key] = mode
                }
            } else {
                bestBySize[key] = mode
            }
        }

        var sortedModes = bestBySize.values.sorted {
            if $0.width != $1.width {
                return $0.width < $1.width
            }
            return $0.height < $1.height
        }

        // If > 5 modes remain, prefer kDisplayModeAlwaysShowFlag if it yields 5, otherwise match System Settings ratios
        if sortedModes.count > 5 {
            let alwaysShown = sortedModes.filter { ($0.ioFlags & alwaysShowFlag) != 0 }
            if alwaysShown.count == 5 {
                sortedModes = alwaysShown
            } else if let ref = defaultMode {
                sortedModes = pickFiveBySystemRatios(from: sortedModes, defaultWidth: ref.width, defaultFlag: defaultFlag)
            } else {
                sortedModes = pickFiveRepresentativeModes(from: sortedModes)
            }
        }

        // Order descending (More Space at top, Larger Text at bottom) to match macOS menu
        let selectedModes = Array(sortedModes.reversed())

        return selectedModes.enumerated().map { index, mode in
            let isDefault = (mode.ioFlags & defaultFlag) != 0
                || (defaultMode != nil && mode.width == defaultMode!.width && mode.height == defaultMode!.height)
            let subtitle: String
            if index == 0 {
                subtitle = isDefault ? "More Space • Default" : "More Space"
            } else if index == selectedModes.count - 1 {
                subtitle = isDefault ? "Larger Text • Default" : "Larger Text"
            } else if isDefault {
                subtitle = "Default"
            } else {
                subtitle = "Scaled"
            }

            return DisplayPreset(
                id: "\(mode.width)x\(mode.height)",
                width: mode.width,
                height: mode.height,
                pixelWidth: mode.pixelWidth,
                pixelHeight: mode.pixelHeight,
                refreshRate: mode.refreshRate,
                isHiDPI: mode.pixelWidth > mode.width,
                isDefault: isDefault,
                subtitle: subtitle,
                mode: mode
            )
        }
    }

    private func isMode(_ lhs: CGDisplayMode, preferredOver rhs: CGDisplayMode, targetRefreshRate: Double) -> Bool {
        let defaultFlag: UInt32 = 0x00000004
        let lhsDefault = (lhs.ioFlags & defaultFlag) != 0
        let rhsDefault = (rhs.ioFlags & defaultFlag) != 0
        if lhsDefault != rhsDefault {
            return lhsDefault
        }

        if targetRefreshRate > 0 {
            let lhsMatchesRate = abs(lhs.refreshRate - targetRefreshRate) < 0.5
            let rhsMatchesRate = abs(rhs.refreshRate - targetRefreshRate) < 0.5
            if lhsMatchesRate != rhsMatchesRate {
                return lhsMatchesRate
            }
        }

        if lhs.refreshRate != rhs.refreshRate {
            return lhs.refreshRate > rhs.refreshRate
        }

        let lhsExact2x = lhs.pixelWidth == lhs.width * 2
        let rhsExact2x = rhs.pixelWidth == rhs.width * 2
        if lhsExact2x != rhsExact2x {
            return lhsExact2x
        }

        return lhs.pixelWidth > rhs.pixelWidth
    }

    private func pickFiveBySystemRatios(from sortedModes: [CGDisplayMode], defaultWidth: Int, defaultFlag: UInt32) -> [CGDisplayMode] {
        let ratios = [0.677, 0.759, 0.894, 1.0, 1.190]
        var chosenIndices = Set<Int>()

        if let defaultIndex = sortedModes.firstIndex(where: { ($0.ioFlags & defaultFlag) != 0 || $0.width == defaultWidth }) {
            chosenIndices.insert(defaultIndex)
        }

        for ratio in ratios where chosenIndices.count < 5 {
            let target = Double(defaultWidth) * ratio
            let best = sortedModes.enumerated()
                .filter { !chosenIndices.contains($0.offset) }
                .min { abs(Double($0.element.width) - target) < abs(Double($1.element.width) - target) }
            if let best {
                chosenIndices.insert(best.offset)
            }
        }

        return chosenIndices.sorted().map { sortedModes[$0] }
    }

    private func pickFiveRepresentativeModes(from sortedModes: [CGDisplayMode]) -> [CGDisplayMode] {
        guard sortedModes.count > 5 else {
            return sortedModes
        }

        let defaultFlag: UInt32 = 0x00000004
        let lastIndex = sortedModes.count - 1
        var chosenIndices = Set<Int>([0, lastIndex])

        if let defaultIndex = sortedModes.firstIndex(where: { ($0.ioFlags & defaultFlag) != 0 }) {
            chosenIndices.insert(defaultIndex)
        }

        // Fill up to 5 indices evenly across the sorted range
        let targetPositions = [1, 2, 3].map { step in
            Int((Double(step) / 4.0) * Double(lastIndex)).clamped(to: 0...lastIndex)
        }
        for idx in targetPositions where chosenIndices.count < 5 {
            chosenIndices.insert(idx)
        }

        var cursor = 1
        while chosenIndices.count < 5 && cursor < lastIndex {
            chosenIndices.insert(cursor)
            cursor += 1
        }

        return chosenIndices.sorted().map { sortedModes[$0] }
    }

    private func registerReconfigurationCallback() {
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        let status = CGDisplayRegisterReconfigurationCallback(displayReconfigurationCallback, pointer)
        reconfigurationRegistered = (status == .success)
    }
}

private func displayReconfigurationCallback(
    display: CGDirectDisplayID,
    flags: CGDisplayChangeSummaryFlags,
    userInfo: UnsafeMutableRawPointer?
) {
    guard let userInfo else { return }
    let manager = Unmanaged<DisplayManager>.fromOpaque(userInfo).takeUnretainedValue()
    Task { @MainActor in
        manager.refresh()
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
