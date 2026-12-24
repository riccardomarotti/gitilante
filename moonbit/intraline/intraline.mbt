// Intraline (inline) diff analysis.
//
// Finds which parts of a pair of corresponding lines actually changed, so
// the renderer can highlight them more intensely inside the normal
// removed/added line colors.
//
// This analysis is purely visual (DIFF.md sections 2 and 13): Git remains the
// source of truth for line-level diffs, and nothing here may influence patch
// reconstruction, hunk boundaries or Git operations. The original line always
// stays available as-is.
//
// The algorithm is deliberately language agnostic (DIFF.md section 45):
//
// 1. each line is split into tokens: runs of alphanumeric characters, with
//    every other character (whitespace, punctuation, operators, `_`, `.`, ...)
//    as a token of its own (DIFF.md section 18);
// 2. the two token sequences are aligned with a longest-common-subsequence
//    pass, which keeps the line order stable (DIFF.md section 7);
// 3. deleted and inserted tokens that meet form a change block, and are
//    paired positionally inside it;
// 4. a pair is refined to character level only when the two tokens are mostly
//    the same (a common affix of at least three quarters); otherwise the
//    whole tokens are highlighted, which is less noisy and more honest
//    (DIFF.md sections 17 and 38);
// 5. unpaired tokens are highlighted entirely.
//
// When a line or a block is too large (DIFF.md section 34) the analysis gives
// up and returns no spans: the plain line diff remains correct.
//
// Segmentation works on Unicode scalar values: combining marks that extend a
// grapheme cluster are treated as separator tokens of their own instead of
// being merged into the cluster (a purely visual difference in exotic text).

///| Maximum line length (in characters) analyzed for intraline changes.
pub let max_intraline_line_length : Int = 4000

///| Maximum number of tokens aligned in one line.
pub let max_tokens : Int = 512

///| Maximum number of characters refined inside a changed token pair.
pub let max_refine_units : Int = 256

///| Numerator of the minimum common affix fraction of a refined token pair.
let refine_common_numerator : Int = 3

///| Denominator of the minimum common affix fraction.
let refine_common_denominator : Int = 4

///| Minimum similarity for two change block lines to be paired (DIFF.md
///| sections 6 and 39): better no pairing than a wrong one.
pub let min_pair_similarity : Double = 0.5

///| Maximum number of lines of a change block analyzed for pairing
///| (DIFF.md sections 33 and 34): bigger blocks fall back to no pairing.
pub let max_change_block_lines : Int = 64

///| A pairing between a removed line and an added line of one change block.
#derive(@debug.Debug, Eq)
pub(all) struct LinePair {
  /// Index of the removed line in its change block.
  removed : Int
  /// Index of the added line in its change block.
  added : Int
}

///| Pairs the removed and added lines of one change block (DIFF.md sections 4
///| and 5).
///
/// The result is order preserving (DIFF.md section 7): pairs never cross, like
/// a sequence alignment. Lines with no convincing counterpart are simply left
/// unpaired (DIFF.md section 6), and blocks over `max_change_block_lines`
/// lines get no pairing at all.
pub fn pair_lines(removed : Array[String], added : Array[String]) -> Array[LinePair] {
  let n = removed.length()
  let m = added.length()
  if n == 0 || m == 0 || n > max_change_block_lines || m > max_change_block_lines {
    return []
  }
  // Similarity of every possibly pairable line pair; 0.0 marks pairs that
  // must not be matched (below the threshold).
  let similarity : Array[Double] = Array::make(n * m, 0.0)
  for i in 0..<n {
    for j in 0..<m {
      match pairable_similarity(removed[i], added[j]) {
        Some(value) => similarity[i * m + j] = value
        None => ()
      }
    }
  }
  // Best total similarity of an order preserving matching of the suffixes.
  let best : Array[Double] = Array::make((n + 1) * (m + 1), 0.0)
  let mut i = n - 1
  while i >= 0 {
    let mut j = m - 1
    while j >= 0 {
      let take = if similarity[i * m + j] > 0.0 {
        similarity[i * m + j] + best[(i + 1) * (m + 1) + j + 1]
      } else {
        0.0
      }
      let skip_i = best[(i + 1) * (m + 1) + j]
      let skip_j = best[i * (m + 1) + j + 1]
      best[i * (m + 1) + j] = if take > skip_i && take > skip_j {
        take
      } else if skip_i > skip_j {
        skip_i
      } else {
        skip_j
      }
      j -= 1
    }
    i -= 1
  }
  // Walk back, preferring a pairing on ties.
  let pairs = []
  let mut i = 0
  let mut j = 0
  while i < n && j < m {
    let take = if similarity[i * m + j] > 0.0 {
      similarity[i * m + j] + best[(i + 1) * (m + 1) + j + 1]
    } else {
      -1.0
    }
    if take > 0.0 && take >= best[i * (m + 1) + j] {
      let pair : LinePair = { removed: i, added: j }
      pairs.push(pair)
      i += 1
      j += 1
    } else if best[(i + 1) * (m + 1) + j] >= best[i * (m + 1) + j + 1] {
      i += 1
    } else {
      j += 1
    }
  }
  pairs
}

