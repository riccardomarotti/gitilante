// Files provider: fuzzy path matching
// (GITILANTE_SEARCH_SPEC.md sections 13-15).
//
// The query is split on whitespace and every token must match the path
// ("hist rs"). Results are ranked by the best tier per token: exact basename,
// basename prefix, basename substring, basename fuzzy, whole path
// (section 14). The ranking is small and deterministic.

///| Fuzzy file search over the paths of the working tree.
pub fn search(
  query : @query.SearchQuery,
  files : Array[String],
) -> Array[@result.SearchResult] {
  let tokens = split_whitespace(query.text)
  let results : Array[@result.SearchResult] = []
  if tokens.is_empty() {
    return results
  }
  let case_sensitive = query.is_case_sensitive()
  let scored : Array[(Int, String)] = []
  for path in files {
    match path_tier(path, tokens, case_sensitive) {
      Some(tier) => scored.push((tier, path))
      None => ()
    }
  }
  // Deterministic: worst token tier first, then the path itself.
  // Note: `String::compare` is length-first in this core version; path
  // ordering uses `lexical_compare` to match Rust's lexicographic Ord.
  scored.sort_by((a, b) => {
    if a.0 != b.0 {
      a.0 - b.0
    } else {
      a.1.lexical_compare(b.1)
    }
  })
  for index in 0..<scored.length() {
    if index >= @result.search_results_per_provider {
      break
    }
    let path = scored[index].1
    results.push(@result.File({ path, name: file_name(path) }))
  }
  results
}

///| Tier of a path: the worst tier among the tokens, `None` when a token does
///| not match at all (GITILANTE_SEARCH_SPEC.md section 14).
fn path_tier(
  path : String,
  tokens : Array[String],
  case_sensitive : Bool,
) -> Int? {
  let full = path
  let name = file_name(path)
  let mut worst = 0
  for token in tokens {
    match token_tier(name, full, token, case_sensitive) {
      Some(tier) => if tier > worst {
        worst = tier
      }
      None => return None
    }
  }
  Some(worst)
}

fn token_tier(
  name : String,
  full : String,
  token : String,
  case_sensitive : Bool,
) -> Int? {
  if @matcher.text_equals(name, token, case_sensitive) {
    return Some(0)
  }
  if @matcher.text_starts_with(name, token, case_sensitive) {
    return Some(1)
  }
  if @matcher.text_contains(name, token, case_sensitive) {
    return Some(2)
  }
  if fuzzy(name, token, case_sensitive) {
    return Some(3)
  }
  if @matcher.text_contains(full, token, case_sensitive) {
    return Some(4)
  }
  None
}

///| Subsequence match: every needle character appears in order (section 14).
fn fuzzy(haystack : String, needle : String, case_sensitive : Bool) -> Bool {
  let hay_chars = haystack.iter().to_array()
  let mut position = 0
  for needle_char in needle.iter() {
    let mut found = false
    while position < hay_chars.length() && !found {
      if @matcher.chars_match(needle_char, hay_chars[position], case_sensitive) {
        found = true
      }
      position += 1
    }
    if !found {
      return false
    }
  }
  true
}

///| The final path component of a repository-relative path.
pub fn file_name(path : String) -> String {
  match path.rev_find("/") {
    Some(index) => path.substring(start=index + 1, end=path.length())
    None => path
  }
}

///| Splits a query on whitespace, dropping empty pieces.
fn split_whitespace(text : String) -> Array[String] {
  let tokens = []
  let current = StringBuilder()
  let mut has_chars = false
  for char in text.iter() {
    if char == ' ' || char == '\t' || char == '\n' || char == '\r' {
      if has_chars {
        tokens.push(current.to_string())
        current.reset()
        has_chars = false
      }
    } else {
      current.write_char(char)
      has_chars = true
    }
  }
  if has_chars {
    tokens.push(current.to_string())
  }
  tokens
}