test_that("yt_search obeys max_results against the live API", {
  skip_if_no_api_key()

  res <- yt_search(term = "cats", type = "channel", max_results = 5)

  expect_s3_class(res, "data.frame")
  expect_gt(nrow(res), 0)
  expect_lte(nrow(res), 5)
})

test_that("yt_search pages past the 50-item page cap against the live API", {
  skip_if_no_api_key()

  res <- yt_search(term = "cats", type = "video", max_results = 100)

  expect_lte(nrow(res), 100)
  # YouTube itself repeats a few videos across pages, so count distinct ones.
  expect_gt(length(unique(res$video_id)), 50)
})