///| Similarity of two pairable lines, or `None` when they must not be paired.
fn pairable_similarity(old : String, new : String) -> Double? {
  // Cheap length bound: very different lengths can never reach the
  // threshold, so the full comparison is skipped (DIFF.md section 33).
  let old_length = old.iter().count()
  let new_length = new.iter().count()
  let short = if old_length <= new_length { old_length } else { new_length }
  let long = if old_length <= new_length { new_length } else { old_length }
  if short * 3 < long {
    return None
  }
  let similarity = line_similarity(old, new)
  if similarity >= min_pair_similarity {
    Some(similarity)
  } else {
    None
  }
}

///| Changed parts of a pair of corresponding lines.
pub(all) struct IntralineSpans {
  /// Changed parts on the old (removed) side.
  old : Array[@mdiff.IntralineSpan]
  /// Changed parts on the new (added) side.
  new : Array[@mdiff.IntralineSpan]
}

pub fn IntralineSpans::IntralineSpans() -> IntralineSpans {
  { old: [], new: [] }
}

///| Finds the parts of `old` and `new` that actually changed.
///
/// Returns no spans when the lines are too different to pair meaningfully is
/// not decided here (the caller pairs lines and applies similarity thresholds,
/// see DIFF.md sections 5 and 6): this function only reports what changed
/// inside two lines already considered counterparts. Very large input falls
/// back to no spans (DIFF.md section 34).
pub fn string_intraline(old : String, new : String) -> IntralineSpans {
  let spans = IntralineSpans::IntralineSpans()
  if old == new ||
    old.iter().count() > max_intraline_line_length ||
    new.iter().count() > max_intraline_line_length {
    return spans
  }
  let old_tokens = tokenize(old)
  let new_tokens = tokenize(new)
  if old_tokens.is_empty() ||
    new_tokens.is_empty() ||
    old_tokens.length() > max_tokens ||
    new_tokens.length() > max_tokens {
    // Pure insertion or deletion is handled by the caller at line level;
    // oversized input falls back to the plain line diff.
    return spans
  }
  for block in change_blocks_tokens(old_tokens, new_tokens) {
    let pairs = if block.old.length() < block.new.length() {
      block.old.length()
    } else {
      block.new.length()
    }
    for index in 0..<pairs {
      let old_token = old_tokens[block.old[index]]
      let new_token = new_tokens[block.new[index]]
      match refine_token_pair(old_token.text, new_token.text) {
        Ok((old_inner, new_inner)) => {
          for span in old_inner {
            spans.old.push(shift(span, old_token.start))
          }
          for span in new_inner {
            spans.new.push(shift(span, new_token.start))
          }
        }
        Err(_) => {
          spans.old.push({ start: old_token.start, end: old_token.end })
          spans.new.push({ start: new_token.start, end: new_token.end })
        }
      }
    }
    // Tokens with no counterpart are new or removed entirely.
    for index in block.old[pairs:] {
      let token = old_tokens[index]
      spans.old.push({ start: token.start, end: token.end })
    }
    for index in block.new[pairs:] {
      let token = new_tokens[index]
      spans.new.push({ start: token.start, end: token.end })
    }
  }
  merge(spans.old)
  merge(spans.new)
  spans
}

///| A run of changed units (tokens or characters) between two equal ones.
priv struct ChangeBlock {
  old : Array[Int]
  new : Array[Int]
}

