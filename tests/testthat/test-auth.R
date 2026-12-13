fake_httr2_token <- function(access_token = "abc", ...) {
  httr2::oauth_token(access_token = access_token, ...)
}

fake_token_cache <- function(token, client = tuber:::.oauth_client("id", "secret")) {
  structure(list(token = token, client = client), class = "tuber_token_cache")
}

test_that("yt_oauth uses cached token when available", {
  fake_token <- fake_httr2_token()
  tf <- withr::local_tempfile(fileext = ".rds")
  saveRDS(fake_token_cache(fake_token), tf)
  withr::local_options(google_token = NULL, tuber.oauth_client = NULL)

  with_mocked_bindings(
    oauth_flow_auth_code = function(...) stop("oauth_flow_auth_code should not be called"),
    {
      result <- yt_oauth(token = tf)
      expect_identical(result, fake_token)
      expect_identical(getOption("google_token"), fake_token)
      expect_equal(getOption("tuber.oauth_client")$id, "id")
    }
  )
})

test_that("yt_oauth saves new token when none cached", {
  fake_token <- fake_httr2_token()
  tf <- withr::local_tempfile(fileext = ".rds")

  with_mocked_bindings(
    oauth_flow_auth_code = function(...) fake_token,
    {
      result <- yt_oauth(app_id = "id", app_secret = "secret", token = tf, scope = "ssl")
      expect_identical(result, fake_token)
      saved <- readRDS(tf)
      expect_s3_class(saved, "tuber_token_cache")
      expect_identical(saved$token, fake_token)
      expect_equal(saved$client$id, "id")
    }
  )
})

test_that("yt_oauth exposes the channel-memberships scope", {
  fake_token <- fake_httr2_token()
  captured_scope <- NULL
  tf <- withr::local_tempfile(fileext = ".rds")

  with_mocked_bindings(
    oauth_flow_auth_code = function(client, scope, ...) {
      captured_scope <<- scope
      fake_token
    },
    {
      yt_oauth(
        app_id = "id",
        app_secret = "secret",
        token = tf,
        scope = "channel_memberships"
      )
    }
  )

  expect_equal(
    captured_scope,
    "https://www.googleapis.com/auth/youtube.channel-memberships.creator"
  )
})

test_that("a token cache written by httr is reported, not silently reused", {
  legacy <- structure(
    list(credentials = list(access_token = "abc"), app = NULL, endpoint = NULL),
    class = c("Token2.0", "Token")
  )
  tf <- withr::local_tempfile(fileext = ".rds")
  saveRDS(legacy, tf)
  fresh <- fake_httr2_token("fresh")

  with_mocked_bindings(
    oauth_flow_auth_code = function(...) fresh,
    {
      expect_message(
        result <- yt_oauth(app_id = "id", app_secret = "secret", token = tf),
        "older version of tuber"
      )
      expect_identical(result, fresh)
    }
  )
})

test_that("yt_oauth refuses to write into httr's shared .httr-oauth cache", {
  # .httr-oauth is httr's cache, shared with every other httr package in the
  # same working directory. Writing an httr2 token there would break them.
  tf <- file.path(withr::local_tempdir(), ".httr-oauth")

  with_mocked_bindings(
    oauth_flow_auth_code = function(...) fake_httr2_token(),
    {
      expect_error(
        yt_oauth(app_id = "id", app_secret = "secret", token = tf),
        class = "tuber_token_would_clobber"
      )
    }
  )
})

test_that("a legacy token at tuber's own path is replaced, not refused", {
  legacy <- structure(list(credentials = list(access_token = "abc")),
    class = c("Token2.0", "Token")
  )
  tf <- withr::local_tempfile(fileext = ".rds")
  saveRDS(legacy, tf)
  fresh <- fake_httr2_token("fresh")

  with_mocked_bindings(
    oauth_flow_auth_code = function(...) fresh,
    {
      suppressMessages(yt_oauth(app_id = "id", app_secret = "secret", token = tf))
      expect_identical(readRDS(tf)$token, fresh)
    }
  )
})

test_that("an expired token is refreshed rather than re-authorized", {
  expired <- httr2::oauth_token(
    access_token = "stale",
    refresh_token = "refresh-me",
    expires_in = -1000
  )
  withr::local_options(
    google_token = expired,
    tuber.oauth_client = tuber:::.oauth_client("id", "secret")
  )

  refreshed <- fake_httr2_token("fresh")
  with_mocked_bindings(
    oauth_flow_refresh = function(client, refresh_token, ...) {
      expect_equal(refresh_token, "refresh-me")
      refreshed
    },
    {
      expect_equal(tuber:::yt_access_token(), "fresh")
      expect_identical(getOption("google_token"), refreshed)
    }
  )
})

test_that("yt_set_key rejects anything but one non-empty string", {
  expect_error(yt_set_key(""), "key")
  expect_error(yt_set_key(c("a", "b")), "key")
})

scope_urls <- c(
  ssl = "https://www.googleapis.com/auth/youtube.force-ssl",
  channel_memberships = "https://www.googleapis.com/auth/youtube.channel-memberships.creator"
)

