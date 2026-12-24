// Integration tests: selected-line operations against real Git repositories.
// Port of tests/selected_lines.rs.

///| Index of the first hunk line with the given kind and text.
fn line_index(hunk : @mdiff.Hunk, kind : @mdiff.DiffLineKind, text : String) -> Int raise {
  for index, line in hunk.lines {
    if line.kind == kind && line.content == @utf8.encode(text) {
      return index
    }
  }
  fail("no line \{text} of the expected kind")
}

///| Builds the standard fixture: one hunk with two replacements.
async fn fixture() -> @support.TestRepo raise {
  let repo = @support.TestRepo::new()
  repo.write("file with spaces.txt", b"one\nold A\nthree\nold B\nfive\n")
  repo.commit_all("initial")
  repo.write("file with spaces.txt", b"one\nnew A\nthree\nnew B\nfive\n")
  repo
}

async test "stage_only_one_replacement_in_one_hunk" {
  let repo = fixture()
  let diff = repo.working_tree_diff()
  let file = @support.file_of(diff, "file with spaces.txt")
  assert_eq(file.hunks.length(), 1)
  let hunk = file.hunks[0]
  let selected = [
    line_index(hunk, @mdiff.Deletion, "old B"),
    line_index(hunk, @mdiff.Addition, "new B"),
  ]
  repo.repository().stage_lines(file, hunk, selected)
  assert_eq(
    repo.git_bytes(["show", ":file with spaces.txt"]),
    b"one\nold A\nthree\nnew B\nfive\n",
  )
  assert_true(@utf8.decode_lossy(repo.git_bytes(["diff"])).contains("new A"))
}

async test "unstage_and_discard_selected_lines" {
  let repo = fixture()
  ignore(repo.git(["add", "file with spaces.txt"]))
  let diff = repo.staged_diff()
  let file = @support.file_of(diff, "file with spaces.txt")
  let hunk = file.hunks[0]
  let selected = [
    line_index(hunk, @mdiff.Deletion, "old B"),
    line_index(hunk, @mdiff.Addition, "new B"),
  ]
  repo.repository().unstage_lines(file, hunk, selected)
  assert_eq(
    repo.git_bytes(["show", ":file with spaces.txt"]),
    b"one\nnew A\nthree\nold B\nfive\n",
  )
  let diff = repo.working_tree_diff()
  let file = @support.file_of(diff, "file with spaces.txt")
  let hunk = file.hunks[0]
  let selected = [
    line_index(hunk, @mdiff.Deletion, "old B"),
    line_index(hunk, @mdiff.Addition, "new B"),
  ]
  repo.repository().discard_lines(file, hunk, selected)
  assert_eq(
    repo.read("file with spaces.txt"),
    b"one\nnew A\nthree\nold B\nfive\n",
  )
}

async test "partial_replacement_and_invalid_selection" {
  let repo = fixture()
  let diff = repo.working_tree_diff()
  let file = @support.file_of(diff, "file with spaces.txt")
  let hunk = file.hunks[0]
  let addition = line_index(hunk, @mdiff.Addition, "new B")
  repo.repository().stage_lines(file, hunk, [addition])
  assert_eq(
    repo.git_bytes(["show", ":file with spaces.txt"]),
    b"one\nold A\nthree\nold B\nnew B\nfive\n",
  )
  let invalids = [[], [hunk.lines.length()], [addition, addition], [0]]
  for invalid in invalids {
    let outcome = try {
      ignore(@patch.selected_lines_patch(file, hunk, invalid))
      Ok(())
    } catch {
      @error.InvalidLineSelection => Err(())
      err => fail("unexpected error: \{err.to_string()}")
    }
    assert_true(outcome is Err(_))
  }
}

async test "stale_partial_patch_does_not_modify_index" {
  let repo = fixture()
  let diff = repo.working_tree_diff()
  let file = @support.file_of(diff, "file with spaces.txt")
  let hunk = file.hunks[0]
  let selected = [
    line_index(hunk, @mdiff.Deletion, "old B"),
    line_index(hunk, @mdiff.Addition, "new B"),
  ]
  repo.write("file with spaces.txt", b"completely changed\n")
  ignore(repo.git(["add", "file with spaces.txt"]))
  let before = repo.git_bytes(["show", ":file with spaces.txt"])
  let outcome = try {
    ignore(repo.repository().stage_lines(file, hunk, selected))
    Ok(())
  } catch {
    @error.PatchDoesNotApply(_) => Err(())
    err => fail("unexpected error: \{err.to_string()}")
  }
  assert_true(outcome is Err(_))
  assert_eq(repo.git_bytes(["show", ":file with spaces.txt"]), before)
}

async test "stage_only_deletion_and_discard_only_addition" {
  let repo = fixture()
  let diff = repo.working_tree_diff()
  let file = @support.file_of(diff, "file with spaces.txt")
  let hunk = file.hunks[0]
  let deletion = line_index(hunk, @mdiff.Deletion, "old B")
  repo.repository().stage_lines(file, hunk, [deletion])
  assert_eq(
    repo.git_bytes(["show", ":file with spaces.txt"]),
    b"one\nold A\nthree\nfive\n",
  )
  let diff = repo.working_tree_diff()
  let file = @support.file_of(diff, "file with spaces.txt")
  let hunk = file.hunks[0]
  let addition = line_index(hunk, @mdiff.Addition, "new B")
  repo.repository().discard_lines(file, hunk, [addition])
  assert_eq(
    repo.read("file with spaces.txt"),
    b"one\nnew A\nthree\nfive\n",
  )
}

async test "newline_marker_and_added_file_are_rejected" {
  let repo = @support.TestRepo::new()
  repo.write("no-newline.txt", b"old")
  repo.commit_all("initial")
  repo.write("no-newline.txt", b"new")
  let diff = repo.working_tree_diff()
  let file = @support.file_of(diff, "no-newline.txt")
  assert_true(
    file.hunks[0].lines.any(line => line.kind == @mdiff.NoNewlineMarker),
  )
  let outcome = try {
    ignore(@patch.selected_lines_patch(file, file.hunks[0], [0]))
    Ok(())
  } catch {
    @error.InvalidLineSelection => Err(())
    err => fail("unexpected error: \{err.to_string()}")
  }
  assert_true(outcome is Err(_))
  repo.write("new.txt", b"added\n")
  ignore(repo.git(["add", "new.txt"]))
  let diff = repo.staged_diff()
  let added = @support.file_of(diff, "new.txt")
  let outcome = try {
    ignore(@patch.selected_lines_patch(added, added.hunks[0], [0]))
    Ok(())
  } catch {
    @error.InvalidLineSelection => Err(())
    err => fail("unexpected error: \{err.to_string()}")
  }
  assert_true(outcome is Err(_))
}

async test "selected_lines_support_unicode_and_dash_paths" {
  for path in ["citt\u{e0}.txt", "-leading.txt"] {
    let repo = @support.TestRepo::new()
    repo.write(path, @utf8.encode("uno\nvecchio\ntr\u{e9}\n"))
    repo.commit_all("initial")
    repo.write(path, @utf8.encode("uno\nnuovo\ntr\u{e9}\n"))
    let diff = repo.working_tree_diff()
    let file = @support.file_of(diff, path)
    let hunk = file.hunks[0]
    let selected = [
      line_index(hunk, @mdiff.Deletion, "vecchio"),
      line_index(hunk, @mdiff.Addition, "nuovo"),
    ]
    repo.repository().stage_lines(file, hunk, selected)
    assert_true(
      repo.staged_diff().files.any(file => file.path() == Some(path)),
    )
  }
}