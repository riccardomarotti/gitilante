// Integration tests: history and commit diffs against real Git repositories.
// Port of tests/history.rs (SPEC.md section 32 cases 17-18): incremental
// loading, merge commits, root commits, Unicode metadata, weird pathnames.

async test "history_lists_commits_with_metadata" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"one\n")
  repo.commit_all("first commit")
  repo.write("f.txt", b"one\ntwo\n")
  repo.commit_all("second commit")
  repo.write("f.txt", b"one\ntwo\nthree\n")
  repo.commit_all("third commit")
  let backend = repo.repository()
  let commits = backend.history(0, 10)
  // Newest first, verified against Git itself.
  assert_eq(commits.length(), 3)
  let expected : Array[String] = []
  for line in @utf8.decode_lossy(repo.git_bytes(["rev-list", "HEAD"])).split("\n") {
    if line != "" {
      expected.push(line.to_string())
    }
  }
  let oids = commits.map(commit => commit.oid)
  assert_eq(oids, expected)
  assert_eq(commits[0].subject, "third commit")
  assert_eq(commits[2].subject, "first commit")
  assert_eq(commits[0].author_name, "Gitilante Test")
  assert_eq(commits[0].author_email, "test@gitilante.invalid")
  assert_true(commits[0].author_time > 0L)
  assert_eq(commits[0].parents, [expected[1]])
  assert_true(commits[2].parents.is_empty())
}

async test "history_is_loaded_in_blocks" {
  let repo = @support.TestRepo::new()
  for number in 1..=5 {
    repo.write("f.txt", @utf8.encode("content \{number}\n"))
    repo.commit_all("commit \{number}")
  }
  let backend = repo.repository()
  let first = backend.history(0, 2)
  assert_eq(first.length(), 2)
  assert_eq(first[0].subject, "commit 5")
  assert_eq(first[1].subject, "commit 4")
  let second = backend.history(2, 2)
  assert_eq(second.length(), 2)
  assert_eq(second[0].subject, "commit 3")
  assert_eq(second[1].subject, "commit 2")
  let last = backend.history(4, 2)
  assert_eq(last.length(), 1)
  assert_eq(last[0].subject, "commit 1")
  // Beyond the end of history: empty block.
  assert_true(backend.history(5, 2).is_empty())
}

async test "history_of_a_repository_without_commits_is_empty" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"one\n")
  let backend = repo.repository()
  assert_true(backend.history(0, 10).is_empty())
}

async test "history_of_detached_head" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"one\n")
  repo.commit_all("first commit")
  ignore(repo.git(["checkout", "-q", "--detach"]))
  let backend = repo.repository()
  let commits = backend.history(0, 10)
  assert_eq(commits.length(), 1)
  assert_eq(commits[0].subject, "first commit")
}

async test "merge_commits_record_all_parents" {
  let repo = @support.TestRepo::new()
  repo.write("base.txt", b"base\n")
  repo.commit_all("base")
  ignore(repo.git(["checkout", "-q", "-b", "side"]))
  repo.write("side.txt", b"side\n")
  repo.commit_all("side change")
  ignore(repo.git(["checkout", "-q", "main"]))
  repo.write("main.txt", b"main\n")
  repo.commit_all("main change")
  ignore(repo.git(["merge", "-q", "--no-ff", "-m", "merge side", "side"]))
  let backend = repo.repository()
  let commits = backend.history(0, 10)
  let merge = commits[0]
  assert_eq(merge.subject, "merge side")
  assert_eq(merge.parents.length(), 2)
}

async test "history_keeps_unicode_metadata" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"one\n")
  ignore(repo.git(["add", "-A"]))
  ignore(
    repo.git([
      "-c",
      "user.name=Ada Lovelace \u{2603}",
      "-c",
      "user.email=ada@esempio.it",
      "commit",
      "-q",
      "-m",
      "soggetto \u{2603} con spazi",
    ]),
  )
  let backend = repo.repository()
  let commits = backend.history(0, 10)
  assert_eq(commits[0].author_name, "Ada Lovelace \u{2603}")
  assert_eq(commits[0].author_email, "ada@esempio.it")
  assert_eq(commits[0].subject, "soggetto \u{2603} con spazi")
}

