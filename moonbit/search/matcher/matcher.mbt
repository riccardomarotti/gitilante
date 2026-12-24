// Shared text matching for every search scope
// (GITILANTE_SEARCH_SPEC.md sections 8 and 40).
//
// The local search and the providers use the same matcher, so the semantics
// never drift apart. Offsets are always character based (Unicode scalar
// values): GTK text iterators and the result models speak characters, never
// bytes.

///| Compares two characters under the requested case mode (shared by the
///| providers, GITILANTE_SEARCH_SPEC.md section 8).
pub fn chars_match(needle : Char, haystack : Char, case_sensitive : Bool) -> Bool {
  if case_sensitive {
    needle == haystack
  } else {
    needle.to_string().to_lower() == haystack.to_string().to_lower()
  }
}

fn fold(text : String, case_sensitive : Bool) -> String {
  if case_sensitive {
    text
  } else {
    text.to_lower()
  }
}

///| Whole-text equality under the requested case mode.
pub fn text_equals(haystack : String, needle : String, case_sensitive : Bool) -> Bool {
  fold(haystack, case_sensitive) == fold(needle, case_sensitive)
}

///| Prefix match under the requested case mode.
pub fn text_starts_with(
  haystack : String,
  needle : String,
  case_sensitive : Bool,
) -> Bool {
  fold(haystack, case_sensitive).has_prefix(fold(needle, case_sensitive))
}

///| Substring match under the requested case mode.
pub fn text_contains(
  haystack : String,
  needle : String,
  case_sensitive : Bool,
) -> Bool {
  fold(haystack, case_sensitive).contains(fold(needle, case_sensitive))
}

///| Finds the non-overlapping matches of `query` as character ranges.
pub fn find_matches(
  text : String,
  query : String,
  case_sensitive : Bool,
) -> Array[(Int, Int)] {
  let haystack = text.iter().to_array()
  let needle = query.iter().to_array()
  let matches : Array[(Int, Int)] = []
  if needle.is_empty() || needle.length() > haystack.length() {
    return matches
  }
  let mut index = 0
  while index + needle.length() <= haystack.length() {
    let mut all_match = true
    for offset, needle_char in needle {
      if !chars_match(needle_char, haystack[index + offset], case_sensitive) {
        all_match = false
        break
      }
    }
    if all_match {
      matches.push((index, index + needle.length()))
      index += needle.length()
    } else {
      index += 1
    }
  }
  matches
}

///| Validates a query pattern before the providers run
///| (GITILANTE_SEARCH_SPEC.md section 38).
pub fn validate(query : @query.SearchQuery) -> Result[Unit, String] {
  if query.regex {
    match build_regex(query.text, query.is_case_sensitive()) {
      Ok(_) => Ok(())
      Err(detail) => Err(detail)
    }
  } else {
    Ok(())
  }
}

///| Finds matches of the query, fixed-string or regular expression
///| (GITILANTE_SEARCH_SPEC.md section 49).
pub fn find_matches_auto(
  text : String,
  query : @query.SearchQuery,
) -> Result[Array[(Int, Int)], String] {
  if query.regex {
    find_matches_regex(text, query.text, query.is_case_sensitive())
  } else {
    Ok(find_matches(text, query.text, query.is_case_sensitive()))
  }
}

///| Regex matching with character offsets: the offsets are character counts,
///| never byte or UTF-16 code-unit positions
///| (GITILANTE_SEARCH_SPEC.md section 40).
pub fn find_matches_regex(
  text : String,
  pattern : String,
  case_sensitive : Bool,
) -> Result[Array[(Int, Int)], String] {
  let regex = match build_regex(pattern, case_sensitive) {
    Ok(regex) => regex
    Err(detail) => return Err(detail)
  }
  let matches : Array[(Int, Int)] = []
  for found in regex.find(text) {
    let content_length = found.content().char_length()
    if content_length > 0 {
      let start = found.before().char_length()
      matches.push((start, start + content_length))
    }
  }
  Ok(matches)
}

///| Compiles a pattern for the core regex engine.
///
/// The core engine uses lexmatch syntax (`(?i:...)` groups, POSIX classes,
/// no `\d`/`\s`/`\w`), so the common Rust-style escapes are translated and
/// case-insensitive matching wraps the whole pattern in a case-folding group.
fn build_regex(pattern : String, case_sensitive : Bool) -> Result[@string.Regex, String] {
  let translated = translate_pattern(pattern)
  let full = if case_sensitive {
    translated
  } else {
    "(?i:\{translated})"
  }
  try {
    Ok(@string.Regex::Regex(full))
  } catch {
    error => Err(error.to_string())
  }
}

///| Translates Rust-style character class shorthands into POSIX classes
///| understood by the core regex engine, leaving escaped literals alone.
fn translate_pattern(pattern : String) -> String {
  let out = @buffer.Buffer()
  let chars = pattern.iter().to_array()
  let mut index = 0
  while index < chars.length() {
    let char = chars[index]
    if char == '\\' && index + 1 < chars.length() {
      let next = chars[index + 1]
      let replacement = match next {
        'd' => Some("[0-9]")
        'D' => Some("[^0-9]")
        's' => Some("[[:space:]]")
        'S' => Some("[^[:space:]]")
        'w' => Some("[[:word:]]")
        'W' => Some("[^[:word:]]")
        _ => None
      }
      match replacement {
        Some(text) => {
          for c in text.iter() {
            out.write_char_utf16le(c)
          }
        }
        None => {
          out.write_char_utf16le(char)
          out.write_char_utf16le(next)
        }
      }
      index += 2
    } else {
      out.write_char_utf16le(char)
      index += 1
    }
  }
  @utf16.decode_lossy(out.to_bytes().exact_view())
}