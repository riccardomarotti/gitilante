// Unit tests for conflict classification and intraline comparison.
// Port of tests/conflict.rs §31 (intraline_marks).

///| §31 — near-identical lines get intraline marks on both sides.
test "intraline_marks_highlight_the_changed_parts" {
  let (marks_a, marks_b) = @presentation.intraline_marks(b"timeout = 10\n", b"timeout = 30\n")
  assert_eq(marks_a.marks.length(), 1)
  assert_eq(marks_b.marks.length(), 1)
  for marks in [marks_a.marks, marks_b.marks] {
    assert_false(marks[0].is_empty())
    // The changed digits live inside "10" / "30" (columns 10..12).
    for (start, end) in marks[0] {
      assert_true(start >= 10 && end <= 12)
    }
  }
  // Completely different lines get no pairing at all (§31).
  let (marks_a, marks_b) = @presentation.intraline_marks(
    b"alpha\n",
    b"1234567890 qwerty asdfgh zxcv\n",
  )
  for spans in marks_a.marks {
    assert_true(spans.is_empty())
  }
  for spans in marks_b.marks {
    assert_true(spans.is_empty())
  }
}

///| Binary detection follows Git's NUL-in-first-8000-bytes rule.
test "is_binary_detects_nul_bytes" {
  assert_false(@presentation.is_binary(b"plain text\n"))
  assert_true(@presentation.is_binary(b"with\x00nul\n"))
  assert_false(@presentation.is_binary(b""))
}