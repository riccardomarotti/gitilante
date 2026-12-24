// Integration tests: conflict solver Git operations against real repos.
// Port of the repository-backed cases of tests/conflict.rs (§77-§86,
// §39-40, §31, context detection).

///| Builds a repository whose `main` and `feature` branches conflict on one
///| line; returns the repository and the feature commit OID.
async fn conflicting_branches() -> (@support.TestRepo, String) raise {
  let repo = @support.TestRepo::new()
  repo.write("file.txt", b"base\n")
  repo.commit_all("initial")
  ignore(repo.git(["checkout", "-b", "feature"]))
  repo.write("file.txt", b"from feature\n")
  repo.commit_all("feature change")
  let feature_oid = repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string()
  ignore(repo.git(["checkout", "main"]))
  repo.write("file.txt", b"from main\n")
  repo.commit_all("main change")
  (repo, feature_oid)
}

///| Builds a repository where both branches add the same path with different
///| content: a text add/add conflict (§47, §84).
async fn add_add_conflict(
  file_name : String,
  ours : Bytes,
  theirs : Bytes,
) -> @support.TestRepo raise {
  let repo = @support.TestRepo::new()
  repo.write("base.txt", b"base\n")
  repo.commit_all("initial")
  ignore(repo.git(["checkout", "-b", "feature"]))
  repo.write(file_name, theirs)
  repo.commit_all("feature adds")
  ignore(repo.git(["checkout", "main"]))
  repo.write(file_name, ours)
  repo.commit_all("main adds")
  let (merged, _, _) = repo.try_git(["merge", "feature"])
  assert_false(merged)
  repo
}

///| §77/§78 — a merge conflict labels the sides with the branch names.
async test "merge_conflict_labels_the_branches" {
  let (repo, _) = conflicting_branches()
  let (merged, _, _) = repo.try_git(["merge", "feature"])
  assert_false(merged)
  let backend = repo.repository()
  let context = @gconflict.conflict_context(backend.root)
  assert_eq(context.operation, @context.Merge)
  assert_eq(context.source_a.label, "CURRENT \u{b7} main")
  assert_eq(context.source_b.label, "INCOMING \u{b7} feature")
  assert_eq(context.description(), Some("Merge feature into main"))
  // §B: no ours/theirs wording anywhere in the UI actions.
  for action in [
    context.use_a_action(),
    context.use_b_action(),
    context.a_then_b_action(),
    context.b_then_a_action(),
  ] {
    assert_false(action.contains("ours"))
    assert_false(action.contains("theirs"))
  }
  assert_eq(context.use_a_action(), "Use current")
  assert_eq(context.use_b_action(), "Use incoming")
}

///| §6 — cherry-pick labels identify the commit by OID and subject.
async test "cherry_pick_conflict_labels_the_commit" {
  let (repo, feature_oid) = conflicting_branches()
  let (picked, _, _) = repo.try_git(["cherry-pick", feature_oid])
  assert_false(picked)
  let backend = repo.repository()
  let context = @gconflict.conflict_context(backend.root)
  assert_eq(context.operation, @context.CherryPick)
  assert_eq(context.source_a.label, "CURRENT RESULT")
  let short = feature_oid.substring(start=0, end=7)
  assert_eq(
    context.source_b.label,
    "CHERRY-PICKED COMMIT \u{b7} \{short} \"feature change\"",
  )
  assert_eq(
    context.description(),
    Some("Cherry-pick of \{short} \"feature change\""),
  )
}

///| §7/§79 — during a rebase the result side is not called "current branch".
async test "rebase_conflict_labels_the_replayed_commit" {
  let (repo, _) = conflicting_branches()
  ignore(repo.git(["checkout", "feature"]))
  let (rebased, _, _) = repo.try_git(["rebase", "main"])
  assert_false(rebased)
  let backend = repo.repository()
  let context = @gconflict.conflict_context(backend.root)
  assert_eq(context.operation, @context.Rebase)
  assert_eq(context.source_a.label, "REBASED RESULT")
  assert_true(
    context.source_b.label.has_prefix("COMMIT BEING REPLAYED \u{b7} "),
  )
  assert_true(context.source_b.label.contains("feature change"))
  assert_eq(context.use_a_action(), "Use rebased result")
  assert_eq(context.use_b_action(), "Use replayed commit")
  assert_false(context.source_a.label.contains("current branch"))
}

