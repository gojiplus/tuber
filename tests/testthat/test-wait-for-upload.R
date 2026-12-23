test_that("video polling uses owner-only requests and stops when processing succeeds", {
  local_fake_token()
  yt_reset_quota()
  withr::defer(yt_reset_quota())
  calls <- new.env()
  calls$count <- 0L
  calls$delays <- numeric()
  local_mocked_bindings(pause = function(seconds) calls$delays <- c(calls$delays, seconds))
  httr2::local_mocked_responses(function(req) {
    calls$count <- calls$count + 1L
    url <- httr2::url_parse(req$url)
    expect_identical(url$path, "/youtube/v3/videos")
    expect_identical(url$query, list(part = "processingDetails", id = "video"))
    headers <- httr2::req_get_headers(req, redacted = "reveal")
    expect_true("authorization" %in% tolower(names(headers)))
    status <- c("processing", "succeeded")[[calls$count]]
    json_response(list(items = list(list(
      id = "video", processingDetails = list(processingStatus = status)
    ))))
  })
  video <- wait_for_upload("video", interval = 7)
  expect_identical(calls$delays, 7)
  expect_identical(video, data.frame(
    video_id = "video", caption_id = NA_character_, status = "succeeded",
    polls = 2L, quota_units = 2L
  ))
  expect_equal(yt_get_quota_usage()$quota_used[[1]], 2)
})

test_that("captions use both IDs and charge for every check", {
  local_fake_token()
  yt_reset_quota()
  withr::defer(yt_reset_quota())
  log <- local_youtube(function(query, attempt) {
    status <- c("syncing", "serving")[[attempt]]
    json_response(list(items = list(list(id = "track", snippet = list(status = status)))))
  })
  track <- wait_for_upload("video", "track")
  expect_equal(log$queries, rep(list(list(part = "snippet", videoId = "video", id = "track")), 2))
  expect_identical(track$status, "serving")
  expect_identical(track$caption_id, "track")
  expect_equal(track$quota_units, 100)
  expect_equal(yt_get_quota_usage()$quota_used[[1]], 100)
})

test_that("invalid settings and unaffordable polls make no requests", {
  local_fake_token()
  yt_reset_quota()
  limit <- .tuber_env$quota_limit[["data"]]
  withr::defer(yt_set_quota_limit(limit))
  yt_set_quota_limit(49)
  log <- local_youtube(function(query, attempt) stop("Unexpected request"))
  for (invalid in list(-1, 0, NA, Inf, "1", c(1, 2))) {
    expect_error(wait_for_upload("id", timeout = invalid), "timeout")
    expect_error(wait_for_upload("id", interval = invalid), "interval")
  }
  expect_error(wait_for_upload(""), "video_id")
  expect_error(wait_for_upload("v", ""), "caption_id")
  expect_error(wait_for_upload("v", async = NA), "async")
  error <- expect_error(wait_for_upload("v", "c"), class = "tuber_quota_exhausted")
  expect_equal(error$quota_cost, 50)
  expect_length(log$queries, 0)
})

test_that("processing failures carry the reason and cannot look successful", {
  local_fake_token()
  log <- local_youtube(function(query, attempt) {
    item <- switch(attempt,
      list(id = "v", processingDetails = list(
        processingStatus = "failed", processingFailureReason = "transcodeFailed"
      )),
      list(id = "c", snippet = list(status = "failed", failureReason = "unknownFormat")),
      list(id = "v", processingDetails = list(processingStatus = "terminated")),
      list(id = "v"),
      list(id = "other"),
      list(id = "v", processingDetails = list(processingStatus = "processing"))
    )
    json_response(list(items = list(item)))
  })
  video <- expect_error(wait_for_upload("v"), class = "tuber_processing_failed")
  expect_equal(video$reason, "transcodeFailed")
  track <- expect_error(wait_for_upload("v", "c"), class = "tuber_processing_failed")
  expect_equal(track$reason, "unknownFormat")
  expect_error(wait_for_upload("v"), class = "tuber_processing_failed")
  expect_error(wait_for_upload("v"), class = "tuber_unknown_processing_status")
  expect_error(wait_for_upload("v"), class = "tuber_upload_not_found")
  error <- expect_error(wait_for_upload("v", timeout = 1), class = "tuber_processing_timeout")
  expect_equal(error$polls, 1)
  expect_length(log$queries, 6)
})

test_that("the promise handles processing and HTTP errors through the same OAuth path", {
  skip_if_not_installed("promises")
  skip_if_not_installed("later")
  skip_if_not_installed("curl")
  local_fake_token()
  yt_reset_quota()
  withr::defer(yt_reset_quota())
  log <- local_youtube(function(query, attempt) {
    if (attempt == 3L) return(quota_exhausted_response(NULL))
    status <- c("syncing", "serving")[[attempt]]
    json_response(list(items = list(list(id = "c", snippet = list(status = status)))))
  })
  later::with_temp_loop({
    results <- new.env()
    pending <- wait_for_upload("v", "c", interval = 0.01, async = TRUE)
    expect_true(promises::is.promise(pending))
    expect_length(log$queries, 0L)
    promises::then(pending, function(value) results$caption <- value)
    deadline <- Sys.time() + 5
    while (!length(results) && Sys.time() < deadline) later::run_now(0.05)
    expect_identical(results$caption$status, "serving")
    expect_identical(results$caption$polls, 2L)
    pending <- wait_for_upload("v", async = TRUE)
    promises::catch(pending, function(error) results$error <- error)
    while (length(results) < 2L && Sys.time() < deadline) later::run_now(0.05)
    expect_s3_class(results$error, "tuber_quota_exhausted")
    expect_length(log$queries, 3L)
    expect_equal(yt_get_quota_usage()$quota_used[[1]], 101)
  })
})

test_that("an async timeout stops before scheduling an unaffordable delay", {
  skip_if_not_installed("promises")
  skip_if_not_installed("later")
  skip_if_not_installed("curl")
  local_fake_token()
  yt_reset_quota()
  withr::defer(yt_reset_quota())
  log <- local_youtube(function(query, attempt) {
    item <- list(id = "v", processingDetails = list(processingStatus = "processing"))
    json_response(list(items = list(item)))
  })
  later::with_temp_loop({
    result <- new.env()
    pending <- wait_for_upload("v", timeout = 10, interval = 30, async = TRUE)
    promises::catch(pending, function(error) result$error <- error)
    deadline <- Sys.time() + 5
    while (!length(result) && Sys.time() < deadline) later::run_now(0.05)
    expect_s3_class(result$error, "tuber_processing_timeout")
    expect_identical(result$error$polls, 1L)
    expect_length(log$queries, 1L)
  })
})
