test_that("ID lookups are split into requests of 50 and return every ID", {
  local_fake_token()
  ids <- paste0("id", 1:120)
  lookups <- list(
    playlist_id = function(...) list_playlists(playlist_ids = ids, ...),
    playlist_item_id = function(...) list_playlist_items(playlist_item_ids = ids, ...),
    subscription_id = function(...) list_subscriptions(subscription_ids = ids, ...),
    thread_id = function(...) list_comment_threads(thread_ids = ids, ...),
    comment_id = function(...) list_comments(comment_ids = ids, ...),
    broadcast_id = function(...) list_live_broadcasts(broadcast_ids = ids, ...),
    section_id = function(...) list_channel_sections(section_ids = ids, ...),
    channel_id = function(...) get_channel_details(channel_ids = ids, ...)
  )
  for (column in names(lookups)) {
    log <- local_youtube(answer_ids)
    result <- lookups[[column]]()
    raw <- lookups[[column]](simplify = FALSE)

    sizes <- lengths(strsplit(vapply(log$queries, `[[`, "", "id"), ","))
    expect_equal(sizes, rep(c(50, 50, 20), 2), info = column)
    expect_false(any(c("maxResults", "pageToken") %in% names(log$queries[[1]])), info = column)
    expect_setequal(result[[column]], ids)
    expect_equal(attr(result, "tuber_api_calls"), 3, info = column)
    expect_length(raw$items, 120)
  }
})

test_that("max_results does not cut an ID lookup", {
  local_youtube(answer_ids)
  result <- list_playlists(playlist_ids = paste0("p", 1:30), max_results = 10)
  expect_equal(nrow(result), 30L)
})

test_that("subscription lookups by ID require OAuth", {
  expect_error(
    list_subscriptions(subscription_ids = "s", auth = "key"),
    class = "tuber_auth_required"
  )
})

test_that("more than 50 comments are refused before any is moderated", {
  local_fake_token()
  log <- local_youtube(function(query, attempt) json_response(list()))
  expect_error(
    set_comment_moderation_status(paste0("c", 1:51), "rejected"),
    "comment_ids"
  )
  expect_length(log$queries, 0)
})

test_that("an empty page ends collection even when it carries a new token", {
  local_fake_token()
  reads <- list(
    function() list_playlist_items(playlist_id = "p", max_results = 1e6, simplify = FALSE),
    function() list_live_chat_messages("chat", max_results = 1e6, simplify = FALSE),
    function() list_channel_members(mode = "updates", max_results = 1e6, simplify = FALSE)
  )
  for (read in reads) {
    log <- local_youtube(function(query, attempt) {
      items <- if (attempt == 1) list(list(id = "a"), list(id = "b")) else list()
      json_response(list(items = items, nextPageToken = paste0("token", attempt)))
    })
    result <- read()
    expect_length(log$queries, 2)
    expect_length(result$items, 2)
    expect_equal(result$nextPageToken, "token2")
  }
})

test_that("video categories are looked up 50 at a time", {
  log <- local_youtube(answer_ids)
  result <- list_video_categories(category_ids = as.character(1:51))
  expect_equal(nrow(result), 51L)
  expect_length(log$queries, 2)
  expect_equal(attr(result, "tuber_api_calls"), 2)
})

test_that("an empty first page is followed once", {
  local_fake_token()
  log <- local_youtube(function(query, attempt) {
    if (attempt == 1) {
      json_response(list(items = list(), nextPageToken = "t1"))
    } else {
      json_response(list(items = list(list(id = "a"))))
    }
  })
  expect_length(list_playlist_items(playlist_id = "p", max_results = 1, simplify = FALSE)$items, 1)
  expect_length(log$queries, 2)
})

test_that("live chat uses YouTube's path and waits as long as it asks", {
  # Google answers 404 for liveChatMessages, which tuber used through 3.0.0.
  local_fake_token()
  waits <- numeric()
  paths <- character()
  local_mocked_bindings(pause = function(delay) waits <<- c(waits, delay))
  httr2::local_mocked_responses(function(req) {
    url <- httr2::url_parse(req$url)
    paths <<- c(paths, url$path)
    page <- length(paths)
    json_response(list(
      items = list(list(id = paste0("m", page))),
      nextPageToken = paste0("t", page),
      pollingIntervalMillis = 5000 * page
    ))
  })

  result <- list_live_chat_messages("chat", max_results = 2, simplify = FALSE)

  expect_equal(unique(paths), "/youtube/v3/liveChat/messages")
  expect_equal(waits, 5)
  expect_equal(result$pollingIntervalMillis, 10000)
  expect_equal(result$nextPageToken, "t2")
})

test_that("comments never request the same page twice within a collection", {
  for (tokens in list(c("a", "a"), c("a", "b", "a"))) {
    log <- local_youtube(function(query, attempt) {
      json_response(list(
        items = list(list(id = query$pageToken %||% "first")),
        nextPageToken = tokens[[min(attempt, length(tokens))]]
      ))
    })
    expect_error(
      list_comments(parent_id = "parent", max_results = 4),
      class = "tuber_repeated_page_token"
    )
    expect_length(log$queries, length(tokens))
  }
})

test_that("resuming includes the starting token in the cycle check", {
  log <- local_youtube(function(query, attempt) {
    json_response(list(items = list(list(id = "a")), nextPageToken = query$pageToken))
  })
  expect_error(
    list_comments(parent_id = "parent", page_token = "start", max_results = 2, simplify = FALSE),
    class = "tuber_repeated_page_token"
  )
  expect_length(log$queries, 1)
  expect_identical(log$queries[[1]]$pageToken, "start")
})

test_that("a repeated token is harmless when no further page is needed", {
  log <- local_youtube(function(query, attempt) {
    json_response(list(items = list(list(id = paste0("c", attempt))), nextPageToken = "a"))
  })
  comments <- list_comments(parent_id = "parent", max_results = 2)
  expect_identical(comments$comment_id, c("c1", "c2"))
  expect_length(log$queries, 2)
})
