test_that("list reads leave page size to YouTube and stop after the first page", {
  paths <- character()
  local_mocked_bindings(tuber_GET = function(path, query, ...) {
    paths <<- c(paths, path)
    expect_null(query$maxResults)
    expect_null(query$pageToken)
    list(items = list(), nextPageToken = "another")
  })
  list_comments(parent_id = "parent")
  list_comment_threads(video_id = "abcdefghijk")
  list_playlist_items(playlist_id = "playlist")
  list_playlists(channel_id = "channel")
  list_subscriptions(channel_id = "channel")
  list_channel_activities(channel_id = "channel")
  list_live_broadcasts(status = "completed")
  list_live_chat_messages(live_chat_id = "chat")
  list_super_chat_events()
  list_channel_members()
  list_popular_videos()
  expect_identical(paths, c(
    "comments", "commentThreads", "playlistItems", "playlists", "subscriptions",
    "activities", "liveBroadcasts", "liveChat/messages", "superChatEvents", "members", "videos"
  ))
})

test_that("default search preserves mixed resource types and API order", {
  items <- list(
    list(id = list(channelId = "c")),
    list(id = list(videoId = "v")),
    list(id = list(playlistId = "p"))
  )
  local_mocked_bindings(tuber_GET = function(path, query, ...) {
    expect_equal(query, list(part = "snippet", q = "topic"))
    list(items = items, nextPageToken = "another")
  })
  result <- yt_search("topic")
  expect_identical(result$resource_type, c("channel", "video", "playlist"))
  expect_identical(result$resource_id, c("c", "v", "p"))
  expect_identical(attr(result, "tuber_pages_retrieved"), 1)
  items <- list()
  expect_identical(names(yt_search("topic")), names(result))
})

test_that("simplifying threads preserves the order YouTube returned", {
  thread <- function(id, date) {
    comment <- list(id = id, snippet = list(publishedAt = date))
    list(id = id, snippet = list(topLevelComment = comment))
  }
  local_mocked_bindings(tuber_GET = function(...) {
    list(items = list(thread("new", "2025-02-01T00:00:00Z"), thread("old", "2025-01-01T00:00:00Z")))
  })
  expect_identical(list_comment_threads(video_id = "abcdefghijk")$thread_id, c("new", "old"))
})

test_that("video filters cannot silently disappear from mixed searches", {
  expect_error(yt_search("topic", video_duration = "long"), class = "tuber_conflicting_parameters")
})

test_that("explicit page limits preserve Google's page size", {
  tokens <- character()
  local_mocked_bindings(tuber_GET = function(path, query, ...) {
    expect_null(query$maxResults)
    tokens <<- c(tokens, query$pageToken %||% "start")
    list(items = list(list(id = list(videoId = "v"))), nextPageToken = paste0("p", length(tokens)))
  })
  result <- yt_search("topic", max_pages = 2)
  expect_identical(tokens, c("start", "p1"))
  expect_equal(nrow(result), 2)
})