///| How similar two lines are, from `0.0` (unrelated) to `1.0` (identical).
///
/// Used to decide which removed line pairs with which added line (DIFF.md
/// sections 4 and 5): a Sørensen-Dice similarity over the common tokens found
/// by the same alignment used for the intraline analysis. Lines that only
/// differ in one word score high, unrelated code lines score low.
pub fn line_similarity(old : String, new : String) -> Double {
  if old == new {
    return 1.0
  }
  let old_tokens = tokenize(old)
  let new_tokens = tokenize(new)
  if old_tokens.is_empty() && new_tokens.is_empty() {
    return 1.0
  }
  if old_tokens.is_empty() || new_tokens.is_empty() {
    return 0.0
  }
  let blocks = change_blocks_tokens(old_tokens, new_tokens)
  let mut changed_old = 0
  let mut changed_new = 0
  for block in blocks {
    changed_old += block.old.length()
    changed_new += block.new.length()
  }
  let common = (old_tokens.length() + new_tokens.length() - changed_old - changed_new) / 2
  2.0 * common.to_double() / (old_tokens.length() + new_tokens.length()).to_double()
}

///| Aligns two token sequences and returns the changed blocks in order.
///
/// The alignment is a longest common subsequence, so the order of the lines
/// is preserved (DIFF.md section 7).
fn change_blocks_tokens(
  old : Array[Token],
  new : Array[Token],
) -> Array[ChangeBlock] {
  let n = old.length()
  let m = new.length()
  if n == 0 && m == 0 {
    return []
  }
  // Longest common subsequence lengths, computed from the end.
  let lcs : Array[Int] = Array::make((n + 1) * (m + 1), 0)
  let mut i = n - 1
  while i >= 0 {
    let mut j = m - 1
    while j >= 0 {
      lcs[i * (m + 1) + j] = if old[i].text == new[j].text {
        lcs[(i + 1) * (m + 1) + j + 1] + 1
      } else if lcs[(i + 1) * (m + 1) + j] >= lcs[i * (m + 1) + j + 1] {
        lcs[(i + 1) * (m + 1) + j]
      } else {
        lcs[i * (m + 1) + j + 1]
      }
      j -= 1
    }
    i -= 1
  }
  let blocks = []
  let block : ChangeBlock = { old: [], new: [] }
  let mut i = 0
  let mut j = 0
  while i < n || j < m {
    if i < n && j < m && old[i].text == new[j].text {
      if !block.old.is_empty() || !block.new.is_empty() {
        let flushed : ChangeBlock = { old: block.old.copy(), new: block.new.copy() }
        blocks.push(flushed)
        block.old.clear()
        block.new.clear()
      }
      i += 1
      j += 1
    } else if j == m || (i < n && lcs[(i + 1) * (m + 1) + j] >= lcs[i * (m + 1) + j + 1]) {
      block.old.push(i)
      i += 1
    } else {
      block.new.push(j)
      j += 1
    }
  }
  if !block.old.is_empty() || !block.new.is_empty() {
    blocks.push(block)
  }
  blocks
}

///| A token: a word, or a single separator character.
priv struct Token {
  text : String
  /// Character offset of the token in its line.
  start : Int
  /// Character offset just past the token.
  end : Int
}

///| Splits a line into tokens with their character offsets.
///
/// Tokens are runs of alphanumeric characters, with every other character as
/// a token of its own (DIFF.md section 18).
fn tokenize(text : String) -> Array[Token] {
  let tokens = []
  let chars = text.iter().to_array()
  let mut chars_index = 0
  // Start of the word run being collected, if any.
  let mut word_start : Int? = None
  while chars_index < chars.length() {
    let char = chars[chars_index]
    if is_alphanumeric(char) {
      if word_start is None {
        word_start = Some(chars_index)
      }
    } else {
      match word_start {
        Some(start) => {
          tokens.push(
            {
              text: chars_to_string(chars, start, chars_index),
              start,
              end: chars_index,
            },
          )
          word_start = None
        }
        None => ()
      }
      tokens.push({ text: char.to_string(), start: chars_index, end: chars_index + 1 })
    }
    chars_index += 1
  }
  match word_start {
    Some(start) =>
      tokens.push(
        {
          text: chars_to_string(chars, start, chars.length()),
          start,
          end: chars_index,
        },
      )
    None => ()
  }
  tokens
}

///| Builds a string from a char range (Unicode scalar offsets, not UTF-16
///| code units, so astral characters count as one).
fn chars_to_string(chars : Array[Char], start : Int, end : Int) -> String {
  let buffer = @buffer.Buffer()
  for index in start..<end {
    buffer.write_char_utf16le(chars[index])
  }
  @utf16.decode_lossy(buffer.to_bytes().exact_view())
}