///| §84 — a text add/add conflict opens as blocks and resolves into the file.
async test "add_add_text_conflict_resolves" {
  let repo = add_add_conflict("added.txt", b"our content\n", b"their content\n")
  let backend = repo.repository()
  let path = "added.txt"
  let load = backend.conflict(path).unwrap()
  let file = match load.presentation {
    TextBlocks(file) => file
    _ => fail("expected text blocks")
  }
  assert_eq(file.conflict_count(), 1)
  let resolved = file.build_resolved([@resolution.SourceB]).unwrap()
  backend.apply_conflict_resolution(path, resolved)
  assert_eq(backend.status().unmerged_entries().length(), 0)
  assert_eq(repo.read("added.txt"), b"their content\n")
}

///| §85 — binary add/add is a whole-file choice with no text decoding.
async test "binary_add_add_conflict_uses_whole_file_choice" {
  let repo = add_add_conflict(
    "logo.bin",
    b"\x00\x01our binary\n",
    b"\x00\x02their binary\n",
  )
  let backend = repo.repository()
  let path = "logo.bin"
  let load = backend.conflict(path).unwrap()
  let (version_a, version_b) = match load.presentation {
    WholeFileChoice(a, b) => (a, b)
    _ => fail("expected whole-file choice")
  }
  assert_true(version_a.binary && version_b.binary)
  assert_eq(version_a.bytes, b"\x00\x01our binary\n")
  assert_eq(version_b.bytes, b"\x00\x02their binary\n")
  backend.apply_conflict_resolution(path, version_a.bytes)
  assert_eq(backend.status().unmerged_entries().length(), 0)
  assert_eq(repo.read("logo.bin"), b"\x00\x01our binary\n")
}

///| §83 — modify/delete offers keep/delete and can resolve either way.
async test "modify_delete_conflict_can_keep_or_delete" {
  // Deleted by them: our modified version survives.
  let repo = @support.TestRepo::new()
  repo.write("victim.txt", b"original\n")
  repo.commit_all("initial")
  ignore(repo.git(["checkout", "-b", "feature"]))
  repo.remove("victim.txt")
  repo.commit_all("feature deletes")
  ignore(repo.git(["checkout", "main"]))
  repo.write("victim.txt", b"original\nmodified by main\n")
  repo.commit_all("main modifies")
  let (merged, _, _) = repo.try_git(["merge", "feature"])
  assert_false(merged)
  let backend = repo.repository()
  let path = "victim.txt"
  let load = backend.conflict(path).unwrap()
  let (content, content_side) = match load.presentation {
    KeepOrDelete(content, side) => (content, side)
    _ => fail("expected keep-or-delete")
  }
  assert_eq(content_side, @presentation.SourceA)
  assert_eq(content, b"original\nmodified by main\n")
  backend.mark_deleted(path)
  assert_eq(backend.status().unmerged_entries().length(), 0)
  assert_false(@fs.exists("\{repo.root}/victim.txt"))
}

///| §83 — deleted by us: the other side's version can be kept as staged.
async test "deleted_by_us_conflict_can_keep_file" {
  let repo = @support.TestRepo::new()
  repo.write("victim.txt", b"original\n")
  repo.commit_all("initial")
  ignore(repo.git(["checkout", "-b", "feature"]))
  repo.write("victim.txt", b"original\nmodified by feature\n")
  repo.commit_all("feature modifies")
  ignore(repo.git(["checkout", "main"]))
  repo.remove("victim.txt")
  repo.commit_all("main deletes")
  let (merged, _, _) = repo.try_git(["merge", "feature"])
  assert_false(merged)
  let backend = repo.repository()
  let path = "victim.txt"
  let load = backend.conflict(path).unwrap()
  let content_side = match load.presentation {
    KeepOrDelete(_, side) => side
    _ => fail("expected keep-or-delete")
  }
  assert_eq(content_side, @presentation.SourceB)
  backend.mark_resolved(path)
  assert_eq(backend.status().unmerged_entries().length(), 0)
  assert_true(@fs.exists("\{repo.root}/victim.txt"))
}

