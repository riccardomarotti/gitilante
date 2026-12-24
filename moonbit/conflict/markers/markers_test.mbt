// Unit tests for conflict marker parsing and resolution building.
// Port of tests/conflict.rs §71-§80 and marker-related cases.

///| Plain segment bytes at the given position.
fn plain(file : @model.ConflictFile, index : Int) -> Bytes raise {
  match file.parts[index] {
    @model.Plain(bytes) => bytes
    _ => fail("expected a plain part")
  }
}

///| §71 — basic markers with labels, reconstruction on source B.
test "marker_parser_basic" {
  let input = b"before\n<<<<<<< HEAD\ntimeout = 10\n=======\ntimeout = 30\n>>>>>>> feature\nafter\n"
  let file = @markers.parse(input).unwrap()
  assert_eq(file.conflict_count(), 1)
  assert_eq(plain(file, 0), b"before\n")
  assert_eq(plain(file, 2), b"after\n")
  let block = file.conflicts()[0]
  assert_eq(block.id, 1)
  assert_eq(block.source_a, b"timeout = 10\n")
  assert_eq(block.source_b, b"timeout = 30\n")
  assert_eq(block.base, None)
  assert_eq(block.marker_a, Some("HEAD"))
  assert_eq(block.marker_base, None)
  assert_eq(block.marker_b, Some("feature"))
  let resolved = file.build_resolved([@resolution.SourceB]).unwrap()
  assert_eq(resolved, b"before\ntimeout = 30\nafter\n")
}

///| §72 — diff3 markers expose the common base.
test "marker_parser_diff3" {
  let input = b"<<<<<<< HEAD\ntimeout = 10\n||||||| base\ntimeout = 20\n=======\ntimeout = 30\n>>>>>>> feature\n"
  let file = @markers.parse(input).unwrap()
  let block = file.conflicts()[0]
  assert_eq(block.source_a, b"timeout = 10\n")
  assert_eq(block.base, Some(b"timeout = 20\n"))
  assert_eq(block.source_b, b"timeout = 30\n")
  assert_eq(block.marker_base, Some("base"))
}

///| §73 — multiple conflicts keep every plain segment byte-for-byte.
test "marker_parser_multiple_conflicts" {
  let input = b"plain1\n<<<<<<<\na1\n=======\nb1\n>>>>>>>\nplain2\n<<<<<<<\na2\n=======\nb2\n>>>>>>>\nplain3"
  let file = @markers.parse(input).unwrap()
  assert_eq(file.conflict_count(), 2)
  assert_eq(plain(file, 0), b"plain1\n")
  assert_eq(plain(file, 2), b"plain2\n")
  assert_eq(plain(file, 4), b"plain3")
  let resolved = file.build_resolved([@resolution.SourceA, @resolution.SourceAThenB]).unwrap()
  assert_eq(resolved, b"plain1\na1\nplain2\na2\nb2\nplain3")
}

///| §74 — trailing whitespace, CRLF and a missing EOF newline survive untouched.
test "marker_parser_preserves_bytes" {
  let input = b"a  \r\n<<<<<<< HEAD\r\nx \r\n=======\r\ny\r\n>>>>>>> tail\r\nend"
  let file = @markers.parse(input).unwrap()
  let block = file.conflicts()[0]
  assert_eq(block.source_a, b"x \r\n")
  assert_eq(block.source_b, b"y\r\n")
  assert_eq(block.marker_b, Some("tail"))
  let resolved = file.build_resolved([@resolution.Custom(b"")]).unwrap()
  assert_eq(resolved, b"a  \r\nend")
}

///| §75 — incomplete or inconsistent markers fail instead of guessing.
test "marker_parser_rejects_malformed_structures" {
  // Unterminated block.
  assert_true(@markers.parse(b"<<<<<<< HEAD\nx\n=======\ny\n") is Err(_))
  // Split marker without a closing marker.
  assert_true(@markers.parse(b"a\n<<<<<<< HEAD\nx\n") is Err(_))
  // Nested opener inside a block.
  assert_true(
    @markers.parse(b"<<<<<<<\nx\n<<<<<<<\ny\n=======\nz\n>>>>>>>\n") is Err(_),
  )
  // Second base marker inside the base section.
  assert_true(
    @markers.parse(b"<<<<<<<\nx\n||||||| b\ny\n||||||| c\nz\n=======\nm\n>>>>>>>\n") is Err(_),
  )
  // Split marker repeated inside source B.
  assert_true(
    @markers.parse(b"<<<<<<<\nx\n=======\ny\n=======\nz\n>>>>>>>\n") is Err(_),
  )
}

///| Marker-looking lines outside a conflict are ordinary content.
test "marker_looking_lines_outside_blocks_are_content" {
  let input = b"Title\n=======\n\n>>>>>>> quote\nbody\n"
  let file = @markers.parse(input).unwrap()
  assert_eq(file.conflict_count(), 0)
  assert_eq(file.parts.length(), 1)
  assert_eq(plain(file, 0), input)
}

///| Labels are opaque text: spaces and Unicode survive, absence maps to `None`.
test "marker_labels_are_opaque" {
  let input = @utf8.encode("<<<<<<< HEAD con spazi\nx\n=======\ny\n>>>>>>> fix \u{fc}nicode\n")
  let file = @markers.parse(input).unwrap()
  let block = file.conflicts()[0]
  assert_eq(block.marker_a, Some("HEAD con spazi"))
  assert_eq(block.marker_b, Some("fix \u{fc}nicode"))
  let unlabeled = @markers.parse(b"<<<<<<<\nx\n=======\ny\n>>>>>>>\n").unwrap()
  let block = unlabeled.conflicts()[0]
  assert_eq(block.marker_a, None)
  assert_eq(block.marker_b, None)
}

///| §80 — every resolution choice rebuilds the file exactly.
test "resolution_choices_rebuild_exactly" {
  let file = @markers.parse(b"pre\n<<<<<<<\na1\na2\n=======\nb\n>>>>>>>\npost").unwrap()
  let cases = [
    (@resolution.SourceA, b"pre\na1\na2\npost"),
    (@resolution.SourceB, b"pre\nb\npost"),
    (@resolution.SourceAThenB, b"pre\na1\na2\nb\npost"),
    (@resolution.SourceBThenA, b"pre\nb\na1\na2\npost"),
    (@resolution.Custom(b"mix\n"), b"pre\nmix\npost"),
  ]
  for (resolution, expected) in cases {
    assert_eq(file.build_resolved([resolution]).unwrap(), expected)
  }
}

///| Unresolved blocks and wrong resolution counts fail the build.
test "build_requires_every_conflict_resolved" {
  let file = @markers.parse(b"<<<<<<<\nx\n=======\ny\n>>>>>>>\n").unwrap()
  let unresolved = file.build_resolved([@resolution.Unresolved])
  assert_true(unresolved is Err(@resolution.BuildError::Unresolved(1)))
  let mismatch = file.build_resolved([])
  assert_true(
    mismatch is Err(@resolution.BuildError::ResolutionCountMismatch(1, 0)),
  )
}