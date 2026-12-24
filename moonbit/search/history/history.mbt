// History provider: commit metadata search
// (GITILANTE_SEARCH_SPEC.md sections 23-26).
//
// One query runs four facets (section 24): object name prefixes and ref names
// resolve through Git and the ref map, commit messages through
// `git log --grep`, authors through `git log --author`. Results are ranked by
// facet (section 25) and deduplicated keeping the best rank.

///| Ranking tiers (GITILANTE_SEARCH_SPEC.md section 25).
let tier_revision : Int = 0
let tier_ref : Int = 1
let tier_subject : Int = 2
let tier_author : Int = 3

///| Searches commit metadata and ref names.
pub async fn search(
  query : @query.SearchQuery,
  repo : @grepo.Repository,
  refs : @hashmap.HashMap[String, Array[@mrefs.CommitRef]],
) -> Array[@result.SearchResult] raise {
  let root = repo.root
  let results : Array[@result.SearchResult] = []
  if query.text.is_empty() {
    return results
  }
  let case_sensitive = query.is_case_sensitive()
  let hits : @hashmap.HashMap[String, (Int, @mcommit.Commit?)] = @hashmap.HashMap([])
  let resolved : Array[String] = []
  // An object name prefix or an exact ref name resolves through Git.
  let resolved_oid = @githistory.resolve_commit(root, query.text)
  match resolved_oid {
    Some(oid) => {
      let tier = if is_object_name(query.text) {
        tier_revision
      } else {
        tier_ref
      }
      insert(hits, oid, tier, None)
      resolved.push(oid)
    }
    None => ()
  }
  // Ref names: exact, prefix and substring matches (section 23).
  for oid in refs.keys() {
    let names = refs.get(oid).unwrap()
    for commit_ref in names {
      let matches = @matcher.text_equals(commit_ref.name, query.text, case_sensitive) ||
        @matcher.text_starts_with(commit_ref.name, query.text, case_sensitive) ||
        @matcher.text_contains(commit_ref.name, query.text, case_sensitive)
      if matches {
        insert(hits, oid, tier_ref, None)
        resolved.push(oid)
      }
    }
  }
  // Commit messages through Git (sections 23-24).
  let filters = ["--fixed-strings", "--grep=\{query.text}"]
  if !case_sensitive {
    filters.push("--regexp-ignore-case")
  }
  let commits = try {
    @githistory.log_filtered(root, filters, @result.search_results_per_provider)
  } catch {
    _ => []
  }
  for commit in commits {
    insert(hits, commit.oid, tier_subject, Some(commit))
  }
  // Authors through Git (section 23).
  let author_filters = ["--author=\{regex_escape(query.text)}"]
  if !case_sensitive {
    author_filters.push("--regexp-ignore-case")
  }
  let commits = try {
    @githistory.log_filtered(root, author_filters, @result.search_results_per_provider)
  } catch {
    _ => []
  }
  for commit in commits {
    insert(hits, commit.oid, tier_author, Some(commit))
  }
  // Fill in the metadata of the resolved revisions (section 26).
  let missing : Array[String] = []
  for oid in resolved {
    match hits.get(oid) {
      Some((_, None)) => missing.push(oid)
      _ => ()
    }
  }
  if !missing.is_empty() {
    let commits = try {
      @githistory.commits_by_oid(root, missing)
    } catch {
      _ => []
    }
    for commit in commits {
      match hits.get(commit.oid) {
        Some((tier, _)) => hits.set(commit.oid, (tier, Some(commit)))
        None => ()
      }
    }
  }
  // Rank by facet, then keep the normal History order (section 25).
  let ranked : Array[(Int, Int64, String, @mcommit.Commit)] = []
  for oid in hits.keys() {
    match hits.get(oid) {
      Some((tier, Some(commit))) => ranked.push((tier, -commit.author_time, oid, commit))
      _ => ()
    }
  }
  ranked.sort_by((a, b) => {
    if a.0 != b.0 {
      a.0 - b.0
    } else if a.1 != b.1 {
      if a.1 < b.1 {
        -1
      } else {
        1
      }
    } else {
      a.2.lexical_compare(b.2)
    }
  })
  for index in 0..<ranked.length() {
    if index >= @result.search_results_per_provider {
      break
    }
    let (_, _, oid, commit) = ranked[index]
    let names : Array[String] = []
    match refs.get(oid) {
      Some(list) =>
        for commit_ref in list {
          names.push(commit_ref.name)
        }
      None => ()
    }
    results.push(
      @result.Commit(
        {
          oid: commit.oid,
          subject: commit.subject,
          author: "\{commit.author_name} \u{b7} \{@mcommit.relative_time(commit.author_time)}",
          refs: names,
        },
      ),
    )
  }
  results
}

///| Keeps the best rank for a commit.
fn insert(
  hits : @hashmap.HashMap[String, (Int, @mcommit.Commit?)],
  oid : String,
  tier : Int,
  commit : @mcommit.Commit?,
) -> Unit {
  match hits.get(oid) {
    Some((old_tier, old_commit)) => {
      let best_tier = if tier < old_tier { tier } else { old_tier }
      let best_commit = match old_commit {
        Some(_) => old_commit
        None => commit
      }
      hits.set(oid, (best_tier, best_commit))
    }
    None => hits.set(oid, (tier, commit))
  }
}

///| True for hexadecimal queries: abbreviated or full object names.
fn is_object_name(text : String) -> Bool {
  let length = text.iter().count()
  if length < 4 || length > 40 {
    return false
  }
  text.iter().all(char => char.is_ascii_hexdigit())
}

///| Escapes a literal for the regex-based `--author` filter (section 49: the
///| query is a fixed string unless asked otherwise).
fn regex_escape(text : String) -> String {
  let escaped = StringBuilder()
  for char in text.iter() {
    let special = char == '\\' ||
      char == '^' ||
      char == '$' ||
      char == '.' ||
      char == '|' ||
      char == '?' ||
      char == '*' ||
      char == '+' ||
      char == '(' ||
      char == ')' ||
      char == '[' ||
      char == ']' ||
      char == '{' ||
      char == '}'
    if special {
      escaped.write_char('\\')
    }
    escaped.write_char(char)
  }
  escaped.to_string()
}