// Repository status model.
//
// Mirrors what `git status --porcelain=v2` reports: a branch summary plus one
// entry per path, where tracked entries carry separate index ("staged") and
// worktree ("unstaged") states.

///| Overall state of a repository working tree.
pub(all) struct Status {
  /// State of HEAD (and its upstream, if any).
  branch : BranchInfo
  /// One entry per changed path, in the order reported by Git.
  entries : Array[StatusEntry]
}

pub fn Status::Status() -> Status {
  { branch: BranchInfo::BranchInfo(), entries: [] }
}

///| Entries with at least one change staged in the index.
pub fn Status::staged_entries(self : Status) -> Array[StatusEntry] {
  let result = []
  for entry in self.entries {
    if entry.is_staged() {
      result.push(entry)
    }
  }
  result
}

///| Entries with at least one unstaged change in the working tree.
pub fn Status::unstaged_entries(self : Status) -> Array[StatusEntry] {
  let result = []
  for entry in self.entries {
    if entry.is_unstaged() {
      result.push(entry)
    }
  }
  result
}

///| Untracked entries.
pub fn Status::untracked_entries(self : Status) -> Array[StatusEntry] {
  let result = []
  for entry in self.entries {
    if entry.is_untracked() {
      result.push(entry)
    }
  }
  result
}

///| Unmerged (conflicted) entries.
pub fn Status::unmerged_entries(self : Status) -> Array[StatusEntry] {
  let result = []
  for entry in self.entries {
    if entry.is_unmerged() {
      result.push(entry)
    }
  }
  result
}

///| Summary of HEAD as reported by `git status --branch`.
pub(all) struct BranchInfo {
  /// Commit OID HEAD points to; `None` on an unborn branch (`(initial)`).
  mut oid : String?
  /// Branch HEAD points to.
  mut head : Head
  /// Upstream configured for the current branch, if any.
  mut upstream : String?
  /// Commits ahead of the upstream, if an upstream is configured.
  mut ahead : Int?
  /// Commits behind the upstream, if an upstream is configured.
  mut behind : Int?
}

pub fn BranchInfo::BranchInfo() -> BranchInfo {
  { oid: None, head: Unknown, upstream: None, ahead: None, behind: None }
}

///| What HEAD points to.
#derive(Eq, @debug.Debug)
pub(all) enum Head {
  /// HEAD does not point at a named branch and is not simply detached.
  Unknown
  /// HEAD is detached from any branch.
  Detached
  /// HEAD points at the given branch (which may be unborn).
  Branch(String)
}

///| A single path reported by `git status`.
pub(all) struct StatusEntry {
  /// Path relative to the repository root.
  path : String
  /// Original path of a renamed or copied entry.
  orig_path : String?
  /// Kind of status record this entry came from.
  kind : StatusEntryKind
}

///| True for untracked files.
pub fn StatusEntry::is_untracked(self : StatusEntry) -> Bool {
  self.kind is Untracked
}

///| True for ignored files.
pub fn StatusEntry::is_ignored(self : StatusEntry) -> Bool {
  self.kind is Ignored
}

///| True for unmerged (conflicted) paths.
pub fn StatusEntry::is_unmerged(self : StatusEntry) -> Bool {
  self.kind is Unmerged(_)
}

///| Full stage metadata of an unmerged path, when conflicted.
pub fn StatusEntry::unmerged(self : StatusEntry) -> UnmergedInfo? {
  match self.kind {
    Unmerged(info) => Some(info)
    _ => None
  }
}

///| Change staged in the index, if any.
pub fn StatusEntry::staged_change(self : StatusEntry) -> ChangeKind? {
  match self.kind {
    Tracked(index=change, ..) if change != Unmodified => Some(change)
    _ => None
  }
}

///| Change in the working tree not staged in the index, if any.
pub fn StatusEntry::unstaged_change(self : StatusEntry) -> ChangeKind? {
  match self.kind {
    Tracked(worktree=change, ..) if change != Unmodified => Some(change)
    _ => None
  }
}

///| True if the entry has staged changes.
pub fn StatusEntry::is_staged(self : StatusEntry) -> Bool {
  self.staged_change() is Some(_)
}

///| True if the entry has unstaged changes.
pub fn StatusEntry::is_unstaged(self : StatusEntry) -> Bool {
  self.unstaged_change() is Some(_)
}

///| Kind of status record behind an entry.
pub(all) enum StatusEntryKind {
  /// Tracked path with separate index and worktree states (`1`/`2` records).
  Tracked(index~ : ChangeKind, worktree~ : ChangeKind)
  /// Unmerged path (`u` record) with its full stage metadata.
  Unmerged(UnmergedInfo)
  /// Untracked path (`?` record).
  Untracked
  /// Ignored path (`!` record).
  Ignored
}

