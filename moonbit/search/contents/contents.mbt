// Contents provider: working tree file contents
// (GITILANTE_SEARCH_SPEC.md sections 17-22).
//
// Tracked files go through `git grep` (section 18); untracked, non-ignored
// files are scanned with the same matcher (section 19), skipping binaries
// and oversized files (section 20). `Contents` means the working tree: the
// history has its own `History Changes` scope (section 17).

///| Minimum query length for this scope (GITILANTE_SEARCH_SPEC.md §34).
let min_query_chars : Int = 2

///| Files bigger than this are never scanned (section 20).
let max_search_file_size : Int64 = 4194304L

///| Prefix inspected for binary detection (section 20).
let binary_sniff : Int = 8192

///| Searches the working tree contents: tracked files with Git, untracked and
///| non-ignored files with a defensive scan (sections 18-19).
pub async fn search(
  query : @query.SearchQuery,
  repo : @grepo.Repository,
  untracked : Array[String],
) -> Array[@result.SearchResult] raise {
  let results : Array[@result.SearchResult] = []
  if query.text.iter().count() < min_query_chars {
    return results
  }
  let case_sensitive = query.is_case_sensitive()
  // Tracked files: Git already knows them best (section 18).
  let found = try {
    @grep.grep(repo.root, query.text, case_sensitive, query.regex)
  } catch {
    _ => []
  }
  for match_line in found {
    if results.length() >= @result.search_results_per_provider {
      return results
    }
    let ranges = match_ranges(match_line.text, query)
    if ranges.is_empty() {
      continue
    }
    results.push(
      @result.Content(
        {
          path: match_line.path,
          line_number: match_line.line_number,
          column: Some(match_line.column),
          snippet: match_line.text,
          match_ranges: ranges,
        },
      ),
    )
  }
  // Untracked, non-ignored files (section 19).
  for path in untracked {
    if results.length() >= @result.search_results_per_provider {
      break
    }
    scan_file(repo.root, path, query, results)
  }
  results
}

///| Streams one file line by line, defensively (GITILANTE_SEARCH_SPEC.md
///| sections 19-20): binaries and oversized files are skipped silently.
pub async fn scan_file(
  root : String,
  path : String,
  query : @query.SearchQuery,
  results : Array[@result.SearchResult],
) -> Unit raise {
  let full = "\{root}/\{path}"
  let size = try {
    @fs.file_size(full)
  } catch {
    _ => return
  }
  if size > max_search_file_size {
    return
  }
  let bytes = try {
    @fs.read_binary(full)
  } catch {
    _ => return
  }
  // A NUL in the prefix marks a binary file (section 20).
  let sniff = if bytes.length() < binary_sniff {
    bytes.length()
  } else {
    binary_sniff
  }
  for index in 0..<sniff {
    if bytes[index] == 0 {
      return
    }
  }
  let mut line_number = 0
  let content = @utf8.decode_lossy(bytes)
  let lines = split_lines_inclusive(content)
  for line in lines {
    line_number += 1
    if results.length() >= @result.search_results_per_provider {
      return
    }
    let snippet = trim_trailing_newline(line)
    let ranges = match_ranges(snippet, query)
    if ranges.is_empty() {
      continue
    }
    results.push(
      @result.Content(
        {
          path,
          line_number,
          column: Some(ranges[0].start + 1),
          snippet,
          match_ranges: ranges,
        },
      ),
    )
  }
}

///| Match ranges of one line (always recomputed with the shared matcher so
///| every scope agrees, GITILANTE_SEARCH_SPEC.md section 8).
fn match_ranges(
  text : String,
  query : @query.SearchQuery,
) -> Array[@result.MatchRange] {
  let ranges : Array[@result.MatchRange] = []
  for (start, end) in @matcher.find_matches_auto(text, query).unwrap_or([]) {
    ranges.push({ start, end })
  }
  ranges
}

///| Splits content into newline-terminated lines (CRLF preserved).
fn split_lines_inclusive(text : String) -> Array[String] {
  let lines = []
  let chars = text.iter().to_array()
  let current = StringBuilder()
  for char in chars {
    current.write_char(char)
    if char == '\n' {
      lines.push(current.to_string())
      current.reset()
    }
  }
  if !current.is_empty() {
    lines.push(current.to_string())
  }
  lines
}

///| Strips trailing newlines of a line, like the reference's
///| `trim_end_matches('\n')` on the lossy text.
fn trim_trailing_newline(line : String) -> String {
  let mut end = line.length()
  while end > 0 && line[end - 1] == '\n' {
    end -= 1
  }
  line[:end].to_string()
}