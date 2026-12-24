// Unit tests for clipboard payload construction, mirroring the Rust inline
// tests.

test "diff_requires_exact_utf8" {
  assert_eq(@clipboard.diff_text(b"+valid\n"), Ok("+valid\n"))
  assert_true(@clipboard.diff_text(b"+bad\xff\n") is Err(_))
  assert_eq(
    @clipboard.payload(@clipboard.Text("selected text"), "/repo"),
    Ok(("selected text", "Text copied")),
  )
}

test "payload_uses_current_path_and_rejects_invalid_diff" {
  let cases = [
    (b"diff --git a/a b/a\n--- a/a\n+++ b/a\n@@ -1 +1 @@\n-a\n+b\n", "a"),
    (b"diff --git a/a b/b\nrename from a\nrename to b\n", "b"),
    (b"diff --git a/a b/a\ndeleted file mode 100644\n--- a/a\n+++ /dev/null\n@@ -1 +0,0 @@\n-a\n", "a"),
    (b"diff --git a/a b/b\nnew file mode 100644\n--- /dev/null\n+++ b/b\n@@ -0,0 +1 @@\n+b\n", "b"),
  ]
  for (raw, expected) in cases {
    let file = @diff.parse(raw).unwrap().files[0]
    let path = file.path().unwrap()
    assert_eq(@clipboard.payload(@clipboard.Path(path), "/repo").unwrap().0, expected)
    assert_eq(
      @clipboard.payload(@clipboard.AbsolutePath(path), "/repo").unwrap(),
      ("/repo/\{expected}", "Absolute path copied"),
    )
    assert_eq(
      @clipboard.payload(@clipboard.FileDiff(file), "/repo").unwrap().0,
      @utf8.decode(raw).to_string(),
    )
  }
  let file = @diff.parse(
    b"diff --git a/a b/a\n--- a/a\n+++ b/a\n@@ -1 +1 @@\n-a\n+bad\xff\n",
  ).unwrap().files[0]
  assert_true(
    @clipboard.payload(@clipboard.FileDiff(file), "/repo") is Err("Diff cannot be copied as text"),
  )
}

test "formats_full_commit_info" {
  let commit : @mcommit.Commit = {
    oid: "abcdef0123456789",
    parents: [],
    author_name: "Alice",
    author_email: "alice@example.com",
    author_time: 0L,
    subject: "Fix search",
  }
  assert_eq(
    @clipboard.commit_info(commit),
    "Commit: abcdef0123456789\nSubject: Fix search\nAuthor: Alice <alice@example.com>",
  )
  assert_eq(
    @clipboard.payload(@clipboard.CommitSha(commit), "/repo").unwrap().0,
    commit.oid,
  )
  let bare : @mcommit.Commit = {
    oid: commit.oid,
    parents: [],
    author_name: commit.author_name,
    author_email: "",
    author_time: 0L,
    subject: "",
  }
  assert_eq(
    @clipboard.commit_info(bare),
    "Commit: abcdef0123456789\nSubject: \nAuthor: Alice",
  )
}
