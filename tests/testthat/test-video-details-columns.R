test_that("nested fields stay list columns and the rest are plain", {
  thumb <- function(size) list(url = paste0(size, ".jpg"), width = 120, height = 90)
  full <- list(
    kind = "youtube#video", etag = "e1", id = "a",
    snippet = list(
      title = "A", tags = list("x", "y"),
      thumbnails = list(default = thumb("d"), maxres = thumb("m")),
      localized = list(title = "A", description = "")
    ),
    statistics = list(viewCount = "5", likeCount = "1"),
    status = list(privacyStatus = "public"),
    contentDetails = list(duration = "PT1S", regionRestriction = list(allowed = list("US", "CA")))
  )
  sparse <- list(
    kind = "youtube#video", etag = "e2", id = "b",
    snippet = list(title = "B"), statistics = list(viewCount = "7"),
    status = list(privacyStatus = "public"), contentDetails = list(duration = "PT2S")
  )
  local_youtube(function(query, attempt) {
    json_response(list(
      kind = "k", etag = "e", items = list(full, sparse),
      pageInfo = list(totalResults = 2, resultsPerPage = 2)
    ))
  })

  details <- get_video_details(
    c("a", "b"),
    part = c("snippet", "statistics", "status", "contentDetails")
  )

  expect_setequal(names(details), c(
    "response_kind", "response_etag", "items_kind", "items_etag", "id",
    "snippet_title", "snippet_tags", "snippet_thumbnails", "snippet_localized",
    "statistics_viewCount", "statistics_likeCount", "status_privacyStatus",
    "contentDetails_duration", "contentDetails_regionRestriction",
    "pageInfo_totalResults", "pageInfo_resultsPerPage"
  ))
  expect_setequal(names(details)[vapply(details, is.list, logical(1))], c(
    "snippet_tags", "snippet_thumbnails", "snippet_localized", "contentDetails_regionRestriction"
  ))
  expect_equal(details$snippet_thumbnails[[1]]$maxres$url, "m.jpg")
  expect_equal(details$statistics_likeCount, c("1", NA))

  flat <- details[!vapply(details, is.list, logical(1))]
  expect_no_error(write.csv(flat, withr::local_tempfile()))
})
