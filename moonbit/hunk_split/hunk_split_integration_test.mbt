// Integration tests: synthetic split hunks reuse the ordinary Git patch
// backend. Port of tests/hunk_split.rs.

fn baseline() -> Bytes {
  let mut content = ""
  for line in 1..=16 {
    content = content + "line\{line}\n"
  }
  @utf8.encode(content)
}

fn two_changes() -> Bytes {
  let mut content = @utf8.decode_lossy(baseline())
  content = content.replace_all(old="line4\n", new="change_A\n")
  content = content.replace_all(old="line8\n", new="change_B\n")
  @utf8.encode(content)
}

async fn changed_file(
  repo : @support.TestRepo,
  staged : Bool,
) -> @m.Diff raise {
  let diff = if staged {
    repo.staged_diff()
  } else {
    repo.working_tree_diff()
  }
  assert_eq(diff.files.length(), 1)
  // The fixture must have one raw Git hunk.
  assert_eq(diff.files[0].hunks.length(), 1)
  diff
}

///| True when any changed line of the diff mentions `content`.
fn has_changed_line(diff : String, content : String) -> Bool {
  for line in diff.split("\n") {
    if (line.has_prefix("+") || line.has_prefix("-")) && line[1:].contains(content) {
      return true
    }
  }
  false
}

async test "stage_only_one_synthetic_child" {
  let repo = @support.TestRepo::new()
  repo.write("file.rs", baseline())
  repo.commit_all("base")
  repo.write("file.rs", two_changes())
  let diff = changed_file(repo, false)
  let original = @support.file_of(diff, "file.rs")
  let parts = @split.split(original, original.hunks[0]).unwrap()
  assert_eq(parts.length(), 2)
  repo.repository().stage_hunk(original, parts[0].hunk)
  let staged = @utf8.decode_lossy(repo.git_bytes(["diff", "--cached"]))
  let unstaged = @utf8.decode_lossy(repo.git_bytes(["diff"]))
  assert_true(has_changed_line(staged, "change_A"))
  assert_false(has_changed_line(staged, "change_B"))
  assert_true(has_changed_line(unstaged, "change_B"))
  assert_false(has_changed_line(unstaged, "change_A"))
  assert_eq(repo.read("file.rs"), two_changes())
}

async test "unstage_only_one_synthetic_child" {
  let repo = @support.TestRepo::new()
  repo.write("file.rs", baseline())
  repo.commit_all("base")
  repo.write("file.rs", two_changes())
  ignore(repo.git(["add", "file.rs"]))
  let diff = changed_file(repo, true)
  let original = @support.file_of(diff, "file.rs")
  let parts = @split.split(original, original.hunks[0]).unwrap()
  repo.repository().unstage_hunk(original, parts[1].hunk)
  let staged = @utf8.decode_lossy(repo.git_bytes(["diff", "--cached"]))
  let unstaged = @utf8.decode_lossy(repo.git_bytes(["diff"]))
  assert_true(has_changed_line(staged, "change_A"))
  assert_false(has_changed_line(staged, "change_B"))
  assert_true(has_changed_line(unstaged, "change_B"))
  assert_false(has_changed_line(unstaged, "change_A"))
}

async test "discard_only_one_synthetic_child" {
  let repo = @support.TestRepo::new()
  let base = baseline()
  repo.write("file.rs", base)
  repo.commit_all("base")
  repo.write("file.rs", two_changes())
  let diff = changed_file(repo, false)
  let original = @support.file_of(diff, "file.rs")
  let parts = @split.split(original, original.hunks[0]).unwrap()
  repo.repository().discard_hunk(original, parts[1].hunk)
  let mut expected = @utf8.decode_lossy(base)
  expected = expected.replace_all(old="line4\n", new="change_A\n")
  assert_eq(repo.read("file.rs"), @utf8.encode(expected))
}

async test "revert_only_one_historical_synthetic_child" {
  let repo = @support.TestRepo::new()
  let base = baseline()
  repo.write("file.rs", base)
  repo.commit_all("base")
  repo.write("file.rs", two_changes())
  repo.commit_all("two changes")
  let oid = repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string()
  let diff = repo.repository().commit_diff(oid)
  let historical = @support.file_of(diff, "file.rs")
  let parts = @split.split(historical, historical.hunks[0]).unwrap()
  repo.repository().revert_commit_hunk(historical, parts[1].hunk)
  let mut expected = @utf8.decode_lossy(two_changes())
  expected = expected.replace_all(old="change_B\n", new="line8\n")
  assert_eq(repo.read("file.rs"), @utf8.encode(expected))
  let diff = @utf8.decode_lossy(repo.git_bytes(["diff"]))
  assert_false(has_changed_line(diff, "change_A"))
  assert_true(has_changed_line(diff, "change_B"))
}

async test "stale_synthetic_child_is_rejected_by_the_existing_apply_check" {
  let repo = @support.TestRepo::new()
  repo.write("file.rs", baseline())
  repo.commit_all("base")
  repo.write("file.rs", two_changes())
  let diff = changed_file(repo, false)
  let original = @support.file_of(diff, "file.rs")
  let parts = @split.split(original, original.hunks[0]).unwrap()
  repo.write("file.rs", b"external change\n")
  ignore(repo.git(["add", "file.rs"]))
  let before = repo.read("file.rs")
  let index_before = repo.git_bytes(["diff", "--cached"])
  let outcome = try {
    ignore(repo.repository().stage_hunk(original, parts[0].hunk))
    Ok(())
  } catch {
    _ => Err(())
  }
  assert_true(outcome is Err(_))
  assert_eq(repo.read("file.rs"), before)
  assert_eq(repo.git_bytes(["diff", "--cached"]), index_before)
}

async test "selected_lines_inside_a_child_use_child_line_indexes" {
  let repo = @support.TestRepo::new()
  repo.write("file.rs", baseline())
  repo.commit_all("base")
  let mut modified = @utf8.decode_lossy(baseline())
  modified = modified.replace_all(old="line4\n", new="replacement_one\nreplacement_two\n")
  modified = modified.replace_all(old="line8\n", new="change_B\n")
  repo.write("file.rs", @utf8.encode(modified))
  let diff = changed_file(repo, false)
  let original = @support.file_of(diff, "file.rs")
  let parts = @split.split(original, original.hunks[0]).unwrap()
  let first = parts[0].hunk
  let mut selected : Int? = None
  for index, line in first.lines {
    if line.kind == @m.Addition && line.content == b"replacement_one" {
      selected = Some(index)
    }
  }
  repo.repository().stage_lines(original, first, [selected.unwrap()])
  let staged = @utf8.decode_lossy(repo.git_bytes(["diff", "--cached"]))
  let unstaged = @utf8.decode_lossy(repo.git_bytes(["diff"]))
  assert_true(has_changed_line(staged, "replacement_one"))
  assert_false(has_changed_line(staged, "replacement_two"))
  assert_false(has_changed_line(staged, "change_B"))
  assert_true(has_changed_line(unstaged, "replacement_two"))
  assert_true(has_changed_line(unstaged, "change_B"))
}