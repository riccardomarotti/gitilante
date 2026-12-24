// Integration tests: repository discovery against real Git repositories.
// Port of tests/repository.rs.

async test "discovers_the_working_tree_root" {
  let repo = @support.TestRepo::new()
  let discovered = @repo.discover(repo.root)
  assert_eq(discovered.root, repo.root)
}

async test "discovers_the_repository_from_a_subdirectory" {
  let repo = @support.TestRepo::new()
  repo.write("src/deep/nested/file.rs", b"fn main() {}\n")
  let discovered = @repo.discover("\{repo.root}/src/deep/nested")
  assert_eq(discovered.root, repo.root)
}

async test "reports_a_clear_error_outside_any_repository" {
  let outside = @env.current_dir().unwrap_or("/tmp")
  // This test requires a directory outside any repository; the temp dir
  // of the system is the conventional choice.
  let outcome = try {
    ignore(@repo.discover("/tmp"))
    Ok(())
  } catch {
    @error.NotARepository(path) => Err(path)
    err => fail("expected NotARepository, got \{err.to_string()}")
  }
  match outcome {
    Ok(_) => println("skipping: temp dir is inside a Git repository")
    Err(path) => assert_eq(path, "/tmp")
  }
}

async test "reports_a_clear_error_for_a_missing_path" {
  let repo = @support.TestRepo::new()
  let missing = "\{repo.root}/does-not-exist"
  let outcome = try {
    ignore(@repo.discover(missing))
    Ok(())
  } catch {
    @error.NotARepository(path) => Err(path)
    err => fail("expected NotARepository, got \{err.to_string()}")
  }
  match outcome {
    Ok(_) => fail("expected NotARepository")
    Err(path) => assert_eq(path, missing)
  }
}

async test "discovered_root_is_an_absolute_path" {
  let repo = @support.TestRepo::new()
  let discovered = @repo.discover(repo.root)
  assert_true(discovered.root.has_prefix("/"))
}