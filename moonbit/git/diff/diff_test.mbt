// Unit tests for the unified diff parser, mirroring the inline tests of the
// Rust reference implementation.

let single_hunk : Bytes = b"diff --git a/f.txt b/f.txt\nindex 71d74e4..0a5e6d0 100644\n--- a/f.txt\n+++ b/f.txt\n@@ -1,5 +1,5 @@\n a\n \n-b\n+B\n c\n"
let multi_hunk : Bytes = b"diff --git a/multi.txt b/multi.txt\nindex b03757e..00d2adf 100644\n--- a/multi.txt\n+++ b/multi.txt\n@@ -5,7 +5,7 @@ d\n e\n f\n g\n-h\n+CHANGED\n i\n j\n k\n@@ -13,4 +13,4 @@ l\n m\n n\n o\n-p\n+P\n"

test "parses_single_hunk" {
  let diff = @diff.parse(single_hunk).unwrap()
  assert_eq(diff.files.length(), 1)
  let file = diff.files[0]
  assert_eq(file.old_path, Some("f.txt"))
  assert_eq(file.new_path, Some("f.txt"))
  assert_eq(file.status, @m.Modified)
  assert_false(file.binary)
  assert_eq(file.hunks.length(), 1)
  let hunk = file.hunks[0]
  assert_eq((hunk.old_start, hunk.old_count), (1, 5))
  assert_eq((hunk.new_start, hunk.new_count), (1, 5))
  assert_eq(hunk.header, b"@@ -1,5 +1,5 @@")
  assert_eq(hunk.lines.length(), 5)
  assert_eq(hunk.lines[0].kind, @m.Context)
  assert_eq(hunk.lines[2].kind, @m.Deletion)
  assert_eq(hunk.lines[3].kind, @m.Addition)
  assert_eq(hunk.lines[3].content, b"B")
}

test "parses_multiple_hunks_and_keeps_the_section_heading" {
  let diff = @diff.parse(multi_hunk).unwrap()
  let file = diff.files[0]
  assert_eq(file.hunks.length(), 2)
  assert_eq((file.hunks[0].old_start, file.hunks[0].new_start), (5, 5))
  assert_eq((file.hunks[1].old_start, file.hunks[1].new_start), (13, 13))
  assert_eq(file.hunks[1].header, b"@@ -13,4 +13,4 @@ l")
}

test "parses_added_and_deleted_files" {
  let added = @diff.parse(
    b"diff --git a/new.txt b/new.txt\nnew file mode 100644\nindex 0000000..7898192\n--- /dev/null\n+++ b/new.txt\n@@ -0,0 +1,2 @@\n+x\n+y\n",
  ).unwrap()
  let file = added.files[0]
  assert_eq(file.status, @m.Added)
  assert_eq(file.old_path, None)
  assert_eq(file.new_path, Some("new.txt"))
  assert_eq((file.hunks[0].old_start, file.hunks[0].old_count), (0, 0))
  let deleted = @diff.parse(
    b"diff --git a/gone.txt b/gone.txt\ndeleted file mode 100644\nindex 7898192..0000000\n--- a/gone.txt\n+++ /dev/null\n@@ -1 +0,0 @@\n-x\n",
  ).unwrap()
  let file = deleted.files[0]
  assert_eq(file.status, @m.Deleted)
  assert_eq(file.old_path, Some("gone.txt"))
  assert_eq(file.new_path, None)
}

test "parses_pure_rename_without_hunks" {
  let diff = @diff.parse(
    b"diff --git a/old name.txt b/new name.txt\nsimilarity index 100%\nrename from old name.txt\nrename to new name.txt\n",
  ).unwrap()
  let file = diff.files[0]
  assert_eq(file.status, @m.Renamed)
  assert_eq(file.old_path, Some("old name.txt"))
  assert_eq(file.new_path, Some("new name.txt"))
  assert_true(file.hunks.is_empty())
}

test "parses_no_newline_marker" {
  let diff = @diff.parse(
    b"diff --git a/f.txt b/f.txt\nindex 7898192..7061c57 100644\n--- a/f.txt\n+++ b/f.txt\n@@ -1 +1 @@\n-one\n\\ No newline at end of file\n+two\n\\ No newline at end of file\n",
  ).unwrap()
  let hunk = diff.files[0].hunks[0]
  assert_eq(hunk.lines.length(), 4)
  assert_eq(hunk.lines[1].kind, @m.NoNewlineMarker)
  assert_eq(hunk.lines[3].kind, @m.NoNewlineMarker)
}

test "parses_mode_change_without_hunks" {
  let diff = @diff.parse(b"diff --git a/script.sh b/script.sh\nold mode 100644\nnew mode 100755\n").unwrap()
  let file = diff.files[0]
  assert_eq(file.status, @m.ModeChanged)
  assert_eq(file.old_path, Some("script.sh"))
  assert_true(file.hunks.is_empty())
}

test "parses_binary_diff_and_its_paths" {
  let diff = @diff.parse(
    b"diff --git a/binary file with spaces.bin b/binary file with spaces.bin\nnew file mode 100644\nindex 0000000..8352675\nBinary files /dev/null and b/binary file with spaces.bin differ\n",
  ).unwrap()
  let file = diff.files[0]
  assert_true(file.binary)
  assert_eq(file.status, @m.Added)
  assert_eq(file.new_path, Some("binary file with spaces.bin"))
}

