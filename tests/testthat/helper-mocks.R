# Mocks at the HTTP layer, so a test exercises tuber's own request, retry and
# error code.
json_response <- function(body, status = 200L) {
  httr2::response_json(status_code = status, body = body)
}

local_fake_token <- function(env = parent.frame()) {
  withr::local_options(
    google_token = httr2::oauth_token("fake-token", expires_in = 3600),
    .local_envir = env
  )
}

quota_exhausted_response <- function(req) {
  json_response(
    list(error = list(
      code = 403,
      message = "The request cannot be completed because you have exceeded your quota.",
      errors = list(list(reason = "quotaExceeded"))
    )),
    status = 403L
  )
}

error_response <- function(status, reason = "backendError") {
  json_response(
    list(error = list(
      code = status, message = reason, errors = list(list(reason = reason))
    )),
    status = status
  )
}

# Answers requests from `respond(query, attempt)`, where `attempt` counts the
# requests so far, and returns an environment recording each request's query.
local_youtube <- function(respond, env = parent.frame()) {
  log <- new.env(parent = emptyenv())
  log$queries <- list()
  withr::local_envvar(YOUTUBE_KEY = "fake-key", .local_envir = env)
  testthat::local_mocked_bindings(
    retry_wait = function(delay) NULL, .package = "tuber", .env = env
  )
  httr2::local_mocked_responses(function(req) {
    query <- httr2::url_parse(req$url)$query
    log$queries[[length(log$queries) + 1L]] <- query
    respond(query, length(log$queries))
  }, env = env)
  log
}

membership_refused <- function(req) {
  json_response(
    list(error = list(
      code = 403,
      message = "The request is not properly authorized to retrieve members.",
      errors = list(list(reason = "channelMembershipsNotEnabled"))
    )),
    status = 403L
  )
}

# Refuses more than 50 IDs, as YouTube documents, and answers the rest.
answer_ids <- function(query, attempt) {
  ids <- strsplit(query$id, ",")[[1]]
  if (length(ids) > 50) {
    return(error_response(400L, "invalidParameter"))
  }
  json_response(list(items = lapply(ids, function(id) list(id = id))))
}
