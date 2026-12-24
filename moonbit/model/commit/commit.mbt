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
///| Formats a Unix timestamp as a relative date ("3 days ago").
pub fn relative_time(timestamp : Int64) -> String {
  let now = (@env.now().reinterpret_as_int64()) / 1000L
  let mut seconds = now - timestamp
  if seconds < 0L {
    seconds = 0L
  }
  if seconds <= 59L {
    return "just now"
  }
  let value : Int64 = if seconds <= 3599L {
    seconds / 60L
  } else if seconds <= 86399L {
    seconds / 3600L
  } else if seconds <= 2591999L {
    seconds / 86400L
  } else if seconds <= 31557599L {
    seconds / 2592000L
  } else {
    seconds / 31557600L
  }
  let unit : String = if seconds <= 3599L {
    "minute"
  } else if seconds <= 86399L {
    "hour"
  } else if seconds <= 2591999L {
    "day"
  } else if seconds <= 31557599L {
    "month"
  } else {
    "year"
  }
  if value == 1L {
    "1 \{unit} ago"
  } else {
    "\{value} \{unit}s ago"
  }
}
