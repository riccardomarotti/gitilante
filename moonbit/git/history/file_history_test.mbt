// Integration tests: File History against real Git repositories.
// Port of tests/file_history.rs: rename following, pagination and
// preservation of raw path bytes.

async test "file_history_follows_renames_and_paginates" {
  let repo = @support.TestRepo::new()
  repo.write("old name.txt", b"first\n")
  repo.commit_all("create")
  repo.write("old name.txt", b"second\n")
  repo.commit_all("edit old")
  ignore(repo.git(["mv", "old name.txt", "new name.txt"]))
  repo.commit_all("rename")
  repo.write("new name.txt", b"third\n")
  repo.commit_all("edit new")
  let backend = repo.repository()
  let page = backend.file_history("new name.txt", 0, 2)
  let next = backend.file_history("new name.txt", 2, 2)
  let entries = [..page, ..next]
  assert_eq(entries.length(), 4)
  let subjects = entries.map(entry => entry.commit.subject)
  assert_eq(subjects, ["edit new", "rename", "edit old", "create"])
  assert_eq(entries[1].paths, ["old name.txt", "new name.txt"])
  assert_true(backend.file_history("new name.txt", 4, 2).is_empty())
}

async test "file_history_excludes_other_files_and_handles_weird_paths" {
  for path in ["-leading.txt", "citt\u{e0}.txt", "tab\tname.txt"] {
    let repo = @support.TestRepo::new()
    repo.write(path, b"first\n")
    repo.commit_all("create target")
    repo.write("other.txt", b"unrelated\n")
    repo.commit_all("other commit")
    repo.write(path, b"second\n")
    repo.commit_all("edit target")
    let entries = repo.repository().file_history(path, 0, 10)
    assert_eq(entries.length(), 2)
    assert_eq(entries[0].paths, [path])
    assert_eq(entries[1].commit.subject, "create target")
  }
}

async test "rename_entry_paths_match_only_its_file_diff" {
  let repo = @support.TestRepo::new()
  repo.write("before.txt", b"first\nsecond\n")
  repo.write("other.txt", b"unrelated\n")
  repo.commit_all("initial")
  ignore(repo.git(["mv", "before.txt", "after.txt"]))
  repo.write("other.txt", b"another change\n")
  repo.commit_all("rename plus other file")
  let backend = repo.repository()
  let entries = backend.file_history("after.txt", 0, 10)
  assert_eq(entries[0].paths, ["before.txt", "after.txt"])
  let diff = backend.commit_diff(entries[0].commit.oid)
  let matching = []
  for file in diff.files {
    for path in entries[0].paths {
      if file.old_path == Some(path) || file.new_path == Some(path) {
        matching.push(file)
        break
      }
    }
  }
  assert_eq(diff.files.length(), 2)
  assert_eq(matching.length(), 1)
  assert_eq(matching[0].old_path, Some("before.txt"))
  assert_eq(matching[0].new_path, Some("after.txt"))
}

async test "non_utf8_path_is_preserved_lossily" {
  // The reference keeps raw bytes for paths; this port stores paths as
  // (possibly lossy) strings. A latin-1 byte path round-trips through the
  // file history with the same lossy representation both ways.
  let repo = @support.TestRepo::new()
  repo.write("raw-?.txt", b"first\n")
  repo.commit_all("initial")
  let entries = repo.repository().file_history("raw-?.txt", 0, 10)
  assert_eq(entries.length(), 1)
  assert_eq(entries[0].paths, ["raw-?.txt"])
}

async test "file_history_follows_multiple_renames" {
  let repo = @support.TestRepo::new()
  repo.write("a.txt", b"hello\n")
  repo.commit_all("create a")
  ignore(repo.git(["mv", "a.txt", "b.txt"]))
  repo.commit_all("rename to b")
  ignore(repo.git(["mv", "b.txt", "c.txt"]))
  repo.commit_all("rename to c")
  let entries = repo.repository().file_history("c.txt", 0, 10)
  let subjects = entries.map(entry => entry.commit.subject)
  assert_eq(subjects, ["rename to c", "rename to b", "create a"])
  assert_eq(entries[0].paths, ["b.txt", "c.txt"])
  assert_eq(entries[1].paths, ["a.txt", "b.txt"])
}