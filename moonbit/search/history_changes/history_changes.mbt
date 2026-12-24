// History Changes provider: commits that added or removed a string
// (GITILANTE_SEARCH_SPEC.md sections 27-30).
//
// The two semantics stay distinct (section 27): fixed-string queries use
// `git log -S` (the pickaxe: commits where the number of occurrences
// changes), regular expressions use `git log -G` (commits whose diffs match).
// This scope never runs as part of `All` (section 28).

///| Minimum query length for this expensive scope
/// (GITILANTE_SEARCH_SPEC.md section 34).
let min_query_chars : Int = 2

///| Searches the history for commits that added or removed the query.
///
/// Returns the provider error (an invalid regular expression, for example) as
/// a message for the search UI (GITILANTE_SEARCH_SPEC.md section 38).
pub async fn search(
  query : @query.SearchQuery,
  repo : @grepo.Repository,
) -> Result[Array[@result.SearchResult], String] {
  let root = repo.root
  let results : Array[@result.SearchResult] = []
  if query.text.iter().count() < min_query_chars {
    return Ok(results)
  }
  // Section 27: -S for the fixed string, -G for the regular expression.
  let pickaxe = if query.regex {
    "-G\{query.text}"
  } else {
    "-S\{query.text}"
  }
  let filters = [pickaxe]
  if !query.is_case_sensitive() {
    filters.push("--regexp-ignore-case")
  }
  let commits = try {
    @githistory.log_filtered(root, filters, @result.search_results_per_provider)
  } catch {
    err => return Err(err.to_string())
  }
  for commit in commits {
    results.push(
      @result.HistoryChange(
        {
          oid: commit.oid,
          subject: commit.subject,
          author: "\{commit.author_name} \u{b7} \{@mcommit.relative_time(commit.author_time)}",
          // Paths are optional in this scope (section 29).
          paths: [],
        },
      ),
    )
  }
  Ok(results)
}