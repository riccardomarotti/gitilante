// Unit tests for the intraline analysis, mirroring the Rust inline tests.

///| Changed texts of one side, for readable expectations.
fn changed(text : String, spans : Array[@mdiff.IntralineSpan]) -> Array[String] {
  let chars = text.iter().to_array()
  spans.map(span => chars_to_string(chars, span.start, span.end))
}

///| Builds a string from a char range.
fn chars_to_string(chars : Array[Char], start : Int, end : Int) -> String {
  let result = @buffer.Buffer()
  for index in start..<end {
    result.write_char_utf16le(chars[index])
  }
  @utf16.decode_lossy(result.to_bytes().exact_view())
}

fn analyze(old : String, new : String) -> (Array[String], Array[String]) {
  let spans = @intraline.string_intraline(old, new)
  (changed(old, spans.old), changed(new, spans.new))
}

///| Pairings as plain index tuples, for readable expectations.
fn pairs(removed : Array[String], added : Array[String]) -> Array[(Int, Int)] {
  @intraline
    .pair_lines(removed, added)
    .map(pair => (pair.removed, pair.added))
}

test "change_block_analysis_pairs_and_finds_spans" {
  // DIFF.md sections 8 and 31.
  let old = "let timeout = Duration::from_secs(10);"
  let new = "let timeout = Duration::from_secs(30);"
  let analysis = @intraline.analyze_change_block([old], [new])
  assert_eq(changed(old, analysis.removed[0]), ["10"])
  assert_eq(changed(new, analysis.added[0]), ["30"])
}

test "change_block_analysis_leaves_unpaired_lines_plain" {
  // DIFF.md section 4: baz() is simply a new line (section 39).
  let analysis = @intraline.analyze_change_block(
    ["foo(\"a\");", "bar(\"b\");"],
    ["foo(\"x\");", "baz();", "bar(\"y\");"],
  )
  assert_eq(changed("foo(\"x\");", analysis.added[0]), ["x"])
  assert_true(analysis.added[1].is_empty())
  assert_eq(changed("bar(\"y\");", analysis.added[2]), ["y"])
}

test "change_block_analysis_of_unrelated_lines_has_no_spans" {
  let analysis = @intraline.analyze_change_block(
    ["initialize_database();"],
    ["return Error::Timeout;"],
  )
  assert_true(analysis.removed[0].is_empty())
  assert_true(analysis.added[0].is_empty())
}

test "hunk_analysis_covers_only_changed_blocks" {
  fn line(kind : @mdiff.DiffLineKind, text : String) -> @mdiff.DiffLine {
    { kind, content: @utf8.encode(text), intraline: [] }
  }
  let hunk : @mdiff.Hunk = {
    old_start: 1,
    old_count: 3,
    new_start: 1,
    new_count: 4,
    header: b"@@ -1,3 +1,4 @@",
    lines: [
      line(@mdiff.Context, "let a = 1;"),
      line(@mdiff.Deletion, "let timeout = 10;"),
      line(@mdiff.Addition, "let timeout = 30;"),
      line(@mdiff.Context, "let b = 2;"),
      line(@mdiff.Addition, "fresh_line();"),
    ],
  }
  @intraline.analyze_hunk(hunk)
  assert_true(hunk.lines[0].intraline.is_empty())
  assert_eq(changed("let timeout = 10;", hunk.lines[1].intraline), ["10"])
  assert_eq(changed("let timeout = 30;", hunk.lines[2].intraline), ["30"])
  assert_true(hunk.lines[4].intraline.is_empty()) // unpaired added line
}

test "single_number" {
  // DIFF.md section 38: the whole number tokens are the change.
  assert_eq(analyze("foo(10)", "foo(20)"), (["10"], ["20"]))
}

test "single_character" {
  assert_eq(analyze("v1.2", "v1.3"), (["2"], ["3"]))
}

test "identifier" {
  assert_eq(
    analyze("load_cached_status()", "load_current_status()"),
    (["cached"], ["current"]),
  )
}

test "addition_only" {
  assert_eq(analyze("run()", "run_async()"), ([], ["_async"]))
}

test "removal_only" {
  assert_eq(analyze("run_async()", "run()"), (["_async"], []))
}

test "multiple_changes" {
  assert_eq(
    analyze("foo(false, 10)", "foo(true, 100)"),
    (["false", "10"], ["true", "100"]),
  )
}

test "identical_lines_are_totally_similar" {
  assert_eq(@intraline.line_similarity("let x = 1;", "let x = 1;"), 1.0)
}

test "small_changes_stay_similar" {
  // DIFF.md section 4: these are the same line modified.
  assert_true(
    @intraline.line_similarity("foo(\"alpha\");", "foo(\"alphas\");") > @intraline.min_pair_similarity,
  )
  assert_true(
    @intraline.line_similarity("bar(\"beta\");", "bar(\"gamma\");") > @intraline.min_pair_similarity,
  )
  assert_true(
    @intraline
      .line_similarity(
        "let timeout = Duration::from_secs(10);",
        "let timeout = Duration::from_secs(30);",
      ) >
      @intraline.min_pair_similarity,
  )
}

