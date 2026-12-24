// Search query model (GITILANTE_SEARCH_SPEC.md sections 7-10).

///| The scope of a search: one provider each, `All` grouping the normal ones.
#derive(Eq, @debug.Debug)
pub(all) enum SearchScope {
  /// Every normal provider except History Changes (section 31).
  All
  /// The added/removed lines of the diffs currently loaded (section 9).
  Changes
  /// File paths of the working tree (section 13).
  Files
  /// Working tree file contents (section 17).
  Contents
  /// Commit metadata (section 23).
  History
  /// Commits that added or removed the query (section 27).
  HistoryChanges
}

///| How the query case is handled (GITILANTE_SEARCH_SPEC.md section 8).
#derive(Eq, @debug.Debug)
pub(all) enum CaseMode {
  /// Sensitive only when the query contains an uppercase character.
  Smart
  /// Always sensitive.
  Sensitive
  /// Never sensitive.
  Insensitive
}

///| What changed lines the Changes scope looks at
///| (GITILANTE_SEARCH_SPEC.md section 10).
#derive(Eq, @debug.Debug)
pub(all) enum ChangeFilter {
  AddedAndRemoved
  AddedOnly
  RemovedOnly
}

///| One search request (GITILANTE_SEARCH_SPEC.md section 7).
#derive(Eq, @debug.Debug)
pub(all) struct SearchQuery {
  /// The text to find. Empty runs no expensive provider (section 34).
  mut text : String
  /// What to search.
  mut scope : SearchScope
  /// How to treat the query case.
  mut case_mode : CaseMode
  /// True when `text` is a regular expression (section 49).
  mut regex : Bool
  /// Added/removed filter of the Changes scope.
  mut change_filter : ChangeFilter
}

///| A default query.
pub fn SearchQuery::SearchQuery() -> SearchQuery {
  {
    text: "",
    scope: All,
    case_mode: Smart,
    regex: false,
    change_filter: AddedAndRemoved,
  }
}

///| A text-only query with default scope and case mode.
pub fn query_with_text(text : String) -> SearchQuery {
  let q = SearchQuery::SearchQuery()
  q.text = text
  q
}

///| True when the query carries no text.
pub fn SearchQuery::is_empty(self : SearchQuery) -> Bool {
  self.text.is_empty()
}

///| True when matching must respect the case (section 8).
pub fn SearchQuery::is_case_sensitive(self : SearchQuery) -> Bool {
  match self.case_mode {
    Smart => is_case_sensitive_text(self.text)
    Sensitive => true
    Insensitive => false
  }
}

///| Smart case: sensitive only when the query contains an uppercase
///| character (GITILANTE_SEARCH_SPEC.md section 8).
///
/// Detected by comparing with the lowercased text (the core library exposes
/// case mapping at string level, not per character).
pub fn is_case_sensitive_text(query : String) -> Bool {
  query != query.to_lower()
}