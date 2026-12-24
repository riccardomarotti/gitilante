// Integration tests: status reading against real Git repositories.
// Port of tests/status.rs (SPEC.md section 32 scenario names).

///| Finds an entry by path, failing the test when it is missing.
fn entry(entries : Array[@m.StatusEntry], path : String) -> @m.StatusEntry raise {
  for e in entries {
    if e.path == path {
      return e
    }
  }
  fail("no status entry for \{path}")
}

async test "clean_repository_has_no_entries" {
  let repo = @support.TestRepo::new()
  repo.write("file.txt", b"one\n")
  repo.commit_all("initial")
  let status = repo.status()
  assert_true(status.entries.is_empty())
  assert_eq(status.branch.head, @m.Branch("main"))
  assert_true(status.branch.oid is Some(_))
}

async test "single_modified_file" {
  let repo = @support.TestRepo::new()
  repo.write("file.txt", b"one\n")
  repo.commit_all("initial")
  repo.write("file.txt", b"one\ntwo\n")
  let status = repo.status()
  assert_eq(status.entries.length(), 1)
  let modified = entry(status.entries, "file.txt")
  assert_eq(modified.staged_change(), None)
  assert_eq(modified.unstaged_change(), Some(@m.Modified))
}

async test "multiple_modified_files" {
  let repo = @support.TestRepo::new()
  repo.write("a.txt", b"a\n")
  repo.write("b/c.txt", b"c\n")
  repo.write("d.txt", b"d\n")
  repo.commit_all("initial")
  repo.write("a.txt", b"a\na2\n")
  repo.write("b/c.txt", b"c\nc2\n")
  repo.remove("d.txt")
  let status = repo.status()
  assert_eq(status.entries.length(), 3)
  assert_eq(entry(status.entries, "a.txt").unstaged_change(), Some(@m.Modified))
  assert_eq(entry(status.entries, "b/c.txt").unstaged_change(), Some(@m.Modified))
  assert_eq(entry(status.entries, "d.txt").unstaged_change(), Some(@m.Deleted))
  assert_eq(status.unstaged_entries().length(), 3)
}

async test "staged_and_unstaged_changes_on_the_same_file" {
  let repo = @support.TestRepo::new()
  repo.write("file.txt", b"one\n")
  repo.commit_all("initial")
  repo.write("file.txt", b"one\ntwo\n")
  ignore(repo.git(["add", "file.txt"]))
  repo.write("file.txt", b"one\ntwo\nthree\n")
  let status = repo.status()
  assert_eq(status.entries.length(), 1)
  let both = entry(status.entries, "file.txt")
  assert_eq(both.staged_change(), Some(@m.Modified))
  assert_eq(both.unstaged_change(), Some(@m.Modified))
  assert_eq(status.staged_entries().length(), 1)
  assert_eq(status.unstaged_entries().length(), 1)
}

async test "new_untracked_file" {
  let repo = @support.TestRepo::new()
  repo.write("file.txt", b"one\n")
  repo.commit_all("initial")
  repo.write("new.rs", b"fn main() {}\n")
  let status = repo.status()
  assert_eq(status.untracked_entries().length(), 1)
  let untracked = entry(status.entries, "new.rs")
  assert_true(untracked.is_untracked())
  assert_eq(untracked.staged_change(), None)
  assert_eq(untracked.unstaged_change(), None)
}

async test "staged_new_file_is_added" {
  let repo = @support.TestRepo::new()
  repo.write("file.txt", b"one\n")
  repo.commit_all("initial")
  repo.write("new.rs", b"fn main() {}\n")
  ignore(repo.git(["add", "new.rs"]))
  let status = repo.status()
  let added = entry(status.entries, "new.rs")
  assert_eq(added.staged_change(), Some(@m.Added))
  assert_eq(added.unstaged_change(), None)
  assert_eq(status.untracked_entries().length(), 0)
}

async test "deleted_file_in_the_worktree" {
  let repo = @support.TestRepo::new()
  repo.write("gone.txt", b"bye\n")
  repo.commit_all("initial")
  repo.remove("gone.txt")
  let status = repo.status()
  assert_eq(entry(status.entries, "gone.txt").unstaged_change(), Some(@m.Deleted))
}

async test "staged_deletion" {
  let repo = @support.TestRepo::new()
  repo.write("gone.txt", b"bye\n")
  repo.commit_all("initial")
  ignore(repo.git(["rm", "-q", "gone.txt"]))
  let status = repo.status()
  let deleted = entry(status.entries, "gone.txt")
  assert_eq(deleted.staged_change(), Some(@m.Deleted))
  assert_eq(deleted.unstaged_change(), None)
}