///| True for alphanumeric characters.
///
/// ASCII letters and digits use their exact classification; non-ASCII
/// characters count as letters except the common punctuation and symbol
/// blocks (a pragmatic approximation of Unicode properties without tables).
fn is_alphanumeric(char : Char) -> Bool {
  let code = char.to_int()
  if code < 128 {
    return char.is_ascii_digit() || char.is_ascii_lowercase() || char.is_ascii_uppercase()
  }
  // Punctuation and symbol ranges that are not word characters: mirrors the
  // common Unicode categories P* (punctuation) and S* (symbols) for the
  // blocks that appear in source code and prose.
  let non_word = (code >= 0x2000 && code <= 0x206F) || // general punctuation
    (code >= 0x2190 && code <= 0x21FF) || // arrows
    (code >= 0x2300 && code <= 0x23FF) || // misc technical
    (code >= 0x2500 && code <= 0x27BF) || // box drawing, symbols, dingbats
    (code >= 0x2900 && code <= 0x297F) || // supplemental arrows
    (code >= 0x2B00 && code <= 0x2BFF) || // misc symbols and arrows
    (code >= 0x2E00 && code <= 0x2E7F) || // supplemental punctuation
    (code >= 0x3000 && code <= 0x303F) || // CJK punctuation
    (code >= 0xFE00 && code <= 0xFE0F) || // variation selectors
    (code >= 0x1F000 && code <= 0x1FBFF) || // emoji and pictographs
    (code >= 0xFF01 && code <= 0xFF20) ||
    (code >= 0xFF3B && code <= 0xFF40) ||
    (code >= 0xFF5B && code <= 0xFF65)
  !non_word
}

///| Refines a changed token pair to character level, or `Err(())` when the two
///| tokens are too different to refine meaningfully (DIFF.md sections 17 and 21).
fn refine_token_pair(
  old : String,
  new : String,
) -> Result[(Array[@mdiff.IntralineSpan], Array[@mdiff.IntralineSpan]), Unit] {
  let old_units = old.iter().to_array()
  let new_units = new.iter().to_array()
  if old_units.is_empty() ||
    new_units.is_empty() ||
    old_units.length() > max_refine_units ||
    new_units.length() > max_refine_units {
    return Err(())
  }
  // Mostly-common tokens are refined; mostly-different ones are kept whole.
  let mut prefix = 0
  while prefix < old_units.length() &&
    prefix < new_units.length() &&
    old_units[prefix] == new_units[prefix] {
    prefix += 1
  }
  let mut suffix = 0
  while suffix < old_units.length() - prefix &&
    suffix < new_units.length() - prefix &&
    old_units[old_units.length() - 1 - suffix] == new_units[new_units.length() - 1 - suffix] {
    suffix += 1
  }
  let common = prefix + suffix
  let total = if old_units.length() > new_units.length() {
    old_units.length()
  } else {
    new_units.length()
  }
  if common * refine_common_denominator < total * refine_common_numerator {
    return Err(())
  }
  let old_spans = changed_unit_spans(old_units, new_units)
  let new_spans = changed_unit_spans(new_units, old_units)
  Ok((old_spans, new_spans))
}

///| Spans of the units of one side that changed, as character offsets inside
///| the token.
fn changed_unit_spans(units : Array[Char], other : Array[Char]) -> Array[@mdiff.IntralineSpan] {
  let spans = []
  let blocks = change_blocks_chars(units, other)
  for block in blocks {
    // On the old side blocks list removed units first; the indexes are the
    // same kind of unit for both calls (see callers).
    let indices = block.old
    if indices.is_empty() {
      continue
    }
    let start = indices[0]
    let last = indices[indices.length() - 1]
    let span : @mdiff.IntralineSpan = { start, end: last + 1 }
    spans.push(span)
  }
  merge(spans)
  spans
}

///| Aligns two character sequences and returns the changed blocks in order.
fn change_blocks_chars(old : Array[Char], new : Array[Char]) -> Array[ChangeBlock] {
  let n = old.length()
  let m = new.length()
  if n == 0 && m == 0 {
    return []
  }
  let lcs : Array[Int] = Array::make((n + 1) * (m + 1), 0)
  let mut i = n - 1
  while i >= 0 {
    let mut j = m - 1
    while j >= 0 {
      lcs[i * (m + 1) + j] = if old[i] == new[j] {
        lcs[(i + 1) * (m + 1) + j + 1] + 1
      } else if lcs[(i + 1) * (m + 1) + j] >= lcs[i * (m + 1) + j + 1] {
        lcs[(i + 1) * (m + 1) + j]
      } else {
        lcs[i * (m + 1) + j + 1]
      }
      j -= 1
    }
    i -= 1
  }
  let blocks = []
  let block : ChangeBlock = { old: [], new: [] }
  let mut i = 0
  let mut j = 0
  while i < n || j < m {
    if i < n && j < m && old[i] == new[j] {
      if !block.old.is_empty() || !block.new.is_empty() {
        let flushed : ChangeBlock = { old: block.old.copy(), new: block.new.copy() }
        blocks.push(flushed)
        block.old.clear()
        block.new.clear()
      }
      i += 1
      j += 1
    } else if j == m || (i < n && lcs[(i + 1) * (m + 1) + j] >= lcs[i * (m + 1) + j + 1]) {
      block.old.push(i)
      i += 1
    } else {
      block.new.push(j)
      j += 1
    }
  }
  if !block.old.is_empty() || !block.new.is_empty() {
    blocks.push(block)
  }
  blocks
}

