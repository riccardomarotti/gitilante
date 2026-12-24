// Unit tests for patch reconstruction, mirroring the Rust inline tests.

test "copies_all_hunks_without_gutter_or_rendering" {
  let raw = b"diff --git a/a.txt b/a.txt\nindex 111..222 100644\n--- a/a.txt\n+++ b/a.txt\n@@ -1 +1 @@\n-old\n+new\n@@ -10 +10 @@\n-left\n+right\n"
  let diff = @diff.parse(raw).unwrap()
  assert_eq(@patch.file_patch(diff.files[0]), raw)
  let hunk = @patch.single_hunk_patch(diff.files[0], diff.files[0].hunks[1])
  assert_false(@utf8.decode_lossy(hunk).contains("-old"))
  assert_true(@utf8.decode_lossy(hunk).contains("+right"))
}

test "preserves_special_headers_and_no_newline_marker" {
  let cases = [
    b"diff --git a/a b/a\nnew file mode 100644\n--- /dev/null\n+++ b/a\n@@ -0,0 +1 @@\n+x\n",
    b"diff --git a/a b/a\ndeleted file mode 100644\n--- a/a\n+++ /dev/null\n@@ -1 +0,0 @@\n-x\n",
    b"diff --git a/a b/b\nsimilarity index 100%\nrename from a\nrename to b\n",
    b"diff --git a/a b/a\nold mode 100644\nnew mode 100755\n",
    b"diff --git a/a b/a\nindex 111..222 100644\nBinary files a/a and b/a differ\n",
    b"diff --git a/a b/a\n--- a/a\n+++ b/a\n@@ -1 +1 @@\n-old\n\\ No newline at end of file\n+new\n\\ No newline at end of file\n",
  ]
  for raw in cases {
    let diff = @diff.parse(raw).unwrap()
    assert_eq(@patch.file_patch(diff.files[0]), raw)
  }
}
