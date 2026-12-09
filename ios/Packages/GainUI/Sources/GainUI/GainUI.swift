import SwiftUI

/// Design tokens and shared views for MuscleTrack (03-design.md).
///
/// - Tokens: ``GainColor`` and the number font (`Font.gainNumber(_:)`).
/// - Formatting: ``GainFormat``.
/// - Views: ``FuelGauge``, ``MacroLine``, ``RangeStatusBadge``, ``RhythmDots``, ``UndoToast``.
///
/// Views take plain values so any target (app, widgets, watch) can use them without the
/// data layer. Glass appears only on floating controls (``UndoToast``), never on content.
public enum GainUI {}
