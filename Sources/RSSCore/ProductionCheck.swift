import Foundation

public struct ProductionIssue: Hashable, Sendable, Identifiable {
    public enum Severity: String, Sendable { case blocking, warning, info }
    public let id: String
    public let severity: Severity
    public let message: String

    public init(id: String, severity: Severity, message: String) {
        self.id = id
        self.severity = severity
        self.message = message
    }
}

public struct ProductionChecker: Sendable {
    public init() {}

    public func check(_ project: RSSProject) -> [ProductionIssue] {
        var issues: [ProductionIssue] = []
        do { try project.validate() } catch {
            issues.append(ProductionIssue(id: "project.validation", severity: .blocking, message: error.localizedDescription))
        }

        for shot in project.shots {
            if !shot.takes.contains(where: { $0.isPromoted && $0.status == .completed }) {
                issues.append(issue(shot, "promoted-take", .warning, "has no promoted completed take."))
            }
            if shot.layers.filter(\.isVisible).isEmpty {
                issues.append(issue(shot, "visible-layer", .warning, "has no visible layers."))
            }
            for layer in shot.layers where layer.isVisible {
                let hasExposure = shot.xSheet.exposures.contains { $0.layerID == layer.id }
                if layer.source == nil && !hasExposure {
                    issues.append(issue(shot, "source-\(layer.id)", .warning, "layer “\(layer.name)” has no image."))
                }
                if layer.approval == .generated {
                    issues.append(issue(shot, "approval-\(layer.id)", .warning, "layer “\(layer.name)” still needs approval."))
                }
            }
            for cue in shot.dialogueCues where cue.visemes.isEmpty {
                issues.append(issue(shot, "visemes-\(cue.id)", .info, "dialogue “\(cue.text)” has no visemes."))
            }
        }
        return issues
    }

    private func issue(_ shot: Shot, _ key: String, _ severity: ProductionIssue.Severity, _ message: String) -> ProductionIssue {
        ProductionIssue(id: "\(shot.id)-\(key)", severity: severity, message: "\(shot.name) \(message)")
    }
}
