// Diff folding state: stable keys and collapse state, entirely outside the
// Git model (GITILANTE_DIFF_FOLDING_SPEC.md sections 11-16).
//
// `Diff`, `FileDiff` and `Hunk` stay pure Git data: what is collapsed lives
// here, keyed by stable fingerprints (paths for files, header and line
// ranges for hunks) so a refresh keeps the state best-effort and never
// points at the wrong element (sections 12-14).

///| Stable identity of a file (GITILANTE_DIFF_FOLDING_SPEC.md section 12).
#derive(Eq, @debug.Debug)
pub(all) struct FileFoldKey {
  old_path : String?
  new_path : String?
}

pub impl Hash for FileFoldKey with fn hash_combine(self, hasher) {
  hasher.combine_string(match self.old_path {
    Some(path) => path
    None => "\u{0}/none"
  })
  hasher.combine_string(match self.new_path {
    Some(path) => path
    None => "\u{0}/none"
  })
}

pub impl Hash for FileFoldKey with fn hash(self) {
  let hasher = Hasher()
  hasher.combine_string(match self.old_path {
    Some(path) => path
    None => "\u{0}/none"
  })
  hasher.combine_string(match self.new_path {
    Some(path) => path
    None => "\u{0}/none"
  })
  hasher.finalize()
}

///| The key of a file diff: works for added, deleted and renamed files.
pub fn FileFoldKey::from_file(file : @mdiff.FileDiff) -> FileFoldKey {
  { old_path: file.old_path, new_path: file.new_path }
}

///| Stable identity of a hunk (GITILANTE_DIFF_FOLDING_SPEC.md section 13):
///| never a bare index, which changes when the diff shifts.
#derive(Eq, @debug.Debug)
pub(all) struct HunkFoldKey {
  file : FileFoldKey
  old_start : Int
  old_count : Int
  new_start : Int
  new_count : Int
  header : String
}

pub impl Hash for HunkFoldKey with fn hash_combine(self, hasher) {
  hasher.combine(self.file)
  hasher.combine_int(self.old_start)
  hasher.combine_int(self.old_count)
  hasher.combine_int(self.new_start)
  hasher.combine_int(self.new_count)
  hasher.combine_string(self.header)
}

pub impl Hash for HunkFoldKey with fn hash(self) {
  let hasher = Hasher()
  hasher.combine(self.file)
  hasher.combine_int(self.old_start)
  hasher.combine_int(self.old_count)
  hasher.combine_int(self.new_start)
  hasher.combine_int(self.new_count)
  hasher.combine_string(self.header)
  hasher.finalize()
}

///| The key of a hunk of `file`.
pub fn HunkFoldKey::from_hunk(file : @mdiff.FileDiff, hunk : @mdiff.Hunk) -> HunkFoldKey {
  {
    file: FileFoldKey::from_file(file),
    old_start: hunk.old_start,
    old_count: hunk.old_count,
    new_start: hunk.new_start,
    new_count: hunk.new_count,
    header: hunk.header_text(),
  }
}

///| What is collapsed in one rendered diff (GITILANTE_DIFF_FOLDING_SPEC.md
///| section 44). File and hunk states are independent and collapsing a parent
///| never touches its children (section 4).
pub struct DiffFoldState {
  collapsed_files : @hashset.HashSet[FileFoldKey]
  collapsed_hunks : @hashset.HashSet[HunkFoldKey]
}

pub fn DiffFoldState::DiffFoldState() -> DiffFoldState {
  { collapsed_files: @hashset.HashSet([]), collapsed_hunks: @hashset.HashSet([]) }
}

pub fn DiffFoldState::is_file_collapsed(self : DiffFoldState, key : FileFoldKey) -> Bool {
  self.collapsed_files.contains(key)
}

pub fn DiffFoldState::is_hunk_collapsed(self : DiffFoldState, key : HunkFoldKey) -> Bool {
  self.collapsed_hunks.contains(key)
}

