// Unit tests for the `git status --porcelain=v2` parser, mirroring the
// inline tests of the Rust reference implementation.

///| Joins record fragments with NUL terminators, like `git status -z`.
fn records(parts : Array[Bytes]) -> Bytes {
  let output = @buffer.Buffer()
  for part in parts {
    output.write_bytesview(part.exact_view())
    output.write_byte(0)
  }
  output.to_bytes()
}

test "parses_branch_headers" {
  let input = records([
    b"# branch.oid 3421e7af013d6385bd60bada8908aed0b838cecc",
    b"# branch.head main",
    b"# branch.upstream origin/main",
    b"# branch.ab +1 -2",
  ])
  let status = @status.parse(input).unwrap()
  assert_eq(
    status.branch.oid,
    Some("3421e7af013d6385bd60bada8908aed0b838cecc"),
  )
  assert_eq(status.branch.head, @m.Branch("main"))
  assert_eq(status.branch.upstream, Some("origin/main"))
  assert_eq(status.branch.ahead, Some(1))
  assert_eq(status.branch.behind, Some(2))
  assert_true(status.entries.is_empty())
}

test "parses_unborn_branch" {
  let status = @status.parse(records([b"# branch.oid (initial)", b"# branch.head main"])).unwrap()
  assert_eq(status.branch.oid, None)
  assert_eq(status.branch.head, @m.Branch("main"))
}

test "parses_detached_head" {
  let status = @status.parse(records([b"# branch.oid 3421e7af", b"# branch.head (detached)"])).unwrap()
  assert_eq(status.branch.head, @m.Detached)
}

test "parses_ordinary_entry" {
  let status = @status.parse(
    records([b"1 M. N... 100644 100644 100644 587be6b4c3 b77b4eb1d9 src/file.rs"]),
  ).unwrap()
  assert_eq(status.entries.length(), 1)
  let entry = status.entries[0]
  assert_eq(entry.path, "src/file.rs")
  assert_eq(entry.orig_path, None)
  assert_eq(entry.staged_change(), Some(@m.Modified))
  assert_eq(entry.unstaged_change(), None)
}

test "renamed_entry_consumes_original_path_field" {
  let input = records([
    b"2 R. N... 100644 100644 100644 7898192261 7898192261 R100 new name.txt",
    b"old name.txt",
    b"1 .M N... 100644 100644 100644 6178079822 6178079822 other.txt",
  ])
  let status = @status.parse(input).unwrap()
  assert_eq(status.entries.length(), 2)
  let renamed = status.entries[0]
  assert_eq(renamed.path, "new name.txt")
  assert_eq(renamed.orig_path, Some("old name.txt"))
  assert_eq(renamed.staged_change(), Some(@m.Renamed))
  let next = status.entries[1]
  assert_eq(next.path, "other.txt")
  assert_eq(next.unstaged_change(), Some(@m.Modified))
}

test "parses_untracked_and_ignored_entries" {
  let status = @status.parse(records([b"? new file.rs", b"! ignored.txt"])).unwrap()
  assert_true(status.entries[0].is_untracked())
  assert_true(status.entries[1].is_ignored())
}

test "parses_unmerged_entry" {
  let status = @status.parse(
    records([
      b"u UU N... 100644 100644 100644 100644 587be6b4c3 b77b4eb1d9 3f2c8a1d4e conflict.txt",
    ]),
  ).unwrap()
  assert_true(status.entries[0].is_unmerged())
}

test "pathnames_decode_lossily" {
  let status = @status.parse(records([b"? weird\n\tname \xe2\x98\x83.txt"])).unwrap()
  // UTF-8 paths survive as text; the reference keeps raw bytes, while this
  // port stores paths as (possibly lossy) strings.
  assert_eq(status.entries[0].path, "weird\n\tname \u{2603}.txt")
}

test "malformed_records_report_an_error" {
  assert_true(is_error(@status.parse(records([b"1 M."]))))
  assert_true(
    is_error(
      @status.parse(
        records([b"2 R. N... 100644 100644 100644 7898192261 7898192261 R100 new.txt"]),
      ),
    ),
  )
  assert_true(is_error(@status.parse(records([b"3 nonsense"]))))
  assert_true(is_error(@status.parse(records([b"# branch.ab 1 2"]))))
}

///| True when a result is an error.
fn[T] is_error(result : Result[T, String]) -> Bool {
  match result {
    Err(_) => true
    Ok(_) => false
  }
}

test "empty_input_is_a_clean_repository" {
  let status = @status.parse(b"").unwrap()
  assert_true(status.entries.is_empty())
}

///| Full `u` record with every stage present.
let uu_record : Bytes = b"u UU N... 100644 100644 100644 100644 1111111111111111111111111111111111111111 2222222222222222222222222222222222222222 3333333333333333333333333333333333333333 file.txt"

test "parses_unmerged_stage_metadata" {
  let status = @status.parse(records([uu_record])).unwrap()
  let info = status.entries[0].unmerged().unwrap()
  assert_eq(info.code, @m.BothModified)
  assert_eq(info.submodule, @m.NotSubmodule)
  assert_eq(info.base, { mode: Some(0o100644), oid: Some("1111111111111111111111111111111111111111") })
  assert_eq(info.stage2, { mode: Some(0o100644), oid: Some("2222222222222222222222222222222222222222") })
  assert_eq(info.stage3, { mode: Some(0o100644), oid: Some("3333333333333333333333333333333333333333") })
  assert_eq(info.worktree_mode, Some(0o100644))
}

test "parses_every_unmerged_code" {
  let cases = [
    (b"UU", @m.BothModified),
    (b"AA", @m.BothAdded),
    (b"AU", @m.AddedByUs),
    (b"UA", @m.AddedByThem),
    (b"DU", @m.DeletedByUs),
    (b"UD", @m.DeletedByThem),
    (b"DD", @m.BothDeleted),
  ]
  for index, (xy, code) in cases {
    let record = uu_record.to_array()
    record[2] = xy[0]
    record[3] = xy[1]
    let status = @status.parse(records([Bytes::from_array(record)])).unwrap()
    assert_eq(status.entries[0].unmerged().unwrap().code, code)
    assert_eq(code.as_xy(), @utf8.decode(xy.exact_view()).to_string())
    ignore(index)
  }
}

test "absent_stages_are_none" {
  // Deleted by us: stage 3 has no mode and an all-zero OID.
  let status = @status.parse(
    records([
      b"u DU N... 100644 100644 000000 0 1111111111111111111111111111111111111111 2222222222222222222222222222222222222222 0000000000000000000000000000000000000000 file.txt",
    ]),
  ).unwrap()
  let info = status.entries[0].unmerged().unwrap()
  assert_eq(info.worktree_mode, None)
  assert_true(info.stage3.is_absent())
  assert_eq(info.stage3, { mode: None, oid: None })
  assert_false(info.stage2.is_absent())
}

test "parses_submodule_state_letters" {
  let record = uu_record.to_array()
  record[5] = b'S'
  record[6] = b'M'
  record[7] = b'U'
  record[8] = b'.'
  let status = @status.parse(records([Bytes::from_array(record)])).unwrap()
  assert_eq(
    status.entries[0].unmerged().unwrap().submodule,
    @m.Submodule(commit=b'M', tracked=b'U', untracked=b'.'),
  )
}

test "rejects_unknown_unmerged_code" {
  let record = uu_record.to_array()
  record[2] = b'X'
  record[3] = b'U'
  assert_true(is_error(@status.parse(records([Bytes::from_array(record)]))))
}