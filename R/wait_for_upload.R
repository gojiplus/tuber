#' Wait for YouTube to process an uploaded video or caption
#'
#' Call after [upload_video()] or [upload_caption()] using the owner's OAuth
#' token. This only reads status. It never submits an upload or changes privacy.
#' A processed private video or draft caption can still be hidden from viewers.
#'
#' Each video check costs one Data API unit and each caption check costs 50.
#' Polling stops before exceeding the remaining session estimate from
#' [yt_get_quota_usage()]. Each poll makes one request without automatic retries.
#' A timeout stops local polling only. Resume by passing the same IDs again.
#'
#' @param video_id One YouTube video ID, such as `video$content$id` from
#'   [upload_video()].
#' @param caption_id Optional caption track ID, such as `caption$content$id`
#'   from [upload_caption()]. Supply this to check the track instead of the video.
#' @param timeout Total seconds allowed for polling.
#' @param interval Seconds between checks. The first check runs immediately.
#' @param async If `TRUE`, return a promise and let R continue working.
#'   Requires promises, later and curl. Keep the event loop running until the
#'   promise settles. In scripts, use the default blocking call.
#' @return A one-row data frame with `video_id`, `caption_id`, `status`,
#'   `polls` and `quota_units`, or a promise for that data frame. Failed or
#'   terminated processing raises `tuber_processing_failed` with `status` and
#'   `reason` fields. A timeout raises `tuber_processing_timeout`.
#' @references
#' [Video processing](https://developers.google.com/youtube/v3/docs/videos#processingDetails)
#' and [caption status](https://developers.google.com/youtube/v3/docs/captions#snippet.status).
#' @examples
#' \dontrun{
#' wait_for_upload(video_id = "YOUR_VIDEO_ID")
#' pending <- wait_for_upload("YOUR_VIDEO_ID", "YOUR_CAPTION_ID", async = TRUE)
#' promises::then(pending, print, function(error) message(conditionMessage(error)))
#' }
#' @md
#' @export
wait_for_upload <- function(video_id, caption_id = NULL, timeout = 300, interval = 30,
                            async = FALSE) {
  assert_string(video_id, min.chars = 1)
  assert_string(caption_id, min.chars = 1, null.ok = TRUE)
  assert_flag(async)
  checkmate::assert_number(timeout, lower = .Machine$double.eps, finite = TRUE)
  checkmate::assert_number(interval, lower = .Machine$double.eps, finite = TRUE)
  is_video <- is.null(caption_id)
  path <- if (is_video) "videos" else "captions"
  query <- if (is_video) {
    list(part = "processingDetails", id = video_id)
  } else {
    list(part = "snippet", videoId = video_id, id = caption_id)
  }
  cost <- quota_cost(path, "list")$cost
  deadline <- elapsed_seconds() + timeout
  state <- new.env(parent = emptyenv())
  state$polls <- 0L
  timed_out <- function() {
    abort("Processing timed out. Check again with the same IDs to resume.",
      class = "tuber_processing_timeout", video_id = video_id, caption_id = caption_id,
      polls = state$polls
    )
  }
  poll <- function() {
    quota <- yt_get_quota_usage()
    remaining <- quota$quota_remaining[quota$bucket == "data"]
    if (remaining < cost) {
      abort("This status check would exceed the estimated Data API quota.",
        class = "tuber_quota_exhausted", quota_remaining = remaining, quota_cost = cost
      )
    }
    # Rebuild on each poll so the OAuth token can refresh between checks.
    request <- tuber_request(path, query, auth = "token")
    seconds <- deadline - elapsed_seconds()
    if (seconds <= 0) timed_out()
    request <- httr2::req_timeout(request, seconds)
    track_quota_usage(path, "list")
    state$polls <- state$polls + 1L
    if (!async) return(tuber_perform(request))
    pending <- httr2::req_perform_promise(request, pool = curl::new_pool())
    promises::then(pending, check_tuber_response)
  }
  result <- function(response) {
    status <- upload_status(tuber_json(response)$items, video_id, caption_id)
    if (status %in% c("processing", "syncing")) {
      if (elapsed_seconds() + interval >= deadline) timed_out()
      return(NULL)
    }
    data.frame(
      video_id = video_id, caption_id = caption_id %||% NA_character_,
      status = status, polls = state$polls, quota_units = state$polls * cost
    )
  }
  handle_error <- function(error) {
    if (inherits(error, "httr2_failure") && elapsed_seconds() >= deadline) timed_out()
    stop(error)
  }

  if (!async) {
    repeat {
      value <- result(tryCatch(poll(), httr2_failure = handle_error))
      if (!is.null(value)) return(value)
      pause(interval)
    }
  }
  if (!requireNamespace("promises", quietly = TRUE) ||
        !requireNamespace("later", quietly = TRUE) || !requireNamespace("curl", quietly = TRUE)) {
    abort("Install promises, later and curl to wait asynchronously.",
      class = "tuber_missing_async_dependencies"
    )
  }
  check_status <- function(response) {
    value <- result(response)
    if (!is.null(value)) return(value)
    timer <- promises::promise(function(resolve, reject) {
      later::later(function() resolve(NULL), interval)
    })
    promises::then(timer, function(value) promises::then(poll(), check_status))
  }
  first <- promises::then(promises::promise_resolve(NULL), function(value) poll())
  promises::catch(promises::then(first, check_status), handle_error)
}

elapsed_seconds <- function() unname(proc.time()[["elapsed"]])

upload_status <- function(items, video_id, caption_id) {
  is_video <- is.null(caption_id)
  target <- caption_id %||% video_id
  if (length(items) != 1L || !identical(items[[1]]$id, target)) {
    abort("YouTube did not return the requested upload. Check the IDs and OAuth account.",
      class = "tuber_upload_not_found", video_id = video_id, caption_id = caption_id
    )
  }
  item <- items[[1]]
  if (is_video) {
    status <- item$processingDetails$processingStatus
    reason <- item$processingDetails$processingFailureReason
    allowed <- c("processing", "succeeded", "failed", "terminated")
  } else {
    status <- item$snippet$status
    reason <- item$snippet$failureReason
    allowed <- c("syncing", "serving", "failed")
  }
  if (!checkmate::test_string(status) || !status %in% allowed) {
    abort("YouTube returned an unknown or missing processing status.",
      class = "tuber_unknown_processing_status", status = status
    )
  }
  if (status %in% c("failed", "terminated")) {
    abort(sprintf("YouTube processing %s (%s).", status, reason %||% "no reason supplied"),
      class = "tuber_processing_failed", status = status, reason = reason,
      video_id = video_id, caption_id = caption_id
    )
  }
  status
}