///| Expands a collapsed element and collapses an expanded one.
pub fn DiffFoldState::toggle_file(self : DiffFoldState, key : FileFoldKey) -> Unit {
  if self.collapsed_files.contains(key) {
    self.collapsed_files.remove(key)
  } else {
    self.collapsed_files.insert(key)
  }
}

pub fn DiffFoldState::toggle_hunk(self : DiffFoldState, key : HunkFoldKey) -> Unit {
  if self.collapsed_hunks.contains(key) {
    self.collapsed_hunks.remove(key)
  } else {
    self.collapsed_hunks.insert(key)
  }
}

///| Collapses every file of `diff`, leaving the hunk states untouched
/// (GITILANTE_DIFF_FOLDING_SPEC.md section 22).
pub fn DiffFoldState::collapse_all_files(self : DiffFoldState, diff : @mdiff.Diff) -> Unit {
  for file in diff.files {
    self.collapsed_files.insert(FileFoldKey::from_file(file))
  }
}

pub fn DiffFoldState::expand_all_files(self : DiffFoldState, diff : @mdiff.Diff) -> Unit {
  for file in diff.files {
    self.collapsed_files.remove(FileFoldKey::from_file(file))
  }
}

pub fn DiffFoldState::collapse_all_hunks(self : DiffFoldState, diff : @mdiff.Diff) -> Unit {
  for file in diff.files {
    for hunk in file.hunks {
      self.collapsed_hunks.insert(HunkFoldKey::from_hunk(file, hunk))
    }
  }
}

pub fn DiffFoldState::expand_all_hunks(self : DiffFoldState, diff : @mdiff.Diff) -> Unit {
  for file in diff.files {
    for hunk in file.hunks {
      self.collapsed_hunks.remove(HunkFoldKey::from_hunk(file, hunk))
    }
  }
}

///| Reveals a file and a hunk for the search navigation
/// (GITILANTE_DIFF_FOLDING_SPEC.md sections 30-31).
pub fn DiffFoldState::reveal_hunk(
  self : DiffFoldState,
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
) -> Unit {
  self.reveal_key(HunkFoldKey::from_hunk(file, hunk))
}

///| Reveals a hunk and its file by key.
pub fn DiffFoldState::reveal_key(self : DiffFoldState, key : HunkFoldKey) -> Unit {
  self.collapsed_files.remove(key.file)
  self.collapsed_hunks.remove(key)
}

///| Applies a global action (GITILANTE_DIFF_FOLDING_SPEC.md section 22).
pub fn DiffFoldState::apply(self : DiffFoldState, action : FoldAction, diff : @mdiff.Diff) -> Unit {
  match action {
    CollapseAllFiles => self.collapse_all_files(diff)
    ExpandAllFiles => self.expand_all_files(diff)
    CollapseAllHunks => self.collapse_all_hunks(diff)
    ExpandAllHunks => self.expand_all_hunks(diff)
  }
}

///| Forgets the keys that no longer exist in `diff`
/// (GITILANTE_DIFF_FOLDING_SPEC.md section 46).
pub fn DiffFoldState::prune(self : DiffFoldState, diff : @mdiff.Diff) -> Unit {
  let files : @hashset.HashSet[FileFoldKey] = @hashset.HashSet([])
  let hunks : @hashset.HashSet[HunkFoldKey] = @hashset.HashSet([])
  for file in diff.files {
    files.insert(FileFoldKey::from_file(file))
    for hunk in file.hunks {
      hunks.insert(HunkFoldKey::from_hunk(file, hunk))
    }
  }
  let dead_files : Array[FileFoldKey] = []
  for key in self.collapsed_files.iter() {
    if !files.contains(key) {
      dead_files.push(key)
    }
  }
  for key in dead_files {
    self.collapsed_files.remove(key)
  }
  let dead_hunks : Array[HunkFoldKey] = []
  for key in self.collapsed_hunks.iter() {
    if !hunks.contains(key) {
      dead_hunks.push(key)
    }
  }
  for key in dead_hunks {
    self.collapsed_hunks.remove(key)
  }
}

