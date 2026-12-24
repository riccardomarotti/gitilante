// Commit model.

///| A commit as reported by `git log` (SPEC section 16).
///
/// Text fields are display-oriented and decoded lossily, since commit metadata
/// is never fed back to Git.
pub(all) struct Commit {
  /// Full object name of the commit.
  oid : String
  /// Parent object names; empty for a root commit.
  parents : Array[String]
  /// Author name.
  author_name : String
  /// Author email.
  author_email : String
  /// Author time as a Unix timestamp in seconds.
  author_time : Int64
  /// First line of the commit message.
  subject : String
}

///| Short object name for lists: the first 7 characters.
pub fn Commit::short_oid(self : Commit) -> String {
  let len = if self.oid.length() < 7 { self.oid.length() } else { 7 }
  self.oid.substring(start=0, end=len)
}