async test "renamed_file_reports_its_original_path" {
  let repo = @support.TestRepo::new()
  repo.write("old name.txt", b"content that is long enough to be detected as a rename\n")
  repo.commit_all("initial")
  ignore(repo.git(["mv", "old name.txt", "new name.txt"]))
  let status = repo.status()
  assert_eq(status.entries.length(), 1)
  let renamed = entry(status.entries, "new name.txt")
  assert_eq(renamed.orig_path, Some("old name.txt"))
  assert_eq(renamed.staged_change(), Some(@m.Renamed))
}

async test "filename_with_spaces" {
  let repo = @support.TestRepo::new()
  repo.write("my file with spaces.txt", b"one\n")
  repo.commit_all("initial")
  repo.write("my file with spaces.txt", b"one\ntwo\n")
  let status = repo.status()
  assert_eq(status.entries.length(), 1)
  assert_eq(status.entries[0].path, "my file with spaces.txt")
  assert_eq(status.entries[0].unstaged_change(), Some(@m.Modified))
}

async test "filename_with_unicode" {
  let repo = @support.TestRepo::new()
  repo.write("caf\u{e9} \u{2603}.txt", b"one\n")
  repo.commit_all("initial")
  repo.write("caf\u{e9} \u{2603}.txt", b"one\ntwo\n")
  let status = repo.status()
  assert_eq(status.entries.length(), 1)
  assert_eq(status.entries[0].path, "caf\u{e9} \u{2603}.txt")
}

async test "filename_with_newline_and_tab" {
  let repo = @support.TestRepo::new()
  repo.write("weird\n\tname.txt", b"one\n")
  repo.commit_all("initial")
  repo.write("weird\n\tname.txt", b"one\ntwo\n")
  let status = repo.status()
  assert_eq(status.entries.length(), 1)
  assert_eq(status.entries[0].path, "weird\n\tname.txt")
  assert_eq(status.entries[0].unstaged_change(), Some(@m.Modified))
}

async test "binary_file" {
  let repo = @support.TestRepo::new()
  repo.write("blob.bin", b"\x00\x01\x02\x03")
  repo.commit_all("initial")
  repo.write("blob.bin", b"\x00\x01\x02\x03\xff\xfe")
  let status = repo.status()
  assert_eq(entry(status.entries, "blob.bin").unstaged_change(), Some(@m.Modified))
}

async test "symlink_is_reported_without_crashing" {
  let repo = @support.TestRepo::new()
  repo.write("target.txt", b"target\n")
  repo.commit_all("initial")
  repo.symlink("target.txt", "link.txt")
  let status = repo.status()
  assert_true(entry(status.entries, "link.txt").is_untracked())
}

async test "mode_change_is_reported_as_modified" {
  let repo = @support.TestRepo::new()
  repo.write("script.sh", b"#!/bin/sh\n")
  repo.commit_all("initial")
  repo.chmod("script.sh", 0o755)
  let status = repo.status()
  assert_eq(entry(status.entries, "script.sh").unstaged_change(), Some(@m.Modified))
}

async test "repository_without_commits_reports_an_unborn_branch" {
  let repo = @support.TestRepo::new()
  repo.write("file.txt", b"one\n")
  let status = repo.status()
  assert_eq(status.branch.oid, None)
  assert_eq(status.branch.head, @m.Branch("main"))
  assert_true(entry(status.entries, "file.txt").is_untracked())
}

async test "detached_head" {
  let repo = @support.TestRepo::new()
  repo.write("file.txt", b"one\n")
  repo.commit_all("initial")
  ignore(repo.git(["checkout", "-q", "--detach"]))
  repo.write("file.txt", b"one\ntwo\n")
  let status = repo.status()
  assert_eq(status.branch.head, @m.Detached)
  assert_true(status.branch.oid is Some(_))
  assert_eq(entry(status.entries, "file.txt").unstaged_change(), Some(@m.Modified))
}

async test "staged_addition_and_untracked_file_are_kept_apart" {
  let repo = @support.TestRepo::new()
  repo.write("file.txt", b"one\n")
  repo.commit_all("initial")
  repo.write("staged.txt", b"staged\n")
  repo.write("untracked.txt", b"untracked\n")
  ignore(repo.git(["add", "staged.txt"]))
  let status = repo.status()
  assert_eq(entry(status.entries, "staged.txt").staged_change(), Some(@m.Added))
  assert_true(entry(status.entries, "untracked.txt").is_untracked())
  assert_eq(status.staged_entries().length(), 1)
  assert_eq(status.untracked_entries().length(), 1)
}