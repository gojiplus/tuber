#' Upload Video to YouTube
#'
#' @param file Filename of the video locally
#' @param snippet Additional fields for the video, including `description`
#' and `title`.  See
#' \url{https://developers.google.com/youtube/v3/docs/videos#resource} for
#' other fields.  Coerced to a JSON object
#' @param status Additional fields to be put into the \code{status} input.
#' options for `status` are `license` (which should hold:
#' `creativeCommon`, or `youtube`), `privacyStatus`, `publicStatsViewable`,
#' `publishAt`. The video is private unless `privacyStatus` says otherwise,
#' even when `status` is `NULL` or omits it; YouTube itself would publish it.
#' @param notify_subscribers Whether YouTube should notify subscribers about
#'   the new video.
#' @param on_behalf_of_content_owner Optional YouTube content-owner ID. This is
#'   only available to authorized YouTube content partners.
#' @param content_owner_channel_id Optional channel ID for a content
#'   partner upload. This must be supplied with `on_behalf_of_content_owner`.
#' @param chunk_size Bytes sent per request. Must be a multiple of 256 KB.
#'   Uploads resume from the last byte YouTube confirms, so a smaller chunk
#'   loses less work when a connection drops.
#' @param max_tries Consecutive failed attempts to tolerate before giving up.
#' @param open_url Should the video be opened using \code{\link{browseURL}}
#'
#' @note The information for `status` and `snippet` are at
#' \url{https://developers.google.com/youtube/v3/docs/videos#resource}
#' but the subset of these fields to pass in are located at:
#' \url{https://developers.google.com/youtube/v3/docs/videos/insert}
#' The `part`` parameter serves two purposes in this operation.
#' It identifies the properties that the write operation will set, this will be
#' automatically detected by the names of `body`.
#' See \url{https://developers.google.com/youtube/v3/docs/videos/insert#usage}
#' @return A list of the response object, content,
#' and the URL of the uploaded
#' @export
#'
#' @importFrom utils browseURL
#' @importFrom mime guess_type
#' @examples
#' \dontrun{
#' snippet = list(
#'   title = "Test Video",
#'   description = "This is just a random test.",
#'   tags = c("r language", "r programming", "data analysis")
#' )
#' status = list(privacyStatus = "private")
#' }
upload_video <- function(
  file,
  snippet = NULL,
  status = list(privacyStatus = "private"),
  notify_subscribers = TRUE,
  on_behalf_of_content_owner = NULL,
  content_owner_channel_id = NULL,
  open_url = FALSE,
  chunk_size = 8 * 1024^2,
  max_tries = 5
) {
  # Modern validation using checkmate
  assert_character(file, len = 1, min.chars = 1, .var.name = "file")
  assert_logical(notify_subscribers, len = 1, .var.name = "notify_subscribers")
  assert_logical(open_url, len = 1, .var.name = "open_url")

  if (!file.exists(file)) {
    abort("File does not exist",
      file_path = file,
      class = "tuber_file_not_found"
    )
  }

  # Validate optional parameters
  if (!is.null(snippet)) {
    assert_list(snippet, .var.name = "snippet")
  }
  if (!is.null(status)) {
    assert_list(status, .var.name = "status")
  }
  if (!is.null(on_behalf_of_content_owner)) {
    assert_character(
      on_behalf_of_content_owner,
      len = 1,
      min.chars = 1,
      .var.name = "on_behalf_of_content_owner"
    )
  }
  if (!is.null(content_owner_channel_id)) {
    assert_character(
      content_owner_channel_id,
      len = 1,
      min.chars = 1,
      .var.name = "content_owner_channel_id"
    )
  }
  if (xor(
    is.null(on_behalf_of_content_owner),
    is.null(content_owner_channel_id)
  )) {
    abort(
      "Content-owner uploads require both content-owner arguments.",
      class = "tuber_conflicting_parameters"
    )
  }
  if ("privacyStatus" %in% names(status)) {
    assert_choice(
      status$privacyStatus,
      c("private", "public", "unlisted"),
      .var.name = "status$privacyStatus"
    )
  }

  if ("license" %in% names(status)) {
    assert_choice(
      status$license,
      c("creativeCommon", "youtube"),
      .var.name = "status$license"
    )
  }

  if ("tags" %in% names(snippet)) {
    tags <- snippet$tags
    if (length(tags) == 1) {
      tags <- list(tags)
    }
    snippet$tags <- tags
  }

  if (length(snippet) == 0) {
    snippet <- NULL
  }

  # YouTube publishes a video whose privacyStatus is omitted.
  status <- modifyList(list(privacyStatus = "private"), status %||% list())

  metadata <- Filter(Negate(is.null), list(snippet = snippet, status = status))

  part <- paste(names(metadata), collapse = ",")
  query <- list(
    uploadType = "resumable",
    part = part,
    notifySubscribers = tolower(as.character(notify_subscribers))
  )
  if (!is.null(on_behalf_of_content_owner)) {
    query$onBehalfOfContentOwner <- on_behalf_of_content_owner
    query$onBehalfOfContentOwnerChannel <- content_owner_channel_id
  }
  video_type <- guess_type(file, empty = "application/octet-stream")

  validate_upload(file, chunk_size, max_tries)
  yt_check_token()
  track_quota_usage("videos", "insert")

  upload_url <- tuber_upload_session(
    "videos",
    query = query,
    metadata = metadata,
    file = file,
    type = video_type
  )

  upload_response <- tuber_upload_file(
    upload_url,
    file,
    video_type,
    chunk_size = chunk_size,
    max_tries = max_tries
  )

  if (resp_status(upload_response) < 200 || resp_status(upload_response) >= 300) {
    tuber_check(upload_response)
    abort("Failed to upload video",
      status_code = resp_status(upload_response),
      class = "tuber_video_upload_failed"
    )
  }

  video <- tuber_json(upload_response)
  url <- paste0("https://www.youtube.com/watch?v=", video$id)

  if (open_url) {
    browseURL(url)
  }

  list(
    request = upload_response, content = video,
    url = url
  )
}
