// Repository-wide search dispatch
// (GITILANTE_SEARCH_SPEC.md sections 6-7 and 52-53).
//
// Every scope is served by an independent provider. `All` runs the normal
// providers (Changes, Files, Contents, History) but never History Changes
// (section 28, 31). A failing provider never hides the others (sections 37-38).

///| Maximum results kept per provider (GITILANTE_SEARCH_SPEC.md section 32).
pub let search_results_per_provider : Int = 100

///| Outcome of one dispatched search: the collected results and the error
///| message of a failing provider, if any.
pub struct SearchOutcome {
  results : Array[@result.SearchResult]
  error : String?
}

///| Runs the query against the selected providers.
///
/// An invalid pattern reports before any provider runs (section 38).
pub async fn run(
  query : @query.SearchQuery,
  worktree : @mdiff.Diff,
  staged : @mdiff.Diff,
  repo : @grepo.Repository,
) -> SearchOutcome {
  let results : Array[@result.SearchResult] = []
  match @matcher.validate(query) {
    Err(message) => return { results, error: Some(message) }
    Ok(_) => ()
  }
  let mut error : String? = None
  if query.scope is All || query.scope is Changes {
    for result in @changes.search(query, worktree, staged) {
      results.push(result)
    }
  }
  if query.scope is All || query.scope is Files {
    let files = try {
      repo.files()
    } catch {
      _ => []
    }
    for result in @files.search(query, files) {
      results.push(result)
    }
  }
  if query.scope is All || query.scope is Contents {
    let untracked = try {
      repo.untracked_files()
    } catch {
      _ => []
    }
    let found = try {
      @contents.search(query, repo, untracked)
    } catch {
      _ => []
    }
    for result in found {
      results.push(result)
    }
  }
  if query.scope is All || query.scope is History {
    let refs = try {
      repo.commit_refs()
    } catch {
      _ => @hashmap.HashMap([])
    }
    let found = try {
      @history.search(query, repo, refs)
    } catch {
      _ => []
    }
    for result in found {
      results.push(result)
    }
  }
  // History Changes never runs in All (section 28).
  if query.scope is HistoryChanges {
    match @history_changes.search(query, repo) {
      Ok(found) => {
        for result in found {
          results.push(result)
        }
      }
      Err(message) => error = Some(message)
    }
  }
  { results, error }
}