test "strips_the_disambiguation_tab_and_unquotes_paths" {
  let diff = @diff.parse(
    b"diff --git \"a/caf\\303\\251 \\342\\230\\203.txt\" \"b/caf\\303\\251 \\342\\230\\203.txt\"\nindex 7898192..6178079 100644\n--- \"a/caf\\303\\251 \\342\\230\\203.txt\"\t\n+++ \"b/caf\\303\\251 \\342\\230\\203.txt\"\t\n@@ -1 +1 @@\n-a\n+b\n",
  ).unwrap()
  assert_eq(diff.files[0].new_path, Some("caf\u{e9} \u{2603}.txt"))
  let diff = @diff.parse(
    b"diff --git a/my file.txt b/my file.txt\nindex 7898192..6178079 100644\n--- a/my file.txt\t\n+++ b/my file.txt\t\n@@ -1 +1 @@\n-a\n+b\n",
  ).unwrap()
  assert_eq(diff.files[0].old_path, Some("my file.txt"))
}

test "hunk_header_omitted_counts_mean_one" {
  let diff = @diff.parse(
    b"diff --git a/f b/f\n--- a/f\n+++ b/f\n@@ -3 +3 @@ fn f() {\n-x\n+y\n",
  ).unwrap()
  let hunk = diff.files[0].hunks[0]
  assert_eq((hunk.old_start, hunk.old_count), (3, 1))
  assert_eq((hunk.new_start, hunk.new_count), (3, 1))
}

test "deletion_lines_look_like_headers_are_still_hunk_lines" {
  // `-` + `- x` produces a line that starts with `--- `.
  let diff = @diff.parse(
    b"diff --git a/f b/f\n--- a/f\n+++ b/f\n@@ -1 +1 @@\n--- x\n+-- y\n",
  ).unwrap()
  let hunk = diff.files[0].hunks[0]
  assert_eq(hunk.lines[0].kind, @m.Deletion)
  assert_eq(hunk.lines[0].content, b"-- x")
  assert_eq(hunk.lines[1].kind, @m.Addition)
}

test "empty_context_lines_without_marker_are_tolerated" {
  let diff = @diff.parse(
    b"diff --git a/f b/f\n--- a/f\n+++ b/f\n@@ -1,3 +1,3 @@\n a\n\n-b\n",
  ).unwrap()
  let hunk = diff.files[0].hunks[0]
  assert_eq(hunk.lines[1].kind, @m.Context)
  assert_eq(hunk.lines[1].content, b"")
}

test "parses_combined_diffs_of_conflicted_files" {
  let diff = @diff.parse(
    b"diff --cc f.txt\nindex af70335,f794161..0000000\n--- a/f.txt\n+++ b/f.txt\n@@@ -1,3 -1,3 +1,7 @@@\n  a\n++<<<<<<< HEAD\n +MAIN\n++=======\n+ SIDE\n++>>>>>>> side\n  c\n",
  ).unwrap()
  let file = diff.files[0]
  assert_eq(file.path(), Some("f.txt"))
  assert_eq(file.hunks.length(), 1)
  let hunk = file.hunks[0]
  assert_eq((hunk.old_start, hunk.old_count), (1, 3))
  assert_eq((hunk.new_start, hunk.new_count), (1, 7))
  assert_eq(hunk.header, b"@@@ -1,3 -1,3 +1,7 @@@")
  // Two markers per line (one per parent) before the content.
  assert_eq(hunk.lines.length(), 7)
  assert_eq(hunk.lines[0].kind, @m.Context)
  assert_eq(hunk.lines[0].content, b"a")
  assert_eq(hunk.lines[1].kind, @m.Addition)
  assert_eq(hunk.lines[1].content, b"<<<<<<< HEAD")
  assert_eq(hunk.lines[2].content, b"MAIN")
  assert_eq(hunk.lines[4].content, b"SIDE")
  assert_eq(hunk.lines[6].kind, @m.Context)
  assert_eq(hunk.lines[6].content, b"c")
}

test "unmerged_star_records_are_skipped" {
  let diff = @diff.parse(b"* Unmerged path f.txt\n").unwrap()
  assert_true(diff.is_empty())
}

test "empty_input_is_an_empty_diff" {
  let diff = @diff.parse(b"").unwrap()
  assert_true(diff.is_empty())
}

test "malformed_input_reports_an_error" {
  assert_true(is_error(@diff.parse(b"garbage\n")))
  assert_true(is_error(@diff.parse(b"diff --git a/f b/f\n@@ bogus\n")))
  assert_true(
    is_error(
      @diff.parse(b"diff --git a/f b/f\n--- a/f\n+++ b/f\n@@ -1 +1 @@\ngarbage in hunk\n"),
    ),
  )
}

test "unquote_handles_escapes_and_octal" {
  let diff = @diff.parse(
    b"diff --git \"a/caf\\303\\251 \\\"x\\\"\\n.txt\" \"b/caf\\303\\251 \\\"x\\\"\\n.txt\"\nindex 7898192..6178079 100644\n--- \"a/caf\\303\\251 \\\"x\\\"\\n.txt\"\t\n+++ \"b/caf\\303\\251 \\\"x\\\"\\n.txt\"\t\n@@ -1 +1 @@\n-a\n+b\n",
  ).unwrap()
  assert_eq(diff.files[0].new_path, Some("caf\u{e9} \"x\"\n.txt"))
}

///| True when a result is an error.
fn[T] is_error(result : Result[T, String]) -> Bool {
  match result {
    Err(_) => true
    Ok(_) => false
  }
}