// Integration tests for repository search providers on real repositories.
// Port of tests/search.rs (GITILANTE_SEARCH_SPEC.md sections 63-68).

fn lines(results : Array[@result.SearchResult]) -> Array[(String, Int)] raise {
  let rows = []
  for result in results {
    match result {
      Content(content) => rows.push((content.path, content.line_number))
      _ => fail("expected a content result")
    }
  }
  rows
}

async test "finds_matches_in_tracked_files" {
  // GITILANTE_SEARCH_SPEC.md section 63.
  let repo = @support.TestRepo::new()
  repo.write("a.txt", b"one needle\ntwo\nthree needle\n")
  repo.write("b.txt", b"needle here\n")
  repo.commit_all("content")
  let backend = repo.repository()
  let untracked = backend.untracked_files()
  let results = @contents.search(@query.query_with_text("needle"), backend, untracked)
  assert_eq(lines(results), [("a.txt", 1), ("a.txt", 3), ("b.txt", 1)])
}

async test "untracked_found_and_ignored_skipped" {
  // GITILANTE_SEARCH_SPEC.md section 64.
  let repo = @support.TestRepo::new()
  repo.write("tracked.txt", b"nothing here\n")
  repo.commit_all("base")
  repo.write("untracked.txt", b"needle untracked\n")
  repo.write(".gitignore", b"ignored.txt\n")
  repo.write("ignored.txt", b"needle ignored\n")
  let backend = repo.repository()
  let untracked = backend.untracked_files()
  assert_true(untracked.any(path => path.has_suffix("untracked.txt")))
  assert_false(untracked.any(path => path.has_suffix("ignored.txt")))
  let results = @contents.search(@query.query_with_text("needle"), backend, untracked)
  assert_eq(lines(results), [("untracked.txt", 1)])
}

async test "binary_files_are_silent" {
  // GITILANTE_SEARCH_SPEC.md section 65.
  let repo = @support.TestRepo::new()
  repo.write("blob.bin", b"needle\x00needle")
  repo.write("blob2.bin", b"\x00needle")
  repo.commit_all("binary")
  let backend = repo.repository()
  let untracked = backend.untracked_files()
  let results = @contents.search(@query.query_with_text("needle"), backend, untracked)
  assert_true(results.is_empty())
}

async test "short_queries_find_nothing" {
  // GITILANTE_SEARCH_SPEC.md section 34.
  let repo = @support.TestRepo::new()
  repo.write("a.txt", b"n\n")
  repo.commit_all("content")
  let backend = repo.repository()
  let results = @contents.search(@query.query_with_text("n"), backend, [])
  assert_true(results.is_empty())
}

async test "finds_commits_by_subject_author_and_object_name" {
  // GITILANTE_SEARCH_SPEC.md sections 23 and 66.
  let repo = @support.TestRepo::new()
  repo.write("a.txt", b"one\n")
  ignore(repo.git(["add", "-A"]))
  ignore(
    repo.git([
      "commit",
      "-m",
      "Fix timeout handling",
      "--author=Ada Lovelace <ada@example.com>",
    ]),
  )
  let oid = repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string()
  let backend = repo.repository()
  let refs = backend.commit_refs()
  let results = @history.search(@query.query_with_text("timeout"), backend, refs)
  assert_eq(results.length(), 1)
  let results = @history.search(@query.query_with_text("Ada"), backend, refs)
  assert_eq(results.length(), 1)
  // An object name prefix resolves to its commit (section 25).
  let results = @history.search(
    @query.query_with_text(oid[:8].to_string()),
    backend,
    refs,
  )
  let commit = match results[0] {
    Commit(commit) => commit
    _ => fail("expected a commit result")
  }
  assert_eq(commit.oid, oid)
  // An older commit must resolve too: passing `-- <oid>` to git log would
  // interpret the object name as a path and silently return HEAD instead.
  repo.write("later.txt", b"later\n")
  repo.commit_all("Later commit")
  let results = @history.search(
    @query.query_with_text(oid[:7].to_string()),
    backend,
    refs,
  )
  assert_eq(results.length(), 1)
  let commit = match results[0] {
    Commit(commit) => commit
    _ => fail("expected a commit result")
  }
  assert_eq(commit.oid, oid)
}

