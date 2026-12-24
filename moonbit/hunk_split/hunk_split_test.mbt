// Unit tests for hunk splitting, mirroring the Rust inline tests
// (GITILANTE_SPLIT_HUNK_SPEC.md).

fn line(kind : @m.DiffLineKind, content : Bytes) -> @m.DiffLine {
  let result : @m.DiffLine = { kind, content, intraline: [{ start: 0, end: 1 }] }
  result
}

fn make_file(
  status : @m.FileStatus,
  binary : Bool,
  metadata : Array[Bytes],
) -> @m.FileDiff {
  let result : @m.FileDiff = {
    header: b"diff --git a/file.rs b/file.rs",
    metadata,
    old_path: Some("file.rs"),
    new_path: Some("file.rs"),
    status,
    binary,
    hunks: [],
  }
  result
}

fn make_hunk(lines : Array[@m.DiffLine]) -> @m.Hunk {
  let mut old_count = 0
  let mut new_count = 0
  for line in lines {
    match line.kind {
      Context => {
        old_count += 1
        new_count += 1
      }
      Deletion => old_count += 1
      Addition => new_count += 1
      NoNewlineMarker => ()
    }
  }
  let header_text = "@@ -10,\{old_count} +10,\{new_count} @@ fn work()\n"
  let result : @m.Hunk = {
    old_start: 10,
    old_count,
    new_start: 10,
    new_count,
    header: @utf8.encode(header_text),
    lines,
  }
  result
}

fn two_blocks() -> @m.Hunk {
  make_hunk(
    [
      line(@m.Context, b"before\n"),
      line(@m.Deletion, b"old A\n"),
      line(@m.Addition, b"new A\n"),
      line(@m.Context, b"between\n"),
      line(@m.Deletion, b"old B\n"),
      line(@m.Addition, b"new B\n"),
      line(@m.Context, b"after\n"),
    ],
  )
}

test "one_change_block_and_adjacent_replacements_are_not_splittable" {
  let file = make_file(@m.Modified, false, [])
  let one = make_hunk([
    line(@m.Deletion, b"old\n"),
    line(@m.Addition, b"new\n"),
  ])
  let adjacent = make_hunk([
    line(@m.Deletion, b"old A\n"),
    line(@m.Addition, b"new A\n"),
    line(@m.Deletion, b"old B\n"),
    line(@m.Addition, b"new B\n"),
  ])
  assert_false(@split.can_split(file, one))
  assert_false(@split.can_split(file, adjacent))
}

test "context_separated_change_blocks_split_with_valid_coordinates_and_heading" {
  let file = make_file(@m.Modified, false, [])
  let original = two_blocks()
  let parts = @split.split(file, original).unwrap()
  assert_eq(parts.length(), 2)
  assert_eq(parts[0].index, 1)
  assert_eq(parts[0].total, 2)
  assert_eq(parts[1].index, 2)
  assert_eq(parts[1].total, 2)
  assert_eq((parts[0].hunk.old_start, parts[0].hunk.old_count), (10, 3))
  assert_eq((parts[0].hunk.new_start, parts[0].hunk.new_count), (10, 3))
  assert_eq((parts[1].hunk.old_start, parts[1].hunk.old_count), (12, 3))
  assert_eq((parts[1].hunk.new_start, parts[1].hunk.new_count), (12, 3))
  for part in parts {
    assert_true(part.hunk.header.has_suffix(b" fn work()\n"))
    assert_true(part.hunk.lines.any(line => line.kind == @m.Context))
    assert_true(part.hunk.header.has_prefix(b"@@ -"))
    let patch = @patch.single_hunk_patch(file, part.hunk)
    let patch_text = @utf8.decode_lossy(patch)
    let header_text = @utf8.decode_lossy(part.hunk.header)
    assert_true(patch_text.contains(header_text))
    if part.index == 1 {
      assert_true(patch_text.contains("+new A"))
      assert_false(patch_text.contains("+new B"))
    } else {
      assert_true(patch_text.contains("+new B"))
      assert_false(patch_text.contains("+new A"))
    }
  }
  let whole_file : @m.FileDiff = {
    header: file.header,
    metadata: file.metadata.copy(),
    old_path: file.old_path,
    new_path: file.new_path,
    status: file.status,
    binary: file.binary,
    hunks: [original],
  }
  let whole_patch = @utf8.decode_lossy(@patch.file_patch(whole_file))
  assert_true(whole_patch.contains("+new A"))
  assert_true(whole_patch.contains("+new B"))
  // The original hunk is not mutated.
  let reference = two_blocks()
  assert_eq(original.header, reference.header)
  assert_eq(original.lines.length(), reference.lines.length())
}

test "three_blocks_keep_raw_bytes_and_additions_deletions" {
  let file = make_file(@m.Modified, false, [])
  let original = make_hunk([
    line(@m.Deletion, b"old\xff A\n"),
    line(@m.Addition, b"new\xfe A\n"),
    line(@m.Context, b"gap one\n"),
    line(@m.Addition, b"insert B\n"),
    line(@m.Context, b"gap two\n"),
    line(@m.Deletion, b"remove C\n"),
  ])
  let parts = @split.split(file, original).unwrap()
  assert_eq(parts.length(), 3)
  let mut additions = 0
  let mut deletions = 0
  for part in parts {
    let stats = part.hunk.stats()
    additions += stats.additions
    deletions += stats.deletions
  }
  assert_eq(additions, 2)
  assert_eq(deletions, 2)
  assert_eq(parts[0].hunk.lines[0].content, b"old\xff A\n")
  assert_eq(parts[0].hunk.lines[0].intraline, original.lines[0].intraline)
  assert_eq(parts[1].hunk.lines[1].content, b"insert B\n")
  assert_eq(parts[2].hunk.lines[1].content, b"remove C\n")
}

test "rejects_unsupported_files_and_no_newline_markers" {
  let base_hunk = two_blocks()
  for status in [@m.Added, @m.Deleted, @m.Renamed, @m.Copied, @m.ModeChanged] {
    assert_false(@split.can_split(make_file(status, false, []), base_hunk))
  }
  assert_false(@split.can_split(make_file(@m.Modified, true, []), base_hunk))
  assert_false(
    @split.can_split(make_file(@m.Modified, false, [b"old mode 100644"]), base_hunk),
  )
  let no_newline = make_hunk([
    line(@m.Deletion, b"old\n"),
    line(@m.NoNewlineMarker, b"\\ No newline at end of file"),
    line(@m.Context, b"gap\n"),
    line(@m.Addition, b"new\n"),
  ])
  assert_false(@split.can_split(make_file(@m.Modified, false, []), no_newline))
  let combined : @m.Hunk = {
    old_start: base_hunk.old_start,
    old_count: base_hunk.old_count,
    new_start: base_hunk.new_start,
    new_count: base_hunk.new_count,
    header: b"@@@ -1,2 -1,2 +1,2 @@@",
    lines: base_hunk.lines.copy(),
  }
  assert_false(@split.can_split(make_file(@m.Modified, false, []), combined))
}