async test "commit_diff_uses_the_same_diff_model" {
  let repo = @support.TestRepo::new()
  repo.write("a.txt", b"one\ntwo\nthree\n")
  repo.write("b.txt", b"one\ntwo\nthree\n")
  repo.commit_all("initial")
  repo.write("a.txt", b"one\nTWO\nthree\n")
  repo.write("b.txt", b"one\nTWO\nthree\n")
  repo.commit_all("changes two files")
  let oid = repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string()
  let backend = repo.repository()
  let diff = backend.commit_diff(oid)
  assert_eq(diff.files.length(), 2)
  for file in diff.files {
    assert_eq(file.hunks.length(), 1)
    assert_true(file.hunks[0].lines.any(line => line.content == b"TWO"))
  }
}

async test "commit_diff_of_a_root_commit_shows_added_files" {
  let repo = @support.TestRepo::new()
  repo.write("new.txt", b"x\ny\n")
  repo.commit_all("initial")
  let oid = repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string()
  let backend = repo.repository()
  let diff = backend.commit_diff(oid)
  let file = diff.files[0]
  assert_eq(file.status, @m.Added)
  assert_eq(file.old_path, None)
  assert_eq(file.new_path, Some("new.txt"))
}

async test "commit_diff_of_a_merge_commit_shows_its_changes" {
  let repo = @support.TestRepo::new()
  repo.write("base.txt", b"base\n")
  repo.commit_all("base")
  ignore(repo.git(["checkout", "-q", "-b", "side"]))
  repo.write("side.txt", b"side\n")
  repo.commit_all("side change")
  ignore(repo.git(["checkout", "-q", "main"]))
  repo.write("main.txt", b"main\n")
  repo.commit_all("main change")
  ignore(repo.git(["merge", "-q", "--no-ff", "-m", "merge side", "side"]))
  let oid = repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string()
  // A merge is reviewed as the changes it brings into its first parent:
  // the combined diff of a clean merge would be empty.
  let backend = repo.repository()
  let diff = backend.commit_diff(oid)
  assert_eq(diff.files.length(), 1)
  // The merge only brings side.txt into main.
  assert_eq(diff.files[0].path(), Some("side.txt"))
}

async test "commit_diff_patches_match_git_show_byte_for_byte" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"a\nb\nc\n")
  repo.commit_all("initial")
  repo.write("f.txt", b"a\nB\nc\n")
  repo.commit_all("one change")
  let oid = repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string()
  let backend = repo.repository()
  let diff = backend.commit_diff(oid)
  let file = diff.files[0]
  let patch = @patch.single_hunk_patch(file, file.hunks[0])
  assert_eq(
    patch,
    repo.git_bytes(["show", "--format=", "--patch", "--no-color", oid]),
  )
}

async test "commit_diff_handles_weird_pathnames" {
  let repo = @support.TestRepo::new()
  repo.write("plain.txt", b"base\n")
  repo.commit_all("initial")
  repo.write("weird\n\tcaf\u{e9}.txt", b"one\ntwo\nthree\n")
  repo.commit_all("add weird file")
  let oid = repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string()
  let backend = repo.repository()
  let diff = backend.commit_diff(oid)
  assert_eq(diff.files.length(), 1)
  assert_eq(diff.files[0].new_path, Some("weird\n\tcaf\u{e9}.txt"))
}

async test "commit_diff_of_unknown_revision_fails" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"one\n")
  repo.commit_all("initial")
  let backend = repo.repository()
  let outcome = try {
    ignore(backend.commit_diff("deadbeefdeadbeefdeadbeefdeadbeefdeadbeef"))
    Ok(())
  } catch {
    _ => Err(())
  }
  assert_true(outcome is Err(_))
}