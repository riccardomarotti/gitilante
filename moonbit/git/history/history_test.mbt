// Unit tests for the `git log` record parser, mirroring the Rust inline tests.

test "parses_commits_with_metadata" {
  let input = b"3421e7af01\x0048b811915f 66719ece15\x00Ada Lovelace\x00ada@example.com\x001790138795\x00Add Phase 4\n66719ece15\x00\x00Ada Lovelace\x00ada@example.com\x001790103508\x00Initial commit\n"
  let commits = @history.parse(input).unwrap()
  assert_eq(commits.length(), 2)
  assert_eq(commits[0].oid, "3421e7af01")
  assert_eq(commits[0].parents, ["48b811915f", "66719ece15"])
  assert_eq(commits[0].author_name, "Ada Lovelace")
  assert_eq(commits[0].author_email, "ada@example.com")
  assert_eq(commits[0].author_time, 1790138795L)
  assert_eq(commits[0].subject, "Add Phase 4")
  assert_true(commits[1].parents.is_empty())
}

test "short_oid_is_seven_characters" {
  let commits = @history.parse(b"3421e7af013d6385\x00\x00a\x00a@a\x001\x00subject\n").unwrap()
  assert_eq(commits[0].short_oid(), "3421e7a")
}

test "empty_input_is_an_empty_history" {
  assert_true(@history.parse(b"").unwrap().is_empty())
}

test "malformed_records_report_an_error" {
  match @history.parse(b"only\x00three\n") {
    Err(_) => ()
    Ok(_) => fail("expected an error")
  }
  match @history.parse(b"oid\x00\x00name\x00mail\x00not-a-time\x00subject\n") {
    Err(_) => ()
    Ok(_) => fail("expected an error")
  }
}