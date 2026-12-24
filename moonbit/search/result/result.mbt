// Search result model (GITILANTE_SEARCH_SPEC.md sections 11, 21, 25, 29
// and 39).
//
// Every variant carries everything needed to navigate to the result: the UI
// never re-runs a search to understand where to go (section 39).

///| A match range as character offsets into the snippet (section 40).
#derive(Eq, @debug.Debug)
pub(all) struct MatchRange {
  start : Int
  end : Int
}

///| A match on an added/removed line of the diffs currently loaded (section 11).
#derive(Eq, @debug.Debug)
pub(all) struct ChangeSearchResult {
  /// File path, relative to the repository root.
  path : String
  /// Staged or Unstaged source of the diff.
  side : @mdiff.DiffSide
  /// Index of the hunk inside its file diff.
  hunk_index : Int
  /// Index of the line inside the hunk.
  line_index : Int
  /// Addition or Deletion.
  kind : @mdiff.DiffLineKind
  /// The full text of the matched line.
  snippet : String
  /// Matches as character offsets into `snippet`.
  match_ranges : Array[MatchRange]
}

///| A file path match (section 15).
#derive(Eq, @debug.Debug)
pub(all) struct FileSearchResult {
  /// Path relative to the repository root.
  path : String
  /// File name, for the two-line result row.
  name : String
}

///| A match inside a working tree file (section 21).
#derive(Eq, @debug.Debug)
pub(all) struct ContentSearchResult {
  /// Path relative to the repository root.
  path : String
  /// 1-based line number.
  line_number : Int
  /// Character offset of the first match in the line, when known.
  column : Int?
  /// The full text of the matched line.
  snippet : String
  /// Matches as character offsets into `snippet`.
  match_ranges : Array[MatchRange]
}

///| A commit metadata match (section 25).
#derive(Eq, @debug.Debug)
pub(all) struct CommitSearchResult {
  /// Full object name.
  oid : String
  /// First line of the commit message.
  subject : String
  /// Author name and date, for the result row.
  author : String
  /// Refs pointing at the commit, for the badges (section 25).
  refs : Array[String]
}

///| A commit whose diff added or removed the query (section 29).
#derive(Eq, @debug.Debug)
pub(all) struct HistoryChangeSearchResult {
  /// Full object name.
  oid : String
  /// First line of the commit message.
  subject : String
  /// Author name and date, for the result row.
  author : String
  /// Paths involved, when cheap to know.
  paths : Array[String]
}

///| One search result (section 39).
#derive(Eq, @debug.Debug)
pub(all) enum SearchResult {
  Change(ChangeSearchResult)
  File(FileSearchResult)
  Content(ContentSearchResult)
  Commit(CommitSearchResult)
  HistoryChange(HistoryChangeSearchResult)
}
///| Maximum results kept per provider (GITILANTE_SEARCH_SPEC.md section 32).
pub let search_results_per_provider : Int = 100