///| §82 — markers removed by hand only need staging, content stays untouched.
async test "manually_resolved_file_is_only_staged" {
  let repo = add_add_conflict("added.txt", b"our content\n", b"their content\n")
  let backend = repo.repository()
  let path = "added.txt"
  repo.write("added.txt", b"fixed by hand\n")
  let load = backend.conflict(path).unwrap()
  assert_eq(load.presentation, @presentation.AlreadyManuallyResolved)
  backend.mark_resolved(path)
  assert_eq(backend.status().unmerged_entries().length(), 0)
  assert_eq(repo.read("added.txt"), b"fixed by hand\n")
}

///| §81 — external edits invalidate the solver's snapshot.
async test "external_edit_invalidates_the_snapshot" {
  let repo = add_add_conflict("added.txt", b"our content\n", b"their content\n")
  let backend = repo.repository()
  let path = "added.txt"
  let load = backend.conflict(path).unwrap()
  assert_true(backend.conflict_file_unchanged(path, load.working_tree))
  repo.write("added.txt", b"changed outside\n")
  assert_false(backend.conflict_file_unchanged(path, load.working_tree))
}

///| §86 — paths with spaces and a leading dash work through `--`.
async test "conflicted_paths_with_spaces_and_dashes_work" {
  let repo = add_add_conflict("wei rd -name.txt", b"ours\n", b"theirs\n")
  let backend = repo.repository()
  let path = "wei rd -name.txt"
  let load = backend.conflict(path).unwrap()
  let file = match load.presentation {
    TextBlocks(file) => file
    _ => fail("expected text blocks")
  }
  let resolved = file.build_resolved([@resolution.SourceA]).unwrap()
  backend.apply_conflict_resolution(path, resolved)
  assert_eq(backend.status().unmerged_entries().length(), 0)
}

///| §56 — a non-unmerged path reports no conflict.
async test "clean_path_reports_no_conflict" {
  let repo = @support.TestRepo::new()
  repo.write("file.txt", b"content\n")
  repo.commit_all("initial")
  let backend = repo.repository()
  assert_true(backend.conflict("file.txt") is None)
}

///| §39-40 — marking resolved also refuses externally changed files.
async test "guarded_mark_resolved_refuses_external_changes" {
  let repo = add_add_conflict("added.txt", b"our content\n", b"their content\n")
  let backend = repo.repository()
  let path = "added.txt"
  let load = backend.conflict(path).unwrap()
  repo.write("added.txt", b"changed outside\n")
  let outcome = backend.resolve_conflict(
    path,
    load.unmerged,
    load.working_tree,
    @gconflict.Stage,
  )
  assert_eq(outcome, @gconflict.Stale)
  // Nothing was staged or rewritten (§40).
  assert_eq(repo.read("added.txt"), b"changed outside\n")
  assert_eq(backend.status().unmerged_entries().length(), 1)
}

///| §39-40 — a guarded apply also refuses conflicts whose stages moved on.
async test "guarded_apply_refuses_changed_stages" {
  let repo = add_add_conflict("added.txt", b"our content\n", b"their content\n")
  let backend = repo.repository()
  let path = "added.txt"
  let load = backend.conflict(path).unwrap()
  // Someone resolves the conflict in the index meanwhile: the stages of the
  // session no longer exist, so the solver must do nothing.
  ignore(repo.git(["add", "added.txt"]))
  let outcome = backend.resolve_conflict(
    path,
    load.unmerged,
    load.working_tree,
    @gconflict.Write(b"resolved\n"),
  )
  assert_eq(outcome, @gconflict.Stale)
  assert_true(repo.read("added.txt") != b"resolved\n")
}

///| §43 — the guarded apply writes and stages when nothing changed.
async test "guarded_apply_succeeds_when_unchanged" {
  let repo = add_add_conflict("added.txt", b"our content\n", b"their content\n")
  let backend = repo.repository()
  let path = "added.txt"
  let load = backend.conflict(path).unwrap()
  let outcome = backend.resolve_conflict(
    path,
    load.unmerged,
    load.working_tree,
    @gconflict.Write(b"resolved\n"),
  )
  assert_eq(outcome, @gconflict.Applied)
  assert_eq(backend.status().unmerged_entries().length(), 0)
  assert_eq(repo.read("added.txt"), b"resolved\n")
}