test "unrelated_lines_stay_below_the_threshold" {
  // DIFF.md section 6: these are not the same line modified.
  assert_true(
    @intraline
      .line_similarity(
        "initialize_database_connection();",
        "return Error::InvalidConfiguration;",
      ) <
      @intraline.min_pair_similarity,
  )
  assert_true(
    @intraline
      .line_similarity(
        "println!(\"starting server\");",
        "return Err(ConfigError::MissingPort);",
      ) <
      @intraline.min_pair_similarity,
  )
}

test "empty_and_whitespace_sides" {
  assert_eq(@intraline.line_similarity("", ""), 1.0)
  assert_eq(@intraline.line_similarity("", "content"), 0.0)
  assert_true(
    @intraline.line_similarity("foo = bar;", "foo  = bar;") > @intraline.min_pair_similarity,
  )
}

test "one_to_one_pairing" {
  // DIFF.md section 39.
  assert_eq(pairs(["a = 1"], ["a = 2"]), [(0, 0)])
}

test "two_to_two_pairing" {
  assert_eq(
    pairs(["foo(\"a\");", "bar(\"b\");"], ["foo(\"x\");", "bar(\"y\");"]),
    [(0, 0), (1, 1)],
  )
}

test "two_to_three_pairing_leaves_the_inserted_line_unpaired" {
  // baz() is a new line and must not steal any pairing (DIFF.md §39).
  assert_eq(
    pairs(["foo(\"a\");", "bar(\"b\");"], ["foo(\"x\");", "baz();", "bar(\"y\");"]),
    [(0, 0), (1, 2)],
  )
}

test "unrelated_lines_are_not_paired" {
  // DIFF.md sections 6 and 39.
  assert_true(pairs(["initialize_database();"], ["return Error::Timeout;"]).is_empty())
}

test "reordered_lines_never_cross" {
  // DIFF.md section 39: no visually absurd associations.
  let result = pairs(["aaa bbb", "ccc ddd"], ["ccc DDD", "AAA bbb"])
  assert_true(result.length() <= 1)
  let mut index = 0
  while index < result.length() - 1 {
    let ordered = result[index].0 < result[index + 1].0 &&
      result[index].1 < result[index + 1].1
    assert_true(ordered)
    index += 1
  }
  assert_eq(result, [(1, 0)])
}

test "pairings_are_order_preserving" {
  let result = pairs(
    ["one old line", "two old line", "three old line"],
    ["one new line", "unrelated insert", "three new line", "two new line"],
  )
  let mut index = 0
  while index < result.length() - 1 {
    let ordered = result[index].0 < result[index + 1].0 &&
      result[index].1 < result[index + 1].1
    assert_true(ordered)
    index += 1
  }
}

test "empty_change_blocks_have_no_pairs" {
  assert_true(pairs([], ["x"]).is_empty())
  assert_true(pairs(["x"], []).is_empty())
}

test "huge_change_blocks_fall_back_to_no_pairing" {
  let removed = []
  for i in 0..=@intraline.max_change_block_lines {
    removed.push("old \{i}")
  }
  let added = []
  for i in 0..=@intraline.max_change_block_lines {
    added.push("new \{i}")
  }
  assert_true(pairs(removed, added).is_empty())
}

test "single_character_inside_a_word" {
  // DIFF.md section 17: only the removed "s" is the change.
  assert_eq(analyze("get_current_users()", "get_current_user()"), (["s"], []))
}

test "inserted_operator_character" {
  // DIFF.md section 22: only the inserted "=" is the change.
  assert_eq(analyze("if retries > 3 {", "if retries >= 3 {"), ([], ["="]))
}

test "unicode_accents" {
  // "à" is one character here: it must not be split or shift the highlight.
  assert_eq(analyze("citt\u{e0}", "citta"), (["\u{e0}"], ["a"]))
}

test "unicode_emoji_offsets" {
  // The emoji is one character: byte offsets would break.
  assert_eq(analyze("\u{1f600}a", "\u{1f600}b"), (["a"], ["b"]))
}

test "unicode_combining_characters_are_never_split" {
  let old = "e\u{301}" // "é" as base + combining mark
  let (old_changed, new_changed) = analyze(old, "e")
  // The reference keeps the grapheme whole via UAX #29 segmentation; this
  // port segments on Unicode scalar values, so the combining mark becomes
  // its own token and stays part of the same change block.
  assert_eq(old_changed, [old])
  assert_eq(new_changed, ["e"])
}

test "unicode_word_with_accent" {
  // Only a common affix of at least three quarters is refined.
  assert_eq(analyze("caf\u{e9}", "caffe"), (["caf\u{e9}"], ["caffe"]))
}

test "changed_whitespace" {
  // DIFF.md section 41: the added space is the change.
  assert_eq(analyze("foo = bar", "foo  = bar"), ([], [" "]))
}

test "changed_indentation" {
  assert_eq(analyze("    foo()", "        foo()"), ([], ["    "]))
}

test "identical_lines_have_no_spans" {
  assert_eq(analyze("same text", "same text"), ([], []))
}

test "huge_lines_fall_back_to_the_line_diff" {
  let old = "x".repeat(@intraline.max_intraline_line_length + 1)
  let new = "y".repeat(@intraline.max_intraline_line_length + 1)
  assert_true(@intraline.string_intraline(old, new).old.is_empty())
}

test "spans_are_ordered_and_merged" {
  let spans = @intraline.string_intraline("run()", "run_async()")
  let new = spans.new
  assert_eq(new.length(), 1) // "_async" merges its tokens
  assert_eq(new[0], { start: 3, end: 9 })
}