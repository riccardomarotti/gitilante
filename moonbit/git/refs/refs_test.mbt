// Unit tests for the ref parser, mirroring the Rust inline tests.

test "parses_local_and_remote_refs" {
  let input = b"abc123\x00refs/heads/main\nabc123\x00refs/remotes/origin/main\ndef456\x00refs/heads/feature\n"
  let entries = @refs.parse(input).unwrap()
  assert_eq(entries.length(), 3)
  assert_eq(entries[0], ("abc123", { name: "main", kind: @m.LocalBranch }))
  assert_eq(
    entries[1],
    ("abc123", { name: "origin/main", kind: @m.RemoteBranch }),
  )
  assert_eq(entries[2], ("def456", { name: "feature", kind: @m.LocalBranch }))
}

test "symbolic_remote_heads_are_skipped" {
  let input = b"abc123\x00refs/remotes/origin/HEAD\nabc123\x00refs/remotes/origin/main\n"
  let entries = @refs.parse(input).unwrap()
  assert_eq(entries.length(), 1)
  assert_eq(entries[0].1.name, "origin/main")
}

test "empty_input_is_an_empty_ref_list" {
  assert_true(@refs.parse(b"").unwrap().is_empty())
}

test "malformed_records_report_an_error" {
  match @refs.parse(b"only-one-field\n") {
    Err(_) => ()
    Ok(_) => fail("expected an error")
  }
}
