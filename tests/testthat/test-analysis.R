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
