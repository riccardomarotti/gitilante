// Changes provider: matches on the added/removed lines of the diffs already
// loaded (GITILANTE_SEARCH_SPEC.md sections 9-11 and 53).
//
// The provider is pure and works on the `Diff` values already in the UI state:
// it never re-runs `git diff` (section 53) and answers while the user types.

///| Searches the changed lines of `worktree` (Unstaged) and `staged` (Staged).
///
/// Only Addition/Deletion lines are searched, never context lines
/// (GITILANTE_SEARCH_SPEC.md section 9).
pub fn search(
  query : @query.SearchQuery,
  worktree : @mdiff.Diff,
  staged : @mdiff.Diff,
) -> Array[@result.SearchResult] {
  let results : Array[@result.SearchResult] = []
  collect(query, worktree, @mdiff.Unstaged, results)
  collect(query, staged, @mdiff.Staged, results)
  results
}

fn collect(
  query : @query.SearchQuery,
  diff : @mdiff.Diff,
  side : @mdiff.DiffSide,
  results : Array[@result.SearchResult],
) -> Unit {
  if results.length() >= @result.search_results_per_provider {
    return
  }
  for file in diff.files {
    for hunk_index, hunk in file.hunks {
      for line_index, line in hunk.lines {
        if results.length() >= @result.search_results_per_provider {
          return
        }
        if !wanted(line.kind, query.change_filter) {
          continue
        }
        let snippet = line.text()
        let ranges : Array[@result.MatchRange] = []
        for (start, end) in @matcher.find_matches_auto(snippet, query).unwrap_or([]) {
          ranges.push({ start, end })
        }
        if ranges.is_empty() {
          continue
        }
        results.push(
          @result.Change(
            {
              path: match file.path() {
                Some(path) => path
                None => ""
              },
              side,
              hunk_index,
              line_index,
              kind: line.kind,
              snippet,
              match_ranges: ranges,
            },
          ),
        )
      }
    }
  }
}

///| Applies the Added/Removed filter (GITILANTE_SEARCH_SPEC.md section 10).
fn wanted(kind : @mdiff.DiffLineKind, filter : @query.ChangeFilter) -> Bool {
  match (kind, filter) {
    (@mdiff.Addition, @query.AddedAndRemoved) => true
    (@mdiff.Addition, @query.AddedOnly) => true
    (@mdiff.Deletion, @query.AddedAndRemoved) => true
    (@mdiff.Deletion, @query.RemovedOnly) => true
    _ => false
  }
}
