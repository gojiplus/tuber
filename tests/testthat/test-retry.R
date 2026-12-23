test_that("a server error partway through a list is retried", {
  item <- function(i) {
    list(id = list(videoId = paste0("v", i)), snippet = list(title = "t"))
  }

  two_pages <- function(query) {
    if (is.null(query$pageToken)) {
      json_response(list(items = lapply(1:2, item), nextPageToken = "p2"))
    } else {
      json_response(list(items = lapply(3:4, item)))
    }
  }

  reads <- list(
    function() yt_search("x", max_results = 4),
    function() list_comments(parent_id = "c", max_results = 4),
    function() list_playlists(channel_id = "c", max_results = 4),
    function() list_popular_videos(max_results = 4),
    function() list_comment_threads(video_id = "v", max_results = 4)
  )
  for (read in reads) {
    log <- local_youtube(function(query, attempt) {
      if (attempt == 2) error_response(503L) else two_pages(query)
    })

    result <- suppressMessages(read())

    expect_equal(nrow(result), 4L)
    expect_length(log$queries, 3)
    expect_equal(log$queries[[2]], log$queries[[3]])
  }
})

test_that("a lasting server error gives up after four requests, each charged", {
  yt_reset_quota()
  withr::defer(yt_reset_quota())
  log <- local_youtube(function(query, attempt) error_response(503L))

  err <- expect_error(suppressMessages(get_video_details("v")))

  expect_equal(class(err)[[1]], "tuber_http_error")
  expect_equal(err$status_code, 503L)
  expect_length(log$queries, 4)
  expect_equal(yt_get_quota_usage()$quota_used[[1]], 4)
})

test_that("only errors that can pass are retried", {
  requests <- function(status, reason) {
    log <- local_youtube(function(query, attempt) error_response(status, reason))
    expect_error(suppressMessages(list_playlists(channel_id = "c")))
    length(log$queries)
  }

  expect_equal(requests(403L, "rateLimitExceeded"), 4)
  expect_equal(requests(403L, "quotaExceeded"), 1)
  expect_equal(requests(403L, "forbidden"), 1)
  expect_equal(requests(404L, "notFound"), 1)
})

test_that("a write is sent once, whatever the error", {
  local_fake_token()
  log <- local_youtube(function(query, attempt) error_response(503L))

  expect_error(post_comment("v", text = "hello"), class = "tuber_http_error")

  expect_length(log$queries, 1)
})

test_that("a read without credentials is refused before quota is charged", {
  withr::local_envvar(YOUTUBE_KEY = NA)
  withr::local_options(google_token = NULL)
  yt_reset_quota()
  withr::defer(yt_reset_quota())
  expect_error(list_playlists(channel_id = "c"), class = "tuber_key_required")
  expect_error(list_abuse_report_reasons(), class = "tuber_auth_required")
  expect_equal(sum(yt_get_quota_usage()$quota_used), 0)
})
