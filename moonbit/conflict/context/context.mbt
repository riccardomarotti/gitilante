// Operation-aware conflict context and UI labels.
//
// The UI must never expose Git's `ours`/`theirs` wording: labels describe
// where each version comes from for the operation actually in progress. When
// the provenance is uncertain the labels stay neutral instead of guessing.
// See docs/GITILANTE_CONFLICT_SOLVER_SPEC.md, sections 4-10 and 23-24.

///| The Git operation in progress that produced the conflicts.
#derive(Eq, @debug.Debug)
pub(all) enum ConflictOperation {
  /// A merge stopped on conflicts (`MERGE_HEAD`).
  Merge
  /// A rebase replayed a commit and stopped (`REBASE_HEAD`).
  Rebase
  /// A cherry-pick stopped on conflicts (`CHERRY_PICK_HEAD`).
  CherryPick
  /// A revert stopped on conflicts (`REVERT_HEAD`).
  Revert
  /// The operation could not be determined.
  Unknown
}

///| Raw identity of a commit involved in a conflict.
#derive(Eq, @debug.Debug)
pub(all) struct CommitIdentity {
  /// Full OID of the commit, when known.
  oid : String?
  /// Commit subject line, when known.
  subject : String?
  /// Branch short names pointing at this commit.
  refs : Array[String]
}

pub fn CommitIdentity::CommitIdentity() -> CommitIdentity {
  { oid: None, subject: None, refs: [] }
}

///| One side of a conflict with its resolved display label.
#derive(Eq, @debug.Debug)
pub(all) struct ConflictSource {
  /// Display label resolved for the operation (never `ours`/`theirs`).
  label : String
  /// Full OID of this side, when known.
  oid : String?
  /// Commit subject of this side, when known.
  subject : String?
  /// Branch short names pointing at this side.
  refs : Array[String]
}

///| Everything the renderer needs to present a conflict, labels included.
#derive(Eq, @debug.Debug)
pub(all) struct ConflictContext {
  /// Operation that produced the conflict.
  operation : ConflictOperation
  /// Branch HEAD points at, when it points at one.
  current_branch : String?
  /// Side the result is being built from (stage 2 side).
  source_a : ConflictSource
  /// Side being merged, replayed, cherry-picked or reverted (stage 3 side).
  source_b : ConflictSource
}

///| Composes the operation-aware labels for both sides.
///
/// `current` is the HEAD side; `incoming` is the commit being merged,
/// replayed, cherry-picked or reverted.
pub fn ConflictContext::new(
  operation : ConflictOperation,
  current_branch : String?,
  current : CommitIdentity,
  incoming : CommitIdentity,
) -> ConflictContext {
  let incoming_named = describe_named(incoming)
  let incoming_commit = describe_commit(incoming)
  let merge_current = match current_branch {
    Some(branch) => "CURRENT \u{b7} \{branch}"
    None => "CURRENT"
  }
  let (label_a, label_b) = match operation {
    Merge => (merge_current, "INCOMING \u{b7} \{incoming_named}")
    Rebase => ("REBASED RESULT", "COMMIT BEING REPLAYED \u{b7} \{incoming_commit}")
    CherryPick => ("CURRENT RESULT", "CHERRY-PICKED COMMIT \u{b7} \{incoming_commit}")
    Revert => ("CURRENT RESULT", "REVERTED VERSION \u{b7} from reverting \{incoming_commit}")
    Unknown => ("VERSION A", "VERSION B")
  }
  {
    operation,
    current_branch,
    source_a: {
      label: label_a,
      oid: current.oid,
      subject: current.subject,
      refs: current.refs,
    },
    source_b: {
      label: label_b,
      oid: incoming.oid,
      subject: incoming.subject,
      refs: incoming.refs,
    },
  }
}

///| Header line describing the operation, or `None` when unknown (§33).
pub fn ConflictContext::description(self : ConflictContext) -> String? {
  match self.operation {
    Merge => {
      let incoming = describe_named(
        {
          oid: self.source_b.oid,
          subject: self.source_b.subject,
          refs: self.source_b.refs,
        },
      )
      match self.current_branch {
        Some(branch) => Some("Merge \{incoming} into \{branch}")
        None => Some("Merge \{incoming}")
      }
    }
    Rebase => Some("Rebase of \{self.source_b_commit()}")
    CherryPick => Some("Cherry-pick of \{self.source_b_commit()}")
    Revert => Some("Revert of \{self.source_b_commit()}")
    Unknown => None
  }
}

///| Action label keeping only the first alternative (§23).
pub fn ConflictContext::use_a_action(self : ConflictContext) -> String {
  match self.operation {
    Merge => "Use current"
    Rebase => "Use rebased result"
    CherryPick => "Use current result"
    Revert => "Use current result"
    Unknown => "Use version A"
  }
}

///| Action label keeping only the second alternative (§23).
pub fn ConflictContext::use_b_action(self : ConflictContext) -> String {
  match self.operation {
    Merge => "Use incoming"
    Rebase => "Use replayed commit"
    CherryPick => "Use cherry-picked commit"
    Revert => "Use reverted version"
    Unknown => "Use version B"
  }
}

///| Action label keeping both alternatives, A first (§24).
pub fn ConflictContext::a_then_b_action(self : ConflictContext) -> String {
  match self.operation {
    Merge => "Current then incoming"
    Rebase => "Rebased result then replayed commit"
    CherryPick => "Current result then cherry-picked commit"
    Revert => "Current result then reverted version"
    Unknown => "Version A then version B"
  }
}

///| Action label keeping both alternatives, B first (§24).
pub fn ConflictContext::b_then_a_action(self : ConflictContext) -> String {
  match self.operation {
    Merge => "Incoming then current"
    Rebase => "Replayed commit then rebased result"
    CherryPick => "Cherry-picked commit then current result"
    Revert => "Reverted version then current result"
    Unknown => "Version B then version A"
  }
}

///| Commit-style description of the second side (`a81c932 "subject"`).
fn ConflictContext::source_b_commit(self : ConflictContext) -> String {
  describe_commit(
    {
      oid: self.source_b.oid,
      subject: self.source_b.subject,
      refs: self.source_b.refs,
    },
  )
}

///| Describes a commit by branch name when unambiguous, else by OID/subject.
///
/// Used for merge sides, where the branch names are the natural labels. Never
/// picks a name when several branches point at the commit (§5).
fn describe_named(identity : CommitIdentity) -> String {
  if identity.refs.length() == 1 {
    return identity.refs[0]
  }
  describe_commit(identity)
}

///| Describes a commit by short OID and subject (§6-8).
fn describe_commit(identity : CommitIdentity) -> String {
  let short = match identity.oid {
    Some(oid) => Some(short_oid(oid))
    None => None
  }
  match (short, identity.subject) {
    (Some(short), Some(subject)) => "\{short} \"\{subject}\""
    (Some(short), None) => short
    (None, Some(subject)) => subject
    (None, None) =>
      if identity.refs.length() == 1 {
        identity.refs[0]
      } else {
        "unknown commit"
      }
  }
}

///| First seven characters of an OID.
fn short_oid(oid : String) -> String {
  let end = if oid.length() < 7 { oid.length() } else { 7 }
  oid.substring(start=0, end=end)
}