analyses <- function(videos, ...) {
  ids <- vapply(videos, `[[`, "", "id")
  suppressMessages(list(
    bulk = bulk_video_analysis(ids, ...),
    channel = analyze_channel("UC", ...)
  ))
}

test_that("counts no video discloses are unknown, not zero", {
  for (videos in list(
    list(video_item("a", views = "100"), video_item("b", views = "50")),
    list(video_item("a", views = "100"))
  )) {
    serve_videos(videos)
    expect_no_warning(result <- analyses(videos))

    expect_true(all(is.na(result$bulk$video_data$like_count_num)))
    expect_true(all(is.na(result$bulk$video_data$comment_rate)))
    expect_true(all(is.na(result$bulk$benchmarks$likes)))
    expect_identical(result$bulk$summary$avg_engagement_rate, NA_real_)
    expect_identical(result$channel$performance_metrics$avg_likes_per_video, NA_real_)
    expect_identical(result$channel$performance_metrics$avg_comments_per_video, NA_real_)
    expect_identical(result$channel$performance_metrics$engagement_rate, NA_real_)
    expect_no_warning(stats <- get_video_stats("a"))
    expect_true(is.na(stats$like_count))
  }
})

test_that("undisclosed views leave totals and engagement unknown", {
  videos <- list(video_item("a", likes = "5"), video_item("b", likes = "3"))
  serve_videos(videos)
  result <- analyses(videos)

  expect_identical(result$bulk$summary$total_views, NA_real_)
  expect_identical(result$bulk$summary$avg_views, NA_real_)
  expect_identical(result$bulk$summary$avg_engagement_rate, NA_real_)
  expect_equal(nrow(result$bulk$summary$top_performer), 0L)
  expect_identical(result$channel$performance_metrics$total_recent_views, NA_real_)
  expect_identical(result$channel$performance_metrics$engagement_rate, NA_real_)
})

test_that("known counts, including real zeros, are summarized", {
  videos <- list(
    video_item("a", views = "100", likes = "10", comments = "0"),
    video_item("b", views = "50")
  )
  serve_videos(videos)
  result <- analyses(videos)

  expect_equal(result$bulk$video_data$like_count_num, c(10, NA))
  expect_equal(result$bulk$summary$avg_engagement_rate, 0.1)
  expect_equal(result$bulk$summary$total_views, 150)
  expect_equal(result$channel$performance_metrics$avg_comments_per_video, 0)
  expect_equal(result$channel$performance_metrics$avg_likes_per_video, 10)
})

test_that("a trend with no known views has an unknown total", {
  local_mocked_bindings(
    yt_search = function(...) data.frame(video_id = "a", title = "t"),
    get_video_details = function(...) data.frame(id = character())
  )
  result <- suppressMessages(analyze_trends("topic"))
  expect_identical(result$trend_summary$total_views, NA_real_)
  expect_identical(result$trend_summary$avg_engagement, NA_real_)
})

test_that("running out of quota keeps the counts so far, warns and stops asking", {
  videos <- lapply(c("a", "b", "c", "d"), video_item, views = "10")
  thread <- list(id = "t", snippet = list(totalReplyCount = 0))
  comments <- function(query) {
    if (query$videoId == "a") {
      json_response(list(items = list(thread)))
    } else {
      error_response(403L, "quotaExceeded")
    }
  }
  runs <- list(
    function() bulk_video_analysis(letters[1:4], include_comments = TRUE)$video_data,
    function() analyze_channel("UC", include_comments = TRUE)$recent_videos
  )
  for (run in runs) {
    seen <- serve_videos(videos, comments)
    warned <- expect_warning(
      data <- suppressMessages(run()),
      class = "tuber_comments_incomplete"
    )
    expect_equal(data$comments_retrieved, c(1L, NA, NA, NA))
    expect_equal(data$view_count_num, rep(10, 4))
    expect_equal(seen$comments, c("a", "b"))
    expect_equal(warned$video_ids, c("b", "c", "d"))
    expect_s3_class(warned$parent, "tuber_quota_exhausted")
  }
})

test_that("one video's failure does not stop the others", {
  videos <- lapply(c("a", "b"), video_item, views = "10")
  seen <- serve_videos(videos, function(query) {
    if (query$videoId == "a") return(error_response(404L, "videoNotFound"))
    json_response(list(items = list(list(id = "t", snippet = list(totalReplyCount = 0)))))
  })
  expect_warning(
    result <- suppressMessages(bulk_video_analysis(c("a", "b"), include_comments = TRUE)),
    class = "tuber_comments_incomplete"
  )
  expect_equal(result$video_data$comments_retrieved, c(NA, 1L))
})

test_that("comment and caption errors keep YouTube's class and reason", {
  # expect_error(class = ) also matches parents, so compare the class itself.
  local_fake_token()
  local_youtube(function(query, attempt) error_response(403L, "quotaExceeded"))
  for (read in list(
    function() get_all_comments("v"),
    function() download_caption("c")
  )) {
    err <- expect_error(read())
    expect_equal(class(err)[[1]], "tuber_quota_exhausted")
    expect_equal(err$reason, "quotaExceeded")
    expect_equal(err$status_code, 403L)
  }
})

test_that("a repeated channel ID is not reported as missing", {
  local_youtube(function(query, attempt) {
    ids <- setdiff(strsplit(query$id, ",")[[1]], "gone")
    json_response(list(items = lapply(ids, function(id) {
      list(id = id, snippet = list(title = id), statistics = list(viewCount = "1"))
    })))
  })

  expect_no_warning(
    result <- suppressMessages(compare_channels(c("UC1", "UC2", "UC1")))
  )
  expect_equal(nrow(result$comparison), 2L)
  warned <- expect_warning(
    suppressMessages(compare_channels(c("UC1", "UC1", "gone"))),
    class = "tuber_partial_channel_data"
  )
  expect_equal(warned$missing_count, 1L)
})
