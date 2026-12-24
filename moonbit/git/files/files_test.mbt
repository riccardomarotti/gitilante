// Unit tests for the NUL-delimited file list parser.

test "parses_nul_delimited_paths" {
  // GITILANTE_SEARCH_SPEC.md section 54: spaces, tabs and newlines in
  // file names must survive.
  let input = b"src/app.rs\x00with space.txt\x00tab\ttab.txt\x00new\nline.txt\x00citta\x00\x00"
  let files = @files.parse(input)
  assert_eq(
    files,
    ["src/app.rs", "with space.txt", "tab\ttab.txt", "new\nline.txt", "citta"],
  )
}

test "empty_input_is_an_empty_list" {
  assert_true(@files.parse(b"").is_empty())
}