local_cached_app <- function(scope = "ssl", env = parent.frame()) {
  tf <- withr::local_tempfile(fileext = ".rds", .local_envir = env)
  withr::local_options(google_token = NULL, tuber.oauth_client = NULL, .local_envir = env)
  token <- fake_httr2_token("cached", scope = scope_urls[[scope]])
  saveRDS(fake_token_cache(token, tuber:::.oauth_client("A", "secret-a")), tf)
  tf
}

test_that("yt_oauth signs in again for a different app or scope", {
  cases <- list(
    list(args = list("B", "secret-b"), id = "B", scope = "ssl"),
    list(args = list(scope = "channel_memberships"), id = "A", scope = "channel_memberships"),
    list(args = list(reauth = TRUE), id = "A", scope = "ssl")
  )
  for (case in cases) {
    tf <- local_cached_app()
    local_mocked_bindings(oauth_flow_auth_code = function(client, auth_url, scope) {
      fake_httr2_token(paste("new for", client$id), scope = scope)
    })

    expect_message(
      result <- do.call(yt_oauth, c(case$args, token = tf)),
      class = "tuber_token_replaced"
    )

    expect_equal(result$access_token, paste("new for", case$id))
    expect_equal(result$scope, scope_urls[[case$scope]])
    expect_equal(getOption("tuber.oauth_client")$id, case$id)
    saved <- readRDS(tf)
    expect_identical(saved$token, result)
    expect_equal(saved$client$id, case$id)
  }
})

test_that("signing in again keeps the cached token's scope", {
  tf <- local_cached_app("channel_memberships")
  local_mocked_bindings(oauth_flow_auth_code = function(client, auth_url, scope) {
    fake_httr2_token("new", scope = scope)
  })

  result <- suppressMessages(yt_oauth(reauth = TRUE, token = tf))

  expect_equal(result$scope, scope_urls[["channel_memberships"]])
})

test_that("yt_oauth reuses a cached token that matches", {
  local_mocked_bindings(
    oauth_flow_auth_code = function(...) stop("no sign-in should happen")
  )
  for (args in list(
    list(), list("A"), list("A", "secret-a"), list("A", "secret-a", scope = "ssl")
  )) {
    tf <- local_cached_app()
    expect_no_message(result <- do.call(yt_oauth, c(args, token = tf)))
    expect_equal(result$access_token, "cached")
    expect_equal(getOption("tuber.oauth_client")$id, "A")
  }
})

test_that("yt_oauth saves a rotated client secret", {
  tf <- local_cached_app()

  yt_oauth("A", "rotated", token = tf)

  saved <- readRDS(tf)
  expect_equal(saved$client$secret, "rotated")
  expect_equal(saved$token$access_token, "cached")
})

test_that("a failed sign-in leaves the cached token in place", {
  tf <- local_cached_app()
  before <- readRDS(tf)
  local_mocked_bindings(oauth_flow_auth_code = function(...) stop("browser closed"))

  expect_error(suppressMessages(yt_oauth("B", "secret-b", token = tf)), "browser closed")
  expect_equal(readRDS(tf), before)
})

test_that("a different app needs its secret", {
  tf <- local_cached_app()
  expect_error(yt_oauth("B", token = tf), class = "tuber_oauth_credentials_required")
})

test_that("the token cache is readable by its owner only", {
  skip_on_os("windows")
  umask <- Sys.umask("022")
  withr::defer(Sys.umask(umask))
  withr::local_options(google_token = NULL, tuber.oauth_client = NULL)
  mode <- function(path) format(file.mode(path))
  local_mocked_bindings(oauth_flow_auth_code = function(...) fake_httr2_token())

  new <- withr::local_tempfile(fileext = ".rds")
  yt_oauth("id", "secret", token = new)
  expect_equal(mode(new), "600")
  expect_equal(format(Sys.umask()), "22")

  cached <- local_cached_app()
  expect_equal(mode(cached), "644")
  yt_oauth(token = cached)
  expect_equal(mode(cached), "600")

  unusable <- withr::local_tempfile(lines = "not a token")
  yt_oauth("id", "secret", token = unusable)
  expect_equal(mode(unusable), "600")
})

test_that("a directory given as the token path keeps its mode", {
  skip_on_os("windows")
  dir <- withr::local_tempdir()
  before <- file.mode(dir)
  local_mocked_bindings(oauth_flow_auth_code = function(...) fake_httr2_token())
  # saveRDS() adds a base warning of its own.
  suppressWarnings(
    expect_warning(yt_oauth("id", "secret", token = dir), class = "tuber_token_save_error")
  )
  expect_equal(file.mode(dir), before)
})

test_that("a new secret alone updates the cached app", {
  cached <- local_cached_app()
  id <- readRDS(cached)$client$id
  local_mocked_bindings(oauth_flow_auth_code = function(...) stop("should not sign in"))
  yt_oauth(app_secret = "rotated", token = cached)
  expect_equal(readRDS(cached)$client$secret, "rotated")
  expect_equal(readRDS(cached)$client$id, id)
})
