// Unit tests for the split state store, mirroring the Rust inline test
// (GITILANTE_SPLIT_HUNK_SPEC.md).

fn line(kind : @mdiff.DiffLineKind, text : String) -> @mdiff.DiffLine {
  { kind, content: @utf8.encode(text), intraline: [] }
}

fn split_diff() -> @mdiff.Diff {
  let result : @mdiff.Diff = {
    files: [
      {
        header: b"diff --git a/a.rs b/a.rs",
        metadata: [],
        old_path: Some("a.rs"),
        new_path: Some("a.rs"),
        status: @mdiff.Modified,
        binary: false,
        hunks: [
          {
            old_start: 1,
            old_count: 3,
            new_start: 1,
            new_count: 3,
            header: b"@@ -1,3 +1,3 @@",
            lines: [
              line(@mdiff.Deletion, "old one\n"),
              line(@mdiff.Addition, "new one\n"),
              line(@mdiff.Context, "context\n"),
              line(@mdiff.Deletion, "old two\n"),
              line(@mdiff.Addition, "new two\n"),
            ],
          },
        ],
      },
    ],
  }
  result
}

test "split_state_is_document_scoped_toggleable_and_pruned_from_raw_diff" {
  let diff = split_diff()
  let file = diff.files[0]
  let key = @folding.HunkFoldKey::from_hunk(file, file.hunks[0])
  let document = @folding.Staged("a.rs")
  let other_document = @folding.Unstaged("a.rs")
  let store = @splitting.SplitStateStore::SplitStateStore()
  store.toggle(document, key)
  assert_true(store.is_split(document, key))
  assert_false(store.is_split(other_document, key))
  store.prune(document, diff)
  assert_true(store.is_split(document, key))
  store.toggle(document, key)
  assert_false(store.is_split(document, key))
  store.toggle(document, key)
  store.prune(document, @mdiff.Diff::Diff())
  assert_false(store.is_split(document, key))
}