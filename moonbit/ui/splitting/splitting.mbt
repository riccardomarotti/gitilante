// Per-document UI state for presented split hunks.
//
// The Git diff remains untouched; this store only remembers which original
// hunk keys should be expanded into synthetic children during rendering.

///| Split state for each displayed diff document.
pub struct SplitStateStore {
  documents : @hashmap.HashMap[@folding.DiffDocumentKey, @hashset.HashSet[@folding.HunkFoldKey]]
}

pub fn SplitStateStore::SplitStateStore() -> SplitStateStore {
  { documents: @hashmap.HashMap([]) }
}

///| Whether this original Git hunk is currently presented as children.
pub fn SplitStateStore::is_split(
  self : SplitStateStore,
  document : @folding.DiffDocumentKey,
  key : @folding.HunkFoldKey,
) -> Bool {
  match self.documents.get(document) {
    Some(keys) => keys.contains(key)
    None => false
  }
}

///| Toggles the original hunk between its Git presentation and split parts.
pub fn SplitStateStore::toggle(
  self : SplitStateStore,
  document : @folding.DiffDocumentKey,
  key : @folding.HunkFoldKey,
) -> Unit {
  match self.documents.get(document) {
    Some(keys) =>
      if keys.contains(key) {
        keys.remove(key)
      } else {
        keys.insert(key)
      }
    None => {
      let keys : @hashset.HashSet[@folding.HunkFoldKey] = @hashset.HashSet([])
      keys.insert(key)
      self.documents.set(document, keys)
    }
  }
}

///| Split keys for one document, or an empty set when none are split.
pub fn SplitStateStore::keys(
  self : SplitStateStore,
  document : @folding.DiffDocumentKey,
) -> @hashset.HashSet[@folding.HunkFoldKey] {
  match self.documents.get(document) {
    Some(keys) => keys
    None => @hashset.HashSet([])
  }
}

///| Drops split state whose original hunk no longer exists in the raw diff.
pub fn SplitStateStore::prune(
  self : SplitStateStore,
  document : @folding.DiffDocumentKey,
  raw_diff : @mdiff.Diff,
) -> Unit {
  let live : @hashset.HashSet[@folding.HunkFoldKey] = @hashset.HashSet([])
  for file in raw_diff.files {
    for hunk in file.hunks {
      if @hunk_split.can_split(file, hunk) {
        live.insert(@folding.HunkFoldKey::from_hunk(file, hunk))
      }
    }
  }
  match self.documents.get(document) {
    Some(keys) => {
      let dead : Array[@folding.HunkFoldKey] = []
      for key in keys.iter() {
        if !live.contains(key) {
          dead.push(key)
        }
      }
      for key in dead {
        keys.remove(key)
      }
      if keys.length() == 0 {
        self.documents.remove(document)
      }
    }
    None => ()
  }
}
