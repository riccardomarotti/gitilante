// Shared UI model types.

///| What the user currently selected in the sidebar.
#derive(Eq, @debug.Debug)
pub(all) enum Selection {
  StagedSel(String)
  UnstagedSel(String)
  UntrackedSel(String)
  CommitSel(String)
  ConflictedSel(String)
  FilePreviewSel(String, Int?)
}

///| A hunk that has keyboard focus, with its file and side.
struct HunkTarget {
  file : @mdiff.FileDiff
  hunk : @mdiff.Hunk
  side : @mdiff.DiffSide
}

///| One piece of searchable rendered text: the buffer of a hunk body holds
///| clean source text only.
struct SearchTarget {
  buffer : @ffi.Obj
  view : @ffi.Obj
  hunk : @folding.HunkFoldKey?
  origin_hunk : @folding.HunkFoldKey?
  source_start : Int
  source_end : Int
}

///| A rendered diff: its widget and its searchable text targets.
struct RenderedDiff {
  widget : @ffi.Obj
  targets : Array[SearchTarget]
}

///| Everything read from Git in one refresh.
struct RefreshData {
  status : @mstatus.Status
  worktree : @mdiff.Diff
  staged : @mdiff.Diff
}

///| History sidebar mode; file history follows the lineage from HEAD.
#derive(Eq, @debug.Debug)
pub(all) enum HistoryMode {
  HistoryRepository
  HistoryFile(String, String)
}

///| One file-level choice for non-textual conflicts.
#derive(Eq, @debug.Debug)
pub(all) enum FileChoice {
  FileChoiceNone
  KeepFile
  DeleteFile
  UseVersionA
  UseVersionB
  ResolveAsDeleted
}

///| One solver session: choices live in memory only.
struct ConflictSession {
  path : String
  load : @gconflict.ConflictLoad
  resolutions : Array[@resolution.ConflictResolution]
  collapsed : Array[Bool]
  base_visible : Array[Bool]
  mut file_choice : FileChoice
}

///| Number of conflict blocks, or 1 for file-level presentations.
fn ConflictSession::total_units(self : ConflictSession) -> Int {
  match self.load.presentation {
    @presentation.TextBlocks(file) => file.conflict_count()
    _ => 1
  }
}

///| Number of resolved units.
fn ConflictSession::resolved_units(self : ConflictSession) -> Int {
  match self.load.presentation {
    @presentation.TextBlocks(_) => {
      let mut count = 0
      for r in self.resolutions {
        if r.is_resolved() {
          count += 1
        }
      }
      count
    }
    @presentation.Unsupported(_) => 0
    _ => if self.file_choice is FileChoiceNone { 0 } else { 1 }
  }
}

///| True when the final apply can run.
fn ConflictSession::is_complete(self : ConflictSession) -> Bool {
  self.total_units() > 0 && self.resolved_units() == self.total_units()
}

///| True when the selection still exists in `status`.
fn selection_exists(status : @mstatus.Status, selection : Selection) -> Bool {
  match selection {
    StagedSel(path) => status.staged_entries().any(entry => entry.path == path)
    UnstagedSel(path) => status.unstaged_entries().any(entry => entry.path == path)
    UntrackedSel(path) => status.untracked_entries().any(entry => entry.path == path)
    ConflictedSel(path) => status.unmerged_entries().any(entry => entry.path == path)
    CommitSel(_) => true
    FilePreviewSel(_, _) => true
  }
}

///| First entry worth selecting when nothing is selected yet.
fn first_selection(status : @mstatus.Status) -> Selection? {
  let unstaged = status.unstaged_entries()
  if unstaged.length() > 0 {
    return Some(UnstagedSel(unstaged[0].path))
  }
  let staged = status.staged_entries()
  if staged.length() > 0 {
    return Some(StagedSel(staged[0].path))
  }
  let untracked = status.untracked_entries()
  if untracked.length() > 0 {
    return Some(UntrackedSel(untracked[0].path))
  }
  None
}

///| Finds the file diff for `path` (new or old path).
fn find_file(diff : @mdiff.Diff, path : String) -> @mdiff.FileDiff? {
  for file in diff.files {
    if file.path() == Some(path) || file.old_path == Some(path) {
      return Some(file)
    }
  }
  None
}

///| Rename-aware File History seed resolution: a staged rename follows the
///| original HEAD path; every other entry follows the display path itself.
fn seed_path_for(status : @mstatus.Status, display_path : String) -> String {
  for entry in status.entries {
    if entry.path == display_path && entry.staged_change() == Some(@mstatus.Renamed) {
      match entry.orig_path {
        Some(orig) => return orig
        None => ()
      }
    }
  }
  display_path
}

///| The document fold key of a selection, when it can contain hunks.
fn document_key_for_selection(selection : Selection) -> @folding.DiffDocumentKey? {
  match selection {
    UnstagedSel(path) => Some(@folding.Unstaged(path))
    StagedSel(path) => Some(@folding.Staged(path))
    ConflictedSel(path) => Some(@folding.Conflicted(path))
    CommitSel(oid) => Some(@folding.Commit(oid))
    UntrackedSel(_) | FilePreviewSel(_, _) => None
  }
}

///| The document fold key of a single-file diff side.
fn document_key_for_file(
  side : @mdiff.DiffSide,
  path : String,
) -> @folding.DiffDocumentKey? {
  match side {
    @mdiff.Staged => Some(@folding.Staged(path))
    @mdiff.Unstaged => Some(@folding.Unstaged(path))
    @mdiff.Conflicted => Some(@folding.Conflicted(path))
    @mdiff.History => None
  }
}