///| Number of tracked file keys (for tests).
pub fn DiffFoldState::collapsed_file_count(self : DiffFoldState) -> Int {
  self.collapsed_files.length()
}

///| Number of tracked hunk keys (for tests).
pub fn DiffFoldState::collapsed_hunk_count(self : DiffFoldState) -> Int {
  self.collapsed_hunks.length()
}

///| The global folding actions (GITILANTE_DIFF_FOLDING_SPEC.md sections 21-22).
#derive(Eq, @debug.Debug)
pub(all) enum FoldAction {
  CollapseAllFiles
  ExpandAllFiles
  CollapseAllHunks
  ExpandAllHunks
}

///| A collapsible element: where to restore the focus after a toggle
/// (GITILANTE_DIFF_FOLDING_SPEC.md section 26).
#derive(Eq, @debug.Debug)
pub(all) enum FoldFocus {
  File(FileFoldKey)
  Hunk(HunkFoldKey)
}

///| Which rendered document a fold state belongs to
/// (GITILANTE_DIFF_FOLDING_SPEC.md section 15).
#derive(Eq, @debug.Debug)
pub(all) enum DiffDocumentKey {
  Unstaged(String)
  Staged(String)
  Conflicted(String)
  Commit(String)
}

fn DiffDocumentKey::tag_and_key(self : DiffDocumentKey) -> (String, String) {
  match self {
    Unstaged(path) => ("U", path)
    Staged(path) => ("S", path)
    Conflicted(path) => ("C", path)
    Commit(oid) => ("K", oid)
  }
}

pub impl Hash for DiffDocumentKey with fn hash_combine(self, hasher) {
  let (tag, key) = self.tag_and_key()
  hasher.combine_string(tag)
  hasher.combine_string(key)
}

pub impl Hash for DiffDocumentKey with fn hash(self) {
  let (tag, key) = self.tag_and_key()
  let hasher = Hasher()
  hasher.combine_string(tag)
  hasher.combine_string(key)
  hasher.finalize()
}

///| The document rendered for `selection`, if it can contain hunks.
pub fn document_key_for(
  kind : DiffSideTag,
  path : String,
) -> DiffDocumentKey? {
  match kind {
    StagedTag => Some(Staged(path))
    UnstagedTag => Some(Unstaged(path))
    ConflictedTag => Some(Conflicted(path))
    HistoryTag => None
  }
}

///| Minimal tag mirroring `DiffSide` for the production of document keys
///| without importing the UI.
#derive(Eq, @debug.Debug)
pub(all) enum DiffSideTag {
  StagedTag
  UnstagedTag
  ConflictedTag
  HistoryTag
}

///| The fold states of the session, one per document
/// (GITILANTE_DIFF_FOLDING_SPEC.md sections 15-16 and 45).
pub struct FoldStateStore {
  documents : @hashmap.HashMap[DiffDocumentKey, DiffFoldState]
}

pub fn FoldStateStore::FoldStateStore() -> FoldStateStore {
  { documents: @hashmap.HashMap([]) }
}

///| The state of one document, created expanded on first use.
pub fn FoldStateStore::for_document(
  self : FoldStateStore,
  key : DiffDocumentKey,
) -> DiffFoldState {
  match self.documents.get(key) {
    Some(state) => state
    None => {
      let state = DiffFoldState::DiffFoldState()
      self.documents.set(key, state)
      state
    }
  }
}

///| Applies section 46: keep recognizable states, drop dead keys.
pub fn FoldStateStore::prune(
  self : FoldStateStore,
  key : DiffDocumentKey,
  diff : @mdiff.Diff,
) -> Unit {
  match self.documents.get(key) {
    Some(state) => state.prune(diff)
    None => ()
  }
}