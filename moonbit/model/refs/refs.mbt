// Commit refs and HEAD model (BRANCH.md sections 9-11).

///| Kind of ref pointing at a commit.
#derive(Eq, @debug.Debug)
pub(all) enum RefKind {
  /// A local branch under `refs/heads`.
  LocalBranch
  /// A remote branch under `refs/remotes` (symbolic remote HEADs excluded).
  RemoteBranch
}

///| Ordering: local branches sort before remote ones.
pub fn RefKind::rank(self : RefKind) -> Int {
  match self {
    LocalBranch => 0
    RemoteBranch => 1
  }
}

///| A ref pointing at a commit, shown as a badge in the History
///| (BRANCH.md section 39).
#derive(Eq, @debug.Debug)
pub(all) struct CommitRef {
  /// Display name: `main` for a local branch, `origin/main` for a remote one.
  name : String
  /// Ref kind (a future `Tag` must not break the graph, BRANCH.md section 13).
  kind : RefKind
}

///| The checked out HEAD (BRANCH.md section 11).
pub(all) struct HeadRef {
  /// The commit HEAD points at.
  oid : String
  /// The checked out branch name; `None` when HEAD is detached.
  branch : String?
}