async test "finds_commits_by_ref_name" {
  // GITILANTE_SEARCH_SPEC.md section 23.
  let repo = @support.TestRepo::new()
  repo.write("a.txt", b"one\n")
  repo.commit_all("base")
  ignore(repo.git(["branch", "feature/parser"]))
  let backend = repo.repository()
  let refs = backend.commit_refs()
  let results = @history.search(@query.query_with_text("feature"), backend, refs)
  assert_eq(results.length(), 1)
  let commit = match results[0] {
    Commit(commit) => commit
    _ => fail("expected a commit result")
  }
  assert_true(commit.refs.any(name => name == "feature/parser"))
}

async test "history_changes_follows_pickaxe_semantics" {
  // GITILANTE_SEARCH_SPEC.md section 67: -S finds the commits whose number of
  // occurrences changes.
  let repo = @support.TestRepo::new()
  repo.write("config.rs", b"DEFAULT_TIMEOUT = 30\n")
  repo.commit_all("add default timeout")
  repo.write("other.txt", b"unrelated\n")
  repo.commit_all("touch something")
  repo.write("config.rs", b"// gone\n")
  repo.commit_all("remove default timeout")
  let backend = repo.repository()
  let results = @history_changes
    .search(@query.query_with_text("DEFAULT_TIMEOUT"), backend)
    .unwrap()
  let subjects = []
  for result in results {
    match result {
      HistoryChange(change) => subjects.push(change.subject)
      _ => fail("expected a history change result")
    }
  }
  assert_eq(subjects, ["remove default timeout", "add default timeout"])
}

async test "history_changes_regex_mode_uses_log_g" {
  // GITILANTE_SEARCH_SPEC.md section 68.
  let repo = @support.TestRepo::new()
  repo.write("v.txt", b"value = 42\n")
  repo.commit_all("add value")
  repo.write("v.txt", b"value = 43\n")
  repo.commit_all("change value")
  let backend = repo.repository()
  let regex_query = @query.query_with_text("value = 4[23]")
  regex_query.regex = true
  let results = @history_changes.search(regex_query, backend).unwrap()
  assert_eq(results.length(), 2)
  let invalid = @query.query_with_text("[invalid(")
  invalid.regex = true
  assert_true(@history_changes.search(invalid, backend) is Err(_))
}

async test "all_scope_runs_normal_providers_and_never_history_changes" {
  let repo = @support.TestRepo::new()
  repo.write("src/timeout.rs", b"let timeout = 30;\n")
  repo.commit_all("add timeout config")
  repo.write("src/timeout.rs", b"let timeout = 40;\n")
  let backend = repo.repository()
  let worktree = repo.working_tree_diff()
  let staged = repo.staged_diff()
  let query = @query.query_with_text("timeout")
  let outcome = @search.run(query, worktree, staged, backend)
  assert_eq(outcome.error, None)
  let mut kinds = 0
  for result in outcome.results {
    match result {
      Change(_) | File(_) | Content(_) | Commit(_) => kinds += 1
      HistoryChange(_) => fail("History Changes must never run in All")
    }
  }
  assert_true(kinds > 0)
  // History Changes explicitly runs with its own scope.
  let scoped = @query.query_with_text("timeout")
  scoped.scope = @query.HistoryChanges
  let outcome = @search.run(scoped, worktree, staged, backend)
  assert_eq(outcome.error, None)
  assert_eq(outcome.results.length(), 1)
}

async test "invalid_regex_is_reported_before_any_provider_runs" {
  let repo = @support.TestRepo::new()
  repo.write("a.txt", b"content\n")
  repo.commit_all("initial")
  let backend = repo.repository()
  let query = @query.query_with_text("[invalid(")
  query.regex = true
  let outcome = @search.run(query, @mdiff.Diff::Diff(), @mdiff.Diff::Diff(), backend)
  assert_true(outcome.results.is_empty())
  assert_true(outcome.error is Some(_))
}