# Basic functionality tests that don't require API access
test_that("Core functions exist", {
  expect_true(exists("yt_search"))
  expect_true(exists("get_video_details"))
  expect_true(exists("get_all_comments"))
  expect_true(exists("list_playlist_items"))
  expect_true(exists("list_channel_videos"))
})

test_that("Parameter validation works", {
  expect_error(get_all_comments(video_id = NULL), "Must be of type 'string'")
  expect_error(get_all_comments(video_id = c("a", "b")), "Must have length 1")
  expect_error(yt_search(term = NULL), "Must be of type 'string'")
})

test_that("Quota management functions work", {
  expect_true(exists("yt_get_quota_usage"))
  expect_true(exists("yt_set_quota_limit"))
  expect_true(exists("yt_reset_quota"))

  # Test quota usage function
  quota_info <- yt_get_quota_usage()
  expect_s3_class(quota_info, "data.frame")
  expect_true("quota_used" %in% names(quota_info))
  expect_true("quota_limit" %in% names(quota_info))
  expect_setequal(quota_info$bucket, c("data", "search", "video_uploads"))

  # Test quota limit setting
  original_limit <- quota_info$quota_limit[quota_info$bucket == "data"]
  yt_set_quota_limit(15000, bucket = "data")
  updated <- yt_get_quota_usage()
  expect_equal(updated$quota_limit[updated$bucket == "data"], 15000)

  # Reset to original
  yt_set_quota_limit(original_limit, bucket = "data")
})

test_that("Authentication functions exist", {
  expect_true(exists("yt_oauth"))
  expect_true(exists("yt_token"))
  expect_true(exists("yt_authorized"))
  expect_true(exists("yt_get_key"))
  expect_true(exists("yt_set_key"))
})

test_that("a column pulled out of a result is a plain vector", {
  plain <- data.frame(id = c("a", "b"), n = c(1, 2))
  plain$tags <- list("x", c("y", "z"))
  for (base in list(plain, dplyr::as_tibble(plain))) {
    result <- tuber:::add_tuber_attributes(base, function_name = "f", results_found = 2)
    for (column in names(base)) {
      expect_identical(result[, column, drop = TRUE], base[[column]])
    }
    expect_equal(dplyr::coalesce(result[, "n", drop = TRUE], 0), c(1, 2))
    for (table in list(result[1, ], result["n"], result[, "n", drop = FALSE])) {
      expect_s3_class(table, c("tuber_result", "data.frame"))
      expect_equal(attr(table, "tuber_function"), "f")
    }
  }

  response <- tuber:::add_tuber_attributes(list(items = list(1), kind = "k"), function_name = "f")
  expect_equal(attr(response["items"], "tuber_function"), "f")
})

test_that("the cache can be cleared one endpoint at a time", {
  withr::defer(suppressMessages({
    tuber_cache_clear()
    tuber_cache_config()
  }))
  for (dir in list(NULL, withr::local_tempdir())) {
    suppressMessages(tuber_cache_config(cache_dir = dir))
    suppressMessages(tuber_cache_clear())
    keys <- vapply(c("videoCategories", "i18nRegions"), function(endpoint) {
      key <- tuber:::generate_cache_key(endpoint, list(part = "snippet"))
      tuber:::store_cached_response(key, endpoint)
      key
    }, "")

    expect_equal(suppressMessages(tuber_cache_clear(pattern = "videoCategories")), 1)

    expect_null(tuber:::get_cached_response(keys[["videoCategories"]]))
    expect_equal(tuber:::get_cached_response(keys[["i18nRegions"]]), "i18nRegions")
  }
})
