// Unit tests for operation-aware conflict labels.
// Port of tests/conflict.rs §9 (neutral labels) and §B (no ours/theirs).

test "unknown_operation_uses_neutral_labels" {
  let context = @context.ConflictContext::new(
    Unknown,
    Some("main"),
    @context.CommitIdentity::CommitIdentity(),
    @context.CommitIdentity::CommitIdentity(),
  )
  assert_eq(context.source_a.label, "VERSION A")
  assert_eq(context.source_b.label, "VERSION B")
  assert_eq(context.description(), None)
  assert_eq(context.use_a_action(), "Use version A")
  assert_eq(context.use_b_action(), "Use version B")
}

test "merge_labels_use_branch_names_and_avoid_ours_theirs" {
  let context = @context.ConflictContext::new(
    Merge,
    Some("main"),
    {
      oid: Some("1111111111111111111111111111111111111111"),
      subject: Some("main change"),
      refs: ["main"],
    },
    {
      oid: Some("2222222222222222222222222222222222222222"),
      subject: Some("feature change"),
      refs: ["feature"],
    },
  )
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
  assert_eq(context.a_then_b_action(), "Current then incoming")
  assert_eq(context.b_then_a_action(), "Incoming then current")
}

test "cherry_pick_labels_identify_the_commit" {
  let context = @context.ConflictContext::new(
    CherryPick,
    Some("main"),
    { oid: Some("1111111"), subject: None, refs: [] },
    {
      oid: Some("abcdef0123456789"),
      subject: Some("feature change"),
      refs: ["feature"],
    },
  )
  assert_eq(context.source_a.label, "CURRENT RESULT")
  assert_eq(
    context.source_b.label,
    "CHERRY-PICKED COMMIT \u{b7} abcdef0 \"feature change\"",
  )
  assert_eq(
    context.description(),
    Some("Cherry-pick of abcdef0 \"feature change\""),
  )
}

test "rebase_labels_the_replayed_commit" {
  let context = @context.ConflictContext::new(
    Rebase,
    Some("feature"),
    { oid: Some("1111111"), subject: None, refs: [] },
    {
      oid: Some("abcdef0123456789"),
      subject: Some("feature change"),
      refs: [],
    },
  )
  assert_eq(context.source_a.label, "REBASED RESULT")
  assert_true(
    context.source_b.label.has_prefix("COMMIT BEING REPLAYED \u{b7} "),
  )
  assert_true(context.source_b.label.contains("feature change"))
  assert_eq(context.use_a_action(), "Use rebased result")
  assert_eq(context.use_b_action(), "Use replayed commit")
  assert_false(context.source_a.label.contains("current branch"))
}

test "revert_labels_the_reverted_version" {
  let context = @context.ConflictContext::new(
    Revert,
    Some("main"),
    { oid: Some("1111111"), subject: None, refs: [] },
    { oid: Some("abcdef0123456789"), subject: Some("reverted change"), refs: [] },
  )
  assert_eq(context.source_a.label, "CURRENT RESULT")
  assert_true(
    context.source_b.label.has_prefix("REVERTED VERSION \u{b7} from reverting "),
  )
  assert_eq(context.use_b_action(), "Use reverted version")
  assert_eq(context.description(), Some("Revert of abcdef0 \"reverted change\""))
}

test "multiple_refs_never_pick_a_branch_name" {
  let context = @context.ConflictContext::new(
    Merge,
    None,
    { oid: None, subject: None, refs: [] },
    {
      oid: Some("abcdef0123"),
      subject: Some("shared"),
      refs: ["one", "two"],
    },
  )
  assert_eq(context.source_b.label, "INCOMING \u{b7} abcdef0 \"shared\"")
  assert_eq(context.description(), Some("Merge abcdef0 \"shared\""))
  // Without a branch, the current label has no middle dot suffix.
  assert_eq(context.source_a.label, "CURRENT")
}