import Foundation

/// Compile-time toggles for shipping behavior.
/// See docs/superpowers/specs/2026-08-23-background-agent-app-design.md
enum FeatureFlags {
    /// When false, the trial gate and paywall never fire and the License tab is hidden.
    /// The licensing code stays compiled and tested so it can be switched back on.
    static let licensingEnabled = false

    /// When false, the Debug tab is hidden. DebugSettingsView stays compiled in Debug
    /// builds so it can be switched back on. The tab is additionally behind `#if DEBUG`,
    /// so it can never reach a Release build regardless of this flag.
    static let debugTabEnabled = false
}