///| Maps a raw global-search line index to the rendered hunk child (if
///| split) and its local line index.
fn map_source_line(
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
  source_line : Int,
  split_keys : @hashset.HashSet[@folding.HunkFoldKey],
) -> (@folding.HunkFoldKey, @folding.HunkFoldKey, Int)? {
  let origin_key = @folding.HunkFoldKey::from_hunk(file, hunk)
  if split_keys.contains(origin_key) {
    match @hunk_split.split(file, hunk) {
      Some(parts) => {
        for part in parts {
          if source_line >= part.source_start && source_line < part.source_end {
            let shown_key = @folding.HunkFoldKey::from_hunk(file, part.hunk)
            return Some((origin_key, shown_key, source_line - part.source_start))
          }
        }
        return None
      }
      None => return None
    }
  }
  Some((origin_key, origin_key, source_line))
}

///| Derives a diff containing the currently presented hunks. When
///| `retain_original` is true, raw keys are included too for fold pruning.
fn diff_with_split_parts(
  diff : @mdiff.Diff,
  split_keys : @hashset.HashSet[@folding.HunkFoldKey],
  retain_original : Bool,
) -> @mdiff.Diff {
  let files : Array[@mdiff.FileDiff] = []
  for file in diff.files {
    let hunks : Array[@mdiff.Hunk] = []
    for hunk in file.hunks {
      let key = @folding.HunkFoldKey::from_hunk(file, hunk)
      let parts = if split_keys.contains(key) {
        @hunk_split.split(file, hunk)
      } else {
        None
      }
      match parts {
        Some(parts) => {
          if retain_original {
            hunks.push(hunk)
          }
          for part in parts {
            hunks.push(part.hunk)
          }
        }
        None => hunks.push(hunk)
      }
    }
    let presented : @mdiff.FileDiff = {
      header: file.header,
      metadata: file.metadata,
      old_path: file.old_path,
      new_path: file.new_path,
      status: file.status,
      binary: file.binary,
      hunks,
    }
    files.push(presented)
  }
  let result : @mdiff.Diff = { files }
  result
}

///| The window subtitle: shortened root and branch.
fn subtitle_text(root : String, status : @mstatus.Status) -> String {
  let branch = match status.branch.head {
    @mstatus.Branch(name) => name
    @mstatus.Detached => "(detached)"
    @mstatus.Unknown => ""
  }
  if branch.is_empty() {
    short_path(root)
  } else {
    "\{short_path(root)} \u{2014} \{branch}"
  }
}

///| Short, comprehensible message for a toast from a raised error value.
fn toast_message(error : Error) -> String {
  match error {
    @error.PatchDoesNotApply(_) =>
      "This hunk can no longer be applied because the file has changed."
    @error.HunkCannotBeReverted(_) =>
      "Cannot revert this hunk cleanly because the file has changed since this commit."
    @error.Git(git_error) => {
      let lines = split_string_lines(git_error.stderr)
      let mut detail = "unknown error"
      let mut index = lines.length() - 1
      while index >= 0 {
        if lines[index].trim(char_set=" \t\r\n").length() > 0 {
          detail = lines[index].trim(char_set=" \t\r\n").to_string()
          break
        }
        index -= 1
      }
      "Git command failed: \{detail}"
    }
    other => {
      let lines = split_string_lines(other.to_string())
      if lines.length() > 0 {
        lines[0].to_string()
      } else {
        "Unknown error"
      }
    }
  }
}

///| Splits a string at newlines (like Rust's `str::lines`).
fn split_string_lines(text : String) -> Array[String] {
  let lines = []
  let current = StringBuilder()
  let mut has_chars = false
  for char in text.iter() {
    if char == '\n' {
      lines.push(current.to_string())
      current.reset()
      has_chars = false
    } else if char != '\r' {
      current.write_char(char)
      has_chars = true
    }
  }
  if has_chars {
    lines.push(current.to_string())
  }
  lines
}
///| Builds a fresh session from a loaded conflict.
fn ConflictSession::ConflictSession(path : String, load : @gconflict.ConflictLoad) -> ConflictSession {
  let blocks = match load.presentation {
    TextBlocks(file) => file.conflict_count()
    _ => 0
  }
  let resolutions : Array[@resolution.ConflictResolution] = []
  let collapsed : Array[Bool] = []
  let base_visible : Array[Bool] = []
  for _ in 0..<blocks {
    resolutions.push(@resolution.Unresolved)
    collapsed.push(false)
    base_visible.push(false)
  }
  { path, load, resolutions, collapsed, base_visible, file_choice: FileChoiceNone }
}

///| Sets the file-level choice of a session.
fn ConflictSession::set_file_choice(self : ConflictSession, choice : FileChoice) -> Unit {
  self.file_choice = choice
}

///| Sets one block resolution.
fn ConflictSession::set_resolution(
  self : ConflictSession,
  index : Int,
  resolution : @resolution.ConflictResolution,
) -> Unit {
  self.resolutions[index] = resolution
}

///| Toggles per-block collapse state.
fn ConflictSession::toggle_collapsed(self : ConflictSession, index : Int) -> Unit {
  self.collapsed[index] = !self.collapsed[index]
}

///| Toggles per-block base visibility.
fn ConflictSession::toggle_base(self : ConflictSession, index : Int) -> Unit {
  self.base_visible[index] = !self.base_visible[index]
}
