// Integration tests: commit graph against real Git repositories.
// Port of tests/graph.rs (BRANCH.md sections 59-63).

async test "graph_of_a_real_branch_and_merge_history" {
  let repo = @support.TestRepo::new()
  repo.write("file.txt", b"one\n")
  repo.commit_all("root")
  ignore(repo.git(["checkout", "-q", "-b", "feature"]))
  repo.write("file.txt", b"one\ntwo\n")
  repo.commit_all("feature commit")
  ignore(repo.git(["checkout", "-q", "main"]))
  repo.write("other.txt", b"x\n")
  repo.commit_all("main commit")
  ignore(repo.git(["merge", "-q", "--no-ff", "-m", "merge feature", "feature"]))
  let backend = repo.repository()
  let commits = backend.history(0, 100)
  assert_eq(commits.length(), 4)
  // The layout covers exactly the loaded commits.
  let graph = @graph.layout_commits(commits)
  assert_eq(graph.rows.length(), commits.length())
  for index, commit in commits {
    assert_eq(graph.rows[index].oid, commit.oid)
    assert_true(graph.rows[index].node.lane < graph.rows[index].lane_count)
  }
  // The merge commit keeps both ancestry lanes open below it.
  let merge_index = find_subject(commits, "merge feature")
  let merge = graph.rows[merge_index]
  assert_eq(merge.node.kind, Merge)
  let outgoing = outgoing_bottoms(merge)
  assert_eq(outgoing.length(), 2)
  assert_true(outgoing[0] != outgoing[1])
  // The root commit terminates its lane: no edge towards a parent.
  let root_index = find_subject(commits, "root")
  assert_true(
    !graph.rows[root_index].edges.any(edge => edge.to is Bottom(_)),
  )
}

///| Index of the first commit with the given subject.
fn find_subject(commits : Array[@mcommit.Commit], subject : String) -> Int raise {
  for index, commit in commits {
    if commit.subject == subject {
      return index
    }
  }
  fail("no commit \{subject}")
}

async test "history_includes_unmerged_branches" {
  let repo = @support.TestRepo::new()
  repo.write("a.txt", b"1\n")
  repo.commit_all("first")
  ignore(repo.git(["checkout", "-q", "-b", "feature"]))
  repo.write("b.txt", b"2\n")
  repo.commit_all("feature commit")
  ignore(repo.git(["checkout", "-q", "main"]))
  repo.write("c.txt", b"3\n")
  repo.commit_all("main commit")
  // The feature branch is not merged into main and must still be listed
  // (BRANCH.md sections 4 and 75-D).
  let commits = repo.repository().history(0, 100)
  let subjects = commits.map(commit => commit.subject)
  assert_eq(subjects.length(), 3)
  assert_true(subjects.contains("feature commit"))
  assert_true(subjects.contains("main commit"))
  // Both tips open their own lane while both lines are still open.
  let graph = @graph.layout_commits(commits)
  assert_true(graph.rows.any(row => row.lane_count >= 2))
}

async test "refs_map_to_their_commits" {
  let repo = @support.TestRepo::new()
  repo.write("a.txt", b"1\n")
  repo.commit_all("first")
  let first_oid = repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string()
  // Two refs on the same commit (BRANCH.md section 60).
  ignore(repo.git(["branch", "feature"]))
  repo.write("a.txt", b"2\n")
  repo.commit_all("second")
  let second_oid = repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string()
  // A remote branch without a real remote, and its symbolic HEAD.
  ignore(repo.git(["update-ref", "refs/remotes/origin/main", second_oid]))
  ignore(
    repo.git(["symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/main"]),
  )
  let refs = repo.repository().commit_refs()
  let first = refs.get(first_oid).unwrap().map(ref => (ref.name, ref.kind))
  assert_eq(first, [("feature", @mrefs.LocalBranch)])
  let second = refs.get(second_oid).unwrap().map(ref => (ref.name, ref.kind))
  assert_eq(
    second,
    [("main", @mrefs.LocalBranch), ("origin/main", @mrefs.RemoteBranch)],
  )
  // Symbolic remote HEADs add no information (BRANCH.md section 12).
  let mut any_origin_head = false
  refs.each((_, list) => {
    for ref in list {
      if ref.name == "origin/HEAD" {
        any_origin_head = true
      }
    }
  })
  assert_false(any_origin_head)
}

async test "detached_head_stays_in_the_graph" {
  let repo = @support.TestRepo::new()
  repo.write("a.txt", b"1\n")
  repo.commit_all("first")
  let oid = repo.git(["rev-parse", "HEAD"]).trim(char_set=" \n\r\t").to_string()
  ignore(repo.git(["checkout", "-q", "--detach", "HEAD"]))
  let backend = repo.repository()
  let head = backend.head().unwrap()
  assert_eq(head.oid, oid)
  assert_eq(head.branch, None)
  // The detached commit is listed even without any branch (BRANCH.md section 8).
  let commits = backend.history(0, 10)
  assert_eq(commits.length(), 1)
  assert_eq(commits[0].oid, oid)
  let graph = @graph.layout_commits(commits)
  assert_eq(graph.rows.length(), 1)
}

async test "attached_head_reports_its_branch" {
  let repo = @support.TestRepo::new()
  repo.write("a.txt", b"1\n")
  repo.commit_all("first")
  let head = repo.repository().head().unwrap()
  assert_eq(head.branch, Some("main"))
}

async test "unborn_repository_has_no_history" {
  let repo = @support.TestRepo::new()
  let backend = repo.repository()
  assert_true(backend.history(0, 10).is_empty())
  assert_true(backend.head() is None)
  assert_true(backend.commit_refs().size() == 0)
}

async test "pagination_keeps_the_layout_of_loaded_commits" {
  let repo = @support.TestRepo::new()
  for number in 1..=5 {
    repo.write("f\{number}.txt", b"x\n")
    repo.commit_all("commit \{number}")
  }
  // A side branch from the second commit, kept open past the page boundary.
  ignore(repo.git(["checkout", "-q", "-b", "feature", "HEAD~3"]))
  repo.write("side.txt", b"side\n")
  repo.commit_all("side commit")
  let backend = repo.repository()
  let all = backend.history(0, 100)
  let first_page = backend.history(0, 3)
  let rest = backend.history(3, 100)
  // The pages are a stable partition of the whole history (BRANCH.md §59).
  let joined = [..first_page, ..rest]
  assert_eq(joined.length(), all.length())
  for index in 0..<all.length() {
    assert_eq(joined[index].oid, all[index].oid)
  }
  // Laying out more commits does not move the rows already laid out
  // (BRANCH.md section 48).
  let full_graph = @graph.layout_commits(all)
  let page_graph = @graph.layout_commits(first_page)
  assert_eq(page_graph.rows.length(), first_page.length())
  for index in 0..<first_page.length() {
    assert_eq(page_graph.rows[index], full_graph.rows[index])
  }
}