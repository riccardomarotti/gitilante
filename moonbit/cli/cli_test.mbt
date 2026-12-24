// Tests for CLI open-target resolution against real Git repositories.
// Port of the inline tests of src/cli.rs.

///| Creates a temporary Git repository with the given files.
async fn temp_repo(files : Array[String]) -> @support.TestRepo raise {
  let root = @support.TestRepo::new_no_init()
  ignore(root.git(["-c", "init.defaultBranch=main", "init", "-q"]))
  ignore(root.git(["config", "user.email", "test@example.com"]))
  ignore(root.git(["config", "user.name", "Test"]))
  for file in files {
    root.write(file, b"content\n")
  }
  root
}

///| Opens `path` from `cwd` and asserts the expected File History target.
async fn expect_history(cwd : String, path : String, expected : String) -> Unit raise {
  let (repo, view) = @cli.resolve_open_target_in(cwd, path)
  assert_eq(view, @cli.FileHistory(expected))
  assert_true(repo.root.has_prefix("/"))
}

async test "directories_open_the_repository_view" {
  let root = temp_repo(["src/foo.rs"])
  for path in [root.root, "\{root.root}/src"] {
    let (repo, view) = @cli.resolve_open_target_in(root.root, path)
    assert_eq(view, @cli.Repository)
    assert_eq(repo.root, root.root)
  }
}

async test "relative_file_opens_its_file_history" {
  let root = temp_repo(["src/foo.rs"])
  expect_history(root.root, "src/foo.rs", "src/foo.rs")
}

async test "absolute_file_opens_its_file_history" {
  let root = temp_repo(["src/foo.rs"])
  expect_history(root.root, "\{root.root}/src/foo.rs", "src/foo.rs")
}

async test "root_level_file_opens_its_file_history" {
  let root = temp_repo(["README.md"])
  expect_history(root.root, "README.md", "README.md")
}

async test "nested_working_directory_keeps_the_full_relative_path" {
  let root = temp_repo(["src/ui/main_window.rs"])
  expect_history("\{root.root}/src/ui", "main_window.rs", "src/ui/main_window.rs")
}

async test "special_paths_are_preserved_as_paths" {
  let names = ["with space.rs", "citt\u{e0}.rs", "-leading.rs", "tab\tname.rs"]
  let root = temp_repo(names)
  for name in names {
    expect_history(root.root, name, name)
  }
}

async test "versioned_symlink_is_a_file_history_target" {
  let root = temp_repo(["foo.rs"])
  root.symlink("foo.rs", "link.rs")
  ignore(root.git(["add", "link.rs"]))
  // The target must not change the identity of the link (§34).
  expect_history(root.root, "link.rs", "link.rs")
}

async test "file_outside_any_repository_fails" {
  let dir = @fs.tmpdir(prefix="gitilante-cli-outside")
  @fs.write_binary("\{dir}/plain-file.txt", b"content\n")
  let outcome = try {
    ignore(@cli.resolve_open_target_in(dir, "plain-file.txt"))
    Ok(())
  } catch {
    @error.NotARepository(_) => Err(())
    err => fail("unexpected error: \{err.to_string()}")
  }
  assert_true(outcome is Err(_))
}

async test "missing_path_fails_with_a_clear_error" {
  let root = temp_repo([])
  let outcome = try {
    ignore(@cli.resolve_open_target_in(root.root, "does-not-exist.rs"))
    Ok(())
  } catch {
    @error.PathNotFound(_) => Err(())
    err => fail("unexpected error: \{err.to_string()}")
  }
  assert_true(outcome is Err(_))
}