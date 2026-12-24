// Per-conflict-block resolution state and result building errors.

///| How a single conflict block is going to end up in the resolved file.
#derive(Eq, @debug.Debug)
pub(all) enum ConflictResolution {
  /// No choice made yet.
  Unresolved
  /// Keep the content under the `<<<<<<<` marker.
  SourceA
  /// Keep the content above the `>>>>>>>` marker.
  SourceB
  /// Keep both contents, A first.
  SourceAThenB
  /// Keep both contents, B first.
  SourceBThenA
  /// Hand-edited result bytes for this block.
  Custom(Bytes)
}

///| True once a concrete choice exists for the block.
pub fn ConflictResolution::is_resolved(
  self : ConflictResolution,
) -> Bool {
  !(self is Unresolved)
}

///| Why the resolved file could not be built.
#derive(Eq, @debug.Debug)
pub(all) enum BuildError {
  /// A conflict block is still unresolved; 1-based id of the block.
  Unresolved(Int)
  /// The resolutions list does not match the number of conflict blocks:
  /// expected count and found count.
  ResolutionCountMismatch(Int, Int)
}

///| Human-readable message of a build error.
pub fn BuildError::message(self : BuildError) -> String {
  match self {
    Unresolved(conflict) => "conflict \{conflict} is still unresolved"
    ResolutionCountMismatch(expected, found) =>
      "expected \{expected} resolutions for the conflict blocks, found \{found}"
  }
}