///| Sorts spans and merges the ones that touch or overlap.
fn merge(spans : Array[@mdiff.IntralineSpan]) -> Unit {
  spans.sort_by((a, b) => {
    if a.start != b.start {
      a.start - b.start
    } else {
      a.end - b.end
    }
  })
  let merged : Array[@mdiff.IntralineSpan] = []
  for span in spans {
    if !merged.is_empty() && span.start <= merged[merged.length() - 1].end {
      let last = merged[merged.length() - 1]
      if span.end > last.end {
        last.end = span.end
      }
    } else {
      merged.push({ start: span.start, end: span.end })
    }
  }
  spans.clear()
  for span in merged {
    spans.push(span)
  }
}

///| Moves a token-relative span by the token start.
fn shift(span : @mdiff.IntralineSpan, offset : Int) -> @mdiff.IntralineSpan {
  { start: span.start + offset, end: span.end + offset }
}

// --- diff model integration (DIFF.md sections 30, 31 and 32) ------------

///| Intraline spans of every line of one change block.
pub(all) struct ChangeBlockIntraline {
  /// Spans of each removed line, in line order (empty when unpaired).
  removed : Array[Array[@mdiff.IntralineSpan]]
  /// Spans of each added line, in line order (empty when unpaired).
  added : Array[Array[@mdiff.IntralineSpan]]
}

///| Analyzes one change block: pairs the removed and added lines and finds
///| what changed inside each pair (DIFF.md sections 3, 4 and 31).
///
/// Unpaired lines get no spans: a wholly new line is simply an added line and
/// the line diff already covers it (DIFF.md section 4).
pub fn analyze_change_block(
  removed : Array[String],
  added : Array[String],
) -> ChangeBlockIntraline {
  let analysis : ChangeBlockIntraline = { removed: [], added: [] }
  for _ in removed {
    analysis.removed.push([])
  }
  for _ in added {
    analysis.added.push([])
  }
  for pair in pair_lines(removed, added) {
    let spans = string_intraline(removed[pair.removed], added[pair.added])
    analysis.removed[pair.removed] = spans.old
    analysis.added[pair.added] = spans.new
  }
  analysis
}

///| Fills in the intraline spans of every line of `diff`.
///
/// The spans are purely derived visual metadata, computed once when the diff
/// is loaded: patch reconstruction keeps using only line kinds and contents
/// (DIFF.md sections 2, 13 and 29). The same analysis covers working tree,
/// staged and commit diffs (DIFF.md section 30).
pub fn analyze_diff(diff : @mdiff.Diff) -> @mdiff.Diff {
  for file in diff.files {
    for hunk in file.hunks {
      analyze_hunk(hunk)
    }
  }
  diff
}

///| Fills in the intraline spans of one hunk, analyzing only the contiguous
///| blocks of removed and added lines (DIFF.md section 3).
pub fn analyze_hunk(hunk : @mdiff.Hunk) -> Unit {
  let mut index = 0
  while index < hunk.lines.length() {
    if hunk.lines[index].kind == @mdiff.Context {
      index += 1
      continue
    }
    // One change block: a run of removed/added lines. No-newline markers
    // belong to the line above and do not break the run.
    let removed = []
    let added = []
    while index < hunk.lines.length() {
      match hunk.lines[index].kind {
        Deletion => removed.push(index)
        Addition => added.push(index)
        Context => break
        NoNewlineMarker => ()
      }
      index += 1
    }
    if removed.is_empty() || added.is_empty() {
      continue
    }
    let old_texts = removed.map(i => hunk.lines[i].text())
    let new_texts = added.map(i => hunk.lines[i].text())
    let analysis = analyze_change_block(old_texts, new_texts)
    for position, line in removed {
      hunk.lines[line].intraline = analysis.removed[position]
    }
    for position, line in added {
      hunk.lines[line].intraline = analysis.added[position]
    }
  }
}