///| Full metadata of an unmerged (conflicted) path.
///
/// Kept verbatim from the `u` record so the conflict solver can read the stage
/// blobs through their OIDs without running further plumbing commands.
pub(all) struct UnmergedInfo {
  /// Conflict kind as reported by the XY field.
  code : UnmergedCode
  /// Submodule state field (a conflict may involve submodule content).
  submodule : SubmoduleState
  /// Stage 1: common base version.
  base : ConflictStage
  /// Stage 2: "our" version (see the conflict solver spec for UI labels).
  stage2 : ConflictStage
  /// Stage 3: "their" version (see the conflict solver spec for UI labels).
  stage3 : ConflictStage
  /// Mode of the working tree file, when it exists.
  worktree_mode : Int?
}

pub fn UnmergedInfo::UnmergedInfo(
  code : UnmergedCode,
  submodule : SubmoduleState,
  base : ConflictStage,
  stage2 : ConflictStage,
  stage3 : ConflictStage,
  worktree_mode : Int?,
) -> UnmergedInfo {
  { code, submodule, base, stage2, stage3, worktree_mode }
}

///| A single index stage of an unmerged entry.
#derive(Eq, @debug.Debug)
pub(all) struct ConflictStage {
  /// File mode (e.g. `0o100644`); `None` when the stage does not exist.
  mode : Int?
  /// Object OID; `None` when the stage does not exist (all-zero OID).
  oid : String?
}

pub fn ConflictStage::ConflictStage() -> ConflictStage {
  { mode: None, oid: None }
}

///| True when this stage carries no content at all.
pub fn ConflictStage::is_absent(self : ConflictStage) -> Bool {
  self.mode is None && self.oid is None
}

///| Conflict kind of an unmerged entry, from the XY field of a `u` record.
///
/// Internal names follow Git terminology on purpose; the UI translates them
/// into concrete, operation-aware actions instead of "ours"/"theirs".
#derive(Eq, @debug.Debug)
pub(all) enum UnmergedCode {
  /// `UU`: both sides modified the file.
  BothModified
  /// `AA`: both sides added the file.
  BothAdded
  /// `AU`: added by us, absent on the other side.
  AddedByUs
  /// `UA`: added by them, absent on our side.
  AddedByThem
  /// `DU`: deleted by us, modified by them.
  DeletedByUs
  /// `UD`: modified by us, deleted by them.
  DeletedByThem
  /// `DD`: deleted by both sides.
  BothDeleted
}

///| Parses a two-character XY field.
pub fn UnmergedCode::from_xy(xy : String) -> Result[UnmergedCode, String] {
  match xy {
    "UU" => Ok(BothModified)
    "AA" => Ok(BothAdded)
    "AU" => Ok(AddedByUs)
    "UA" => Ok(AddedByThem)
    "DU" => Ok(DeletedByUs)
    "UD" => Ok(DeletedByThem)
    "DD" => Ok(BothDeleted)
    other => Err("unknown unmerged code: \{other}")
  }
}

///| The two-character XY field for this code.
pub fn UnmergedCode::as_xy(self : UnmergedCode) -> String {
  match self {
    BothModified => "UU"
    BothAdded => "AA"
    AddedByUs => "AU"
    AddedByThem => "UA"
    DeletedByUs => "DU"
    DeletedByThem => "UD"
    BothDeleted => "DD"
  }
}

///| Submodule state field of a status record.
#derive(Eq, @debug.Debug)
pub(all) enum SubmoduleState {
  /// `N...`: the path is not a submodule.
  NotSubmodule
  /// `S<c><m><u>`: a submodule, with its state letters preserved verbatim.
  Submodule(commit~ : Byte, tracked~ : Byte, untracked~ : Byte)
}

///| Single-letter change kind of a tracked path, as reported by Git.
#derive(Eq, @debug.Debug)
pub(all) enum ChangeKind {
  /// No change in this stage.
  Unmodified
  /// Content modified.
  Modified
  /// File type changed (e.g. symlink replaced by a regular file).
  TypeChanged
  /// Added to this stage.
  Added
  /// Deleted from this stage.
  Deleted
  /// Renamed in this stage.
  Renamed
  /// Copied in this stage.
  Copied
}

///| Parses a single `X`/`Y` byte from a porcelain status field.
pub fn ChangeKind::from_byte(byte : Byte) -> Result[ChangeKind, String] {
  match byte {
    b'.' => Ok(Unmodified)
    b'M' => Ok(Modified)
    b'T' => Ok(TypeChanged)
    b'A' => Ok(Added)
    b'D' => Ok(Deleted)
    b'R' => Ok(Renamed)
    b'C' => Ok(Copied)
    other => Err("unknown change kind: \{other.to_string()}")
  }
}