// Integration tests: historical hunk revert against real Git repositories
// (SPEC §18). Port of tests/revert.rs: reverting a hunk of a recent commit
// must leave a plain local modification without creating commits, and a hunk
// that no longer applies must change nothing at all.

async test "revert_hunk_of_a_recent_commit_leaves_a_local_modification" {
  let repo = @support.TestRepo::new()
  repo.write("multi.txt", @support.numbered_lines(30))
  repo.commit_all("initial")
  repo.write("multi.txt", @support.changed_lines(30, [("line5\n", "CHANGED5\n"), ("line25\n", "CHANGED25\n")]))
  repo.commit_all("the change to revert")
  let head = repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string()
  let backend = repo.repository()
  let diff = backend.commit_diff(head)
  let commit_file = @support.file_of(diff, "multi.txt")
  assert_eq(commit_file.hunks.length(), 2)
  // Revert only the second hunk (acceptance scenario F).
  backend.revert_commit_hunk(commit_file, commit_file.hunks[1])
  // No commit is created and nothing is staged (SPEC section 18).
  assert_eq(repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string(), head)
  assert_true(repo.git_bytes(["diff", "--cached"]).is_empty())
  // The result is a plain local modification of just that region.
  let worktree = @utf8.decode_lossy(repo.git_bytes(["diff"]))
  assert_true(worktree.contains("-CHANGED25"))
  assert_true(worktree.contains("+line25"))
  assert_false(worktree.contains("CHANGED5"))
  let content = @utf8.decode_lossy(repo.read("multi.txt"))
  assert_true(content.contains("line25\n"))
  assert_true(content.contains("CHANGED5\n"))
}

async test "revert_hunk_fails_when_the_file_changed_since_the_commit" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"a\nb\nc\n")
  repo.commit_all("initial")
  repo.write("f.txt", b"a\nB\nc\n")
  repo.commit_all("the change to revert")
  let head = repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string()
  // The same region changes locally after the commit.
  repo.write("f.txt", b"a\nB local\nc\n")
  let before = repo.read("f.txt")
  let diff_before = repo.git_bytes(["diff"])
  let backend = repo.repository()
  let diff = backend.commit_diff(head)
  let commit_file = @support.file_of(diff, "f.txt")
  try {
    backend.revert_commit_hunk(commit_file, commit_file.hunks[0])
    fail("expected HunkCannotBeReverted")
  } catch {
    @error.HunkCannotBeReverted(_) => ()
    err => fail("expected HunkCannotBeReverted, got \{err.to_string()}")
  }
  // Nothing changed at all (acceptance scenario G).
  assert_eq(repo.read("f.txt"), before)
  assert_true(repo.git_bytes(["diff", "--cached"]).is_empty())
  assert_eq(repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string(), head)
  assert_eq(repo.git_bytes(["diff"]), diff_before)
}

async test "revert_preserves_unrelated_local_changes" {
  let repo = @support.TestRepo::new()
  repo.write("multi.txt", @support.numbered_lines(30))
  repo.commit_all("initial")
  repo.write("multi.txt", @support.changed_lines(30, [("line5\n", "CHANGED5\n")]))
  repo.commit_all("the change to revert")
  // A local change in an unrelated region.
  repo.write("multi.txt", @support.changed_lines(30, [("line5\n", "CHANGED5\n"), ("line25\n", "LOCAL25\n")]))
  let head = repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string()
  let backend = repo.repository()
  let diff = backend.commit_diff(head)
  let commit_file = @support.file_of(diff, "multi.txt")
  backend.revert_commit_hunk(commit_file, commit_file.hunks[0])
  // Both the revert and the local change are local modifications.
  let worktree = @utf8.decode_lossy(repo.git_bytes(["diff"]))
  assert_true(worktree.contains("-CHANGED5"))
  assert_true(worktree.contains("+line5"))
  assert_true(worktree.contains("+LOCAL25"))
  let content = @utf8.decode_lossy(repo.read("multi.txt"))
  assert_true(content.contains("line5\n"))
  assert_true(content.contains("LOCAL25\n"))
}

async test "revert_hunk_with_a_weird_filename" {
  let repo = @support.TestRepo::new()
  repo.write("weird\n\tcaf\u{e9}.txt", b"a\nb\nc\n")
  repo.commit_all("initial")
  repo.write("weird\n\tcaf\u{e9}.txt", b"a\nB\nc\n")
  repo.commit_all("the change to revert")
  let head = repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string()
  let backend = repo.repository()
  let diff = backend.commit_diff(head)
  let commit_file = @support.file_of(diff, "weird\n\tcaf\u{e9}.txt")
  backend.revert_commit_hunk(commit_file, commit_file.hunks[0])
  assert_eq(repo.read("weird\n\tcaf\u{e9}.txt"), b"a\nb\nc\n")
  let worktree = repo.working_tree_diff()
  assert_eq(worktree.files.length